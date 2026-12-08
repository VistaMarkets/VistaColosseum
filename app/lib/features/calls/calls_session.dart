import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../api/repositories.dart';
import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import 'take.dart';
import '../home/likes_state.dart';
import '../home/mock_trade_idea.dart';
import '../home/replay_script.dart';
import '../live/live_feed.dart';
import '../live/market_prices.dart';
import '../markets/markets_mock.dart';
import 'calls_repository.dart';

/// Live mode's Home (`API_STAGED=calls`): the For You and Following feeds
/// from `GET /v1/feed`, as the cards Home already draws, re-read every
/// [interval].
///
/// Each card is the real call: its author, thesis, entry, counts and
/// likes, and a replay of what the market really did since the call
/// (`GET /v1/prices/history`). The replay has no event pills: the record
/// doesn't name them yet, and the card shows none rather than invent them.
abstract final class CallsSession {
  static final forYou = ValueNotifier<List<Take>>(const []);
  static final following = ValueNotifier<List<Take>>(const []);

  /// Why the last refresh failed, or null.
  static final problem = ValueNotifier<Object?>(null);

  /// Whether a read has answered yet, either way. Until then an empty feed
  /// is still loading, not empty: Home shows the call-card skeleton (Figma
  /// "loading / home", 500:5661) instead of "No calls to show".
  static final loaded = ValueNotifier<bool>(false);

  /// Every author the feeds have named, by handle, for the card's name and
  /// Follow chip.
  static final _authors = <String, CallAuthor>{};

  /// Replays already built, by call id: a call's past doesn't change.
  static final _replays = <String, ReplayScript>{};

  static Timer? _timer;

  static bool get live => Repositories.callsLive;

  static Listenable get changes => Listenable.merge([forYou, following]);

  /// The author of a real call by [handle]; null for a demo handle.
  static CallAuthor? authorOf(String handle) => _authors[handle];

  static void start({Duration interval = const Duration(seconds: 30)}) {
    if (!live) return;
    unawaited(refresh());
    _timer ??= Timer.periodic(interval, (_) => refresh());
  }

  static Future<void> refresh() async {
    final repo = Repositories.calls;
    try {
      final (a, b) = await (
        repo.feed(FeedType.forYou),
        repo.feed(FeedType.following),
      ).wait;
      final calls = [...a.items, ...b.items];
      for (final c in calls) {
        _authors[c.author.handle] = c.author;
      }
      LikesState.seed([
        for (final c in calls)
          if (c.likedByMe) c.id,
      ]);
      forYou.value = await _takes(a.items);
      following.value = await _takes(b.items);
      problem.value = null;
    } on ParallelWaitError catch (e) {
      final (x, y) = e.errors as (AsyncError?, AsyncError?);
      _failed((x ?? y)?.error ?? e);
    } catch (e) {
      _failed(e);
    } finally {
      loaded.value = true;
    }
  }

  static void _failed(Object e) {
    problem.value = e;
    debugPrint('CallsSession: $e');
  }

  static Future<List<Take>> _takes(List<LiveCall> calls) async => [
    for (final c in calls) takeOf(c, await _replay(c)),
  ];

  /// The market since the call, from its price history; just the entry and
  /// the mark when there is no history to read.
  static Future<ReplayScript> _replay(LiveCall c) async {
    final cached = _replays[c.id];
    if (cached != null) return cached;
    // The replay is only drawn.
    final entry = toPixels(c.entryPrice.value);
    final mark = toPixels(c.markPrice.value);
    var prices = [entry, mark];
    try {
      final points = await Repositories.prices.history(
        asset: c.assetId,
        from: c.createdAt,
        to: c.closedAt ?? DateTime.now().toUtc(),
      );
      if (points.length >= 2) {
        prices = [entry, for (final p in points) toPixels(p.price.value)];
      }
    } catch (e) {
      debugPrint('CallsSession history ${c.assetId}: $e');
    }
    final script = ReplayScript.real(
      prices: prices,
      callPrice: entry,
      age: ageOf(c.createdAt),
    );
    // Closed calls never change; open ones are re-read for the newest end.
    if (c.closedAt != null) _replays[c.id] = script;
    return script;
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
    _authors.clear();
    _replays.clear();
    forYou.value = const [];
    following.value = const [];
    problem.value = null;
    loaded.value = false;
  }
}

/// "now", "12m", "5h", "2d": how long ago, as the demo's cards write it.
String ageOf(DateTime at) {
  final d = DateTime.now().difference(at);
  if (d.inDays > 0) return '${d.inDays}d';
  if (d.inHours > 0) return '${d.inHours}h';
  if (d.inMinutes > 0) return '${d.inMinutes}m';
  return 'now';
}

/// 4400 → "4.4k", 48 → "48".
String _short(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';

/// A real call as the card Home draws. The like count leaves out the
/// viewer's own like, which `LikesState` adds back while it stands.
@visibleForTesting
Take takeOf(LiveCall c, ReplayScript replay) {
  final side = c.long ? TradeSide.long : TradeSide.short;
  final age = ageOf(c.createdAt);
  // The card's price follows the asset's one live feed; an asset outside
  // `MarketPrices.assets` gets the call's mark there.
  if (!MarketPrices.assets.contains(c.symbol)) {
    LiveFeed.set(MarketPrices.feedKey(c.symbol), c.markPrice.value);
  }
  final row = MarketsMock.assets.where((m) => m.id == c.symbol);
  final likes = c.likeCount - (c.likedByMe ? 1 : 0);
  return Take(
    handle: c.author.handle,
    side: side,
    accuracy: '',
    age: age,
    ticker: c.symbol,
    body: c.thesis,
    likes: likes,
    joined: c.participantCount,
    callId: c.id,
    idea: TradeIdea(
      callId: c.id,
      callerHandle: c.author.handle,
      age: age,
      side: side,
      ticker: c.symbol,
      assetName: c.assetName,
      coinAsset: row.isEmpty ? VistaAssets.coinPlaceholder : row.first.rowIcon,
      callPrice: c.entryPrice.value,
      question: c.thesis,
      likes: _short(likes),
      traders: _short(c.participantCount),
      // No activity strip: social events aren't read yet.
      fills: const [],
      whale: '',
      script: replay,
    ),
  );
}
