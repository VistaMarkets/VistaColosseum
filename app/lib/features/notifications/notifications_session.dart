import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../api/repositories.dart';
import '../../design_system/design_system.dart';
import '../calls/calls_session.dart' show ageOf;
import '../live/market_prices.dart';
import '../people/traders_session.dart';
import '../profile/real_profile_screen.dart';
import '../settings/settings_state.dart';
import '../trade/asset_trade_screen.dart';
import 'notifications_repository.dart';
import 'notifications_screen.dart';

/// Live mode's inbox and its switches (`API_STAGED=notifications`): the
/// rows and unread count from `GET /v1/notifications`, re-read every
/// [interval]; a tapped row, or Mark all read, is marked read on the
/// Gateway; the Settings switches load from and save to the notification
/// preferences ([prefFields]). Positions, the liquidation warning, the
/// per-trader switches and cleared rows have no endpoint and stay on the
/// device.
abstract final class NotificationsSession {
  static final notes = ValueNotifier<List<Note>>(const []);

  static Timer? _timer;

  static bool get live => Repositories.notificationsLive;

  static Future<void> start({
    Duration interval = const Duration(seconds: 30),
  }) async {
    if (!live) return;
    _timer ??= Timer.periodic(interval, (_) => refresh());
    await Future.wait([refresh(), loadPrefs()]);
  }

  static Future<void> refresh() async {
    try {
      final page = await Repositories.notifications.list(limit: 50);
      notes.value = [for (final n in page.items) noteOf(n)];
      Notifications.unread.value = page.unreadCount;
    } catch (e) {
      debugPrint('NotificationsSession: $e');
    }
  }

  /// One note read (a tap). Idempotent on the Gateway; a failed send
  /// leaves it unread on the next read.
  static void markRead(String id) {
    Repositories.notifications.markRead(id).catchError((Object e) {
      debugPrint('NotificationsSession read $id: $e');
    });
  }

  /// Everything read (Mark all read). The dot clears at once; a
  /// failed send brings the count back on the next read.
  static void markAllRead() {
    Repositories.notifications.markAllRead().catchError((Object e) {
      debugPrint('NotificationsSession read-all: $e');
    });
  }

  /// Each Settings switch as the staged contract's `NotificationPrefs`
  /// fields, by what each one covers: `calls` is a call from someone you
  /// follow (People); `traders` (someone took your call) and `flips` (a
  /// call turned) are Calls; `technicals` is Markets. Positions has no
  /// field yet and stays on the device.
  static const prefFields = {
    'positions': <String>[],
    'calls': ['traders', 'flips'],
    'people': ['calls'],
    'markets': ['technicals'],
  };

  /// The switches the Gateway's fields say; a switch is on only when every
  /// field behind it is.
  static Map<String, bool> _switchesOf(Map<String, bool> prefs) => {
    for (final MapEntry(key: key, value: fields) in prefFields.entries)
      if (fields.isNotEmpty) key: fields.every((f) => prefs[f] ?? false),
  };

  static Future<void> loadPrefs() async {
    try {
      final prefs = await Repositories.notifications.prefs();
      SettingsState.notify.value = {
        ...SettingsState.notify.value,
        ..._switchesOf(prefs),
      };
    } catch (e) {
      debugPrint('NotificationsSession prefs: $e');
    }
  }

  /// Flips one switch at once and saves its fields; a failed save flips it
  /// back. A switch with no field (Positions) only changes on the device.
  static Future<bool> setPref(String key, bool on) async {
    SettingsState.setNotify(key, on);
    final fields = prefFields[key] ?? const <String>[];
    if (fields.isEmpty) return true;
    try {
      final saved = await Repositories.notifications.updatePrefs({
        for (final f in fields) f: on,
      });
      SettingsState.notify.value = {
        ...SettingsState.notify.value,
        ..._switchesOf(saved),
      };
      return true;
    } catch (e) {
      debugPrint('NotificationsSession pref $key: $e');
      SettingsState.setNotify(key, !on);
      return false;
    }
  }

  /// Stops polling while the app is off screen (AppActivity); [start]
  /// refreshes and resumes. Keeps what's loaded.
  static void pause() {
    _timer?.cancel();
    _timer = null;
  }

  @visibleForTesting
  static void reset() {
    _timer?.cancel();
    _timer = null;
    notes.value = const [];
  }
}

/// `CALL_FLIPPED_GREEN` → "call flipped green": the code as words. The
/// vocabulary is open and has no agreed wording yet (#888), so the row says
/// what the code says rather than inventing a sentence.
String codeWords(String code) => code.toLowerCase().replaceAll('_', ' ');

/// A Gateway notification as the page's row. It opens the asset when the
/// app has a page for it, else the trader's real profile when that is on;
/// otherwise it is just read.
@visibleForTesting
Note noteOf(LiveNotification n) {
  final trader = n.trader;
  final symbol = n.symbol;
  final pct = n.pct?.value;
  final lead = trader?.handle ?? symbol ?? 'Vista';
  final on = symbol != null && lead != symbol ? ' on $symbol' : '';
  Route<void> Function()? open;
  if (symbol != null && MarketPrices.assets.contains(symbol)) {
    open = () => AssetTradeScreen.route(symbol);
  } else if (trader != null && TradersSession.live) {
    open = () => RealProfileScreen.route(trader);
  }
  return Note(
    // The same split as [NotificationsSession.prefFields].
    kind: switch (n.category) {
      NotificationCategory.traders ||
      NotificationCategory.flips => NoteKind.calls,
      NotificationCategory.calls => NoteKind.people,
      NotificationCategory.technicals => NoteKind.markets,
    },
    handle: trader?.handle,
    lead: lead,
    rest: ' ${codeWords(n.code)}$on',
    detail: pct == null ? null : signedPctOf(pct),
    detailColor: pct == null
        ? null
        : pct < Decimal.zero
        ? VistaColors.short
        : VistaColors.long,
    age: ageOf(n.occurredAt),
    open: open,
    real: true,
    id: n.id,
    unread: n.readAt == null,
  );
}
