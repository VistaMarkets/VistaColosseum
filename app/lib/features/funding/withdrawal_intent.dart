import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../api/gateway_client.dart' show newIdempotencyKey;
import 'funding_repository.dart';

/// A withdrawal the user confirmed, frozen with its idempotency key until
/// the Gateway gives a final answer.
///
/// The key belongs to the withdrawal, not to the screen that sent it (VBE
/// audit F-09; the API guide's "one key per logical operation, and freeze
/// the body with it"). It used to be a field of the Review screen, so
/// leaving Review and coming back, or restarting the app, after a timeout
/// sent the same withdrawal again under a new key, and only
/// `409 WITHDRAWAL_IN_FLIGHT` stood in the way. Now the key is kept here,
/// on the phone, and the same withdrawal reuses it: the Gateway answers a
/// repeated key with the first request's result (withdrawal spec FR-20).
@immutable
class WithdrawalIntent {
  const WithdrawalIntent({
    required this.key,
    required this.asset,
    required this.amount,
    required this.destinationId,
    required this.sweepAll,
    required this.createdAt,
    this.unanswered = false,
  });

  factory WithdrawalIntent.fromJson(Map<String, dynamic> j) => WithdrawalIntent(
    key: j['key'] as String,
    asset: FundingAsset.parse(j['asset'] as String),
    amount: Decimal.parse(j['amount'] as String),
    destinationId: j['destinationId'] as String,
    sweepAll: j['sweepAll'] as bool,
    createdAt: DateTime.parse(j['createdAt'] as String),
    unanswered: j['unanswered'] as bool? ?? false,
  );

  /// How long a kept intent is reused. A day: the backend's rolling window
  /// (`withdrawalRollingWindowMs`), which is also as long as it keeps
  /// rechecking an expired withdrawal. After that, the same amount to the
  /// same address is a new withdrawal, not a retry.
  static const lifetime = Duration(hours: 24);

  final String key;
  final FundingAsset asset;
  final Decimal amount;
  final String destinationId;
  final bool sweepAll;
  final DateTime createdAt;

  /// A send under [key] got no answer, so it may have been written. A
  /// later refusal of the same key proves nothing about that send when the
  /// backend refused before looking the key up, so such an intent is kept
  /// (dw-review of PR #147, HIGH). See [FundingProblem.answeredAfterKeyLookup].
  ///
  /// [withdrawalIntentFor] hands every kept intent back marked, whatever
  /// was stored: the mark is written only after the app sees no answer, and
  /// a phone that closes the app mid-send never gets that far.
  final bool unanswered;

  WithdrawalIntent markedUnanswered() => WithdrawalIntent(
    key: key,
    asset: asset,
    amount: amount,
    destinationId: destinationId,
    sweepAll: sweepAll,
    createdAt: createdAt,
    unanswered: true,
  );

  /// Same request body: the one case where the kept key is reused.
  bool sameRequest({
    required FundingAsset asset,
    required Decimal amount,
    required String destinationId,
    required bool sweepAll,
  }) =>
      this.asset == asset &&
      this.amount == amount &&
      this.destinationId == destinationId &&
      this.sweepAll == sweepAll;

  bool liveAt(DateTime now) => now.isBefore(createdAt.add(lifetime));

  Map<String, dynamic> toJson() => {
    'key': key,
    'asset': asset.symbol,
    'amount': amount.toString(),
    'destinationId': destinationId,
    'sweepAll': sweepAll,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'unanswered': unanswered,
  };
}

/// The store could not keep a new key, so the withdrawal must not be sent:
/// a send under a key that only memory holds can go out twice after a
/// restart (dw-review of PR #147).
class WithdrawalIntentNotSaved implements Exception {
  const WithdrawalIntentNotSaved(this.cause);
  final Object cause;

  @override
  String toString() => 'WithdrawalIntentNotSaved($cause)';
}

/// Keeps every [WithdrawalIntent] whose outcome is not known yet, one per
/// request body. One per body, not one in all: a second, different
/// withdrawal must not push out the key of one that may still land, or a
/// retry of the first would go out under a fresh key and could send it
/// twice (PR #147 review, F1).
abstract interface class WithdrawalIntentStore {
  Future<List<WithdrawalIntent>> readAll();

  /// Throws [WithdrawalIntentNotSaved] when [intents] did not reach durable
  /// storage.
  Future<void> writeAll(List<WithdrawalIntent> intents);
}

/// The phone's own storage, so the keys outlive a restart. It holds
/// idempotency keys and request bodies: no key material, nothing that
/// signs, so `shared_preferences` is the right place (AGENTS.md rule 3
/// covers secrets only).
///
/// Memory is read first and storage only once, at the first read: a write
/// that reaches memory but fails to reach storage then never lets an older
/// stored list shadow it while the app runs (PR #147 review, F2). Entries
/// this build cannot read (a newer build's, or damaged) are kept as they
/// were and written back, never dropped: each may hold the only key of a
/// withdrawal that can still land.
class PrefsWithdrawalIntentStore implements WithdrawalIntentStore {
  PrefsWithdrawalIntentStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  static const prefsKey = 'funding.withdrawal_intents';

  final Future<SharedPreferences> Function() _prefs;
  List<WithdrawalIntent>? _cache;
  List<Object?> _unreadable = const [];

  @override
  Future<List<WithdrawalIntent>> readAll() async {
    final cached = _cache;
    if (cached != null) return List.of(cached);
    final loaded = <WithdrawalIntent>[];
    final unreadable = <Object?>[];
    try {
      final raw = (await _prefs()).getString(prefsKey);
      if (raw != null) {
        for (final j in jsonDecode(raw) as List) {
          try {
            loaded.add(WithdrawalIntent.fromJson(j as Map<String, dynamic>));
          } on Object catch (e) {
            debugPrint('WithdrawalIntent unreadable entry kept: $e');
            unreadable.add(j);
          }
        }
      }
    } on Object catch (e) {
      debugPrint('WithdrawalIntent read: $e');
    }
    // A write may have landed while storage was being read.
    if (_cache == null) {
      _cache = loaded;
      _unreadable = unreadable;
    }
    return List.of(_cache!);
  }

  @override
  Future<void> writeAll(List<WithdrawalIntent> intents) async {
    _cache = List.of(intents);
    final encoded = jsonEncode([
      ..._unreadable,
      for (final i in intents) i.toJson(),
    ]);
    bool saved;
    try {
      saved = await (await _prefs()).setString(prefsKey, encoded);
    } on Object catch (e) {
      throw WithdrawalIntentNotSaved(e);
    }
    if (!saved) {
      throw const WithdrawalIntentNotSaved('setString returned false');
    }
  }
}

/// Kept in memory only (tests).
class MemoryWithdrawalIntentStore implements WithdrawalIntentStore {
  var _intents = <WithdrawalIntent>[];

  @override
  Future<List<WithdrawalIntent>> readAll() async => List.of(_intents);

  @override
  Future<void> writeAll(List<WithdrawalIntent> intents) async =>
      _intents = List.of(intents);
}

/// The most intents kept. Each is a withdrawal whose answer never came;
/// more than a handful in a day means something else is wrong, and the
/// oldest go first.
const maxKeptWithdrawalIntents = 10;

/// The intent for this request: the kept one when it is the same request
/// and still [WithdrawalIntent.liveAt] [now], else a new one with a fresh
/// key, kept before anything is sent. Expired intents are dropped on the
/// way; intents for other requests are left alone. Throws
/// [WithdrawalIntentNotSaved] when a new key could not be kept.
///
/// The same request within a day of an unanswered one reuses its key on
/// purpose, even if the user meant a second, identical withdrawal: if the
/// first landed, the Gateway answers with it and nothing more is sent,
/// which is the safe side of not knowing (PR #147 review, F3).
Future<WithdrawalIntent> withdrawalIntentFor(
  WithdrawalIntentStore store, {
  required FundingAsset asset,
  required Decimal amount,
  required String destinationId,
  required bool sweepAll,
  required DateTime now,
}) async {
  final live = [
    for (final i in await store.readAll())
      if (i.liveAt(now)) i,
  ];
  for (final kept in live) {
    if (kept.sameRequest(
      asset: asset,
      amount: amount,
      destinationId: destinationId,
      sweepAll: sweepAll,
    )) {
      // Still kept means no final answer was recorded for an earlier send
      // under this key: it timed out, or the app was closed while it was in
      // the air. Either way it may have gone out, so it counts as
      // unanswered and an early refusal of a retry does not drop the key.
      return kept.markedUnanswered();
    }
  }
  final fresh = WithdrawalIntent(
    key: newIdempotencyKey(),
    asset: asset,
    amount: amount,
    destinationId: destinationId,
    sweepAll: sweepAll,
    createdAt: now,
  );
  final kept = [...live, fresh];
  await store.writeAll(
    kept.length > maxKeptWithdrawalIntents
        ? kept.sublist(kept.length - maxKeptWithdrawalIntents)
        : kept,
  );
  return fresh;
}

/// Records that a send under [key] got no answer, so a later refusal that
/// comes before the backend's key lookup does not drop it.
Future<void> markWithdrawalIntentUnanswered(
  WithdrawalIntentStore store,
  String key,
) async {
  final all = await store.readAll();
  await store.writeAll([
    for (final i in all) i.key == key ? i.markedUnanswered() : i,
  ]);
}

/// Drops the intent with [key] once the Gateway has answered it for good:
/// a withdrawal row, or a refusal. Every other kept intent stays.
Future<void> forgetWithdrawalIntent(
  WithdrawalIntentStore store,
  String key,
) async {
  final all = await store.readAll();
  final rest = [
    for (final i in all)
      if (i.key != key) i,
  ];
  if (rest.length != all.length) await store.writeAll(rest);
}
