import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../moderation/moderation.dart';
import 'calls_mock.dart';
import 'take.dart';
import '../home/mock_trade_idea.dart';
import '../../core/numeric/decimal_ops.dart';
import '../live/market_prices.dart';
import '../trade/trade_mock.dart';

/// Every published call, in one list for every page: Home shows them, and
/// a trade page's Callers shows the backed ones on its asset. A call posted
/// after a fill lands in both. Seeded from mock data and held in
/// memory; the backend's `/v1/feed` and `/v1/assets/{id}/calls` replace it.
abstract final class CallsStore {
  /// Every call the viewer can see: all of them but a blocked account's,
  /// so every page that reads it hides them (Terms §9).
  static final all = _visible();

  /// Every published call, blocked or not.
  static List<Take> _published = _seed();

  static ValueNotifier<List<Take>> _visible() {
    final v = ValueNotifier<List<Take>>(_shown(_published));
    Moderation.blocked.addListener(() => v.value = _shown(_published));
    return v;
  }

  static List<Take> _shown(List<Take> calls) => [
    for (final t in calls)
      if (!Moderation.isBlocked(t.handle)) t,
  ];

  static void _set(List<Take> calls) {
    _published = calls;
    all.value = _shown(calls);
  }

  static List<Take> _seed() =>
      _ordered([...CallsMock.takes, for (final i in mockFeed) _fromIdea(i)]);

  /// A Home feed card as a call: its question is the call's text and its
  /// replay rides along for Home. Mock records for the callers.
  static Take _fromIdea(TradeIdea i) => Take(
    handle: i.callerHandle,
    side: i.side,
    accuracy: _records[i.callerHandle] ?? '60% right',
    age: i.age,
    ticker: i.ticker,
    body: i.question,
    likes: countOf(i.likes),
    joined: countOf(i.traders),
    idea: i,
  );

  static const _records = {
    'kaito.eth': '74% right',
    '0xreal': '68% right',
    'kilo.sol': '69% right',
    'lunaq': '58% right',
    'nara': '64% right',
    'deltaone': '72% right',
    'kestrel': '57% right',
    'maya.eth': '82% right',
    'Vexa': '66% right',
    'pip.eth': '71% right',
    'orca.sol': '63% right',
  };

  /// "4.4k" → 4400, "860" → 860.
  @visibleForTesting
  static int countOf(String s) {
    final k = s.endsWith('k');
    final n =
        Decimal.tryParse(k ? s.substring(0, s.length - 1) : s) ?? Decimal.zero;
    return (k ? n * Decimal.fromInt(1000) : n).round().toBigInt().toInt();
  }

  /// A caller's record ("74% right"), from their calls; null if they have
  /// none. The backend's `TraderStats.winRatePct` replaces it.
  static String? recordOf(String handle) {
    for (final t in all.value) {
      if (t.handle == handle) return t.accuracy;
    }
    return _records[handle];
  }

  /// Adds a newly posted take.
  static void add(Take t) => _set(_ordered([t, ..._published]));

  static void reset() => _set(_seed());

  /// The backed calls on [ticker], newest first, as caller posts (the
  /// take's text as the post's message).
  static List<CallerPost> callersOn(String ticker) => [
    for (final t in all.value)
      if (t.ticker == ticker && t.call != null) postOf(t),
  ];

  /// A backed take as a caller post, carrying the take's text.
  static CallerPost postOf(Take t) {
    final c = t.call!;
    return CallerPost(
      handle: c.handle,
      age: t.age,
      side: c.side,
      leverage: c.leverage,
      entryRatio: c.entryRatio,
      size: c.size,
      takeProfit: c.takeProfit,
      stopLoss: c.stopLoss,
      message: t.body,
      following: c.following,
      // Kept: a caller who has sold reads as closed everywhere (Home's
      // "Exit", the settled page), not as still holding.
      exitRatio: c.exitRatio,
      exitAge: c.exitAge,
    );
  }

  /// Backed first, then newest first within each.
  static List<Take> _ordered(List<Take> takes) {
    final list = [...takes];
    // Stable: equal keys keep their order.
    mergeSort(
      list,
      compare: (a, b) {
        if (a.backed != b.backed) return a.backed ? -1 : 1;
        return minutesAgo(a.age).compareTo(minutesAgo(b.age));
      },
    );
    return List.unmodifiable(list);
  }

  /// When and where each caller on [ticker] entered (Home's cards
  /// included), and exited where they have, as (time, chart price): their age back from the demo's now, at
  /// their entry on the session price (and the exit on that entry). The
  /// demo's price history passes through these, so a face pinned at an
  /// entry or an exit sits on the candles.
  static List<(DateTime, double)> entriesOn(String ticker) {
    final base = MarketPrices.shown(MarketPrices.base(ticker));
    return [
      for (final p in callersOn(ticker)) ...[
        (entryTime(p.age), toPixels(base * p.entryRatio)),
        if ((p.exitRatio, p.exitAge) case (final ratio?, final age?))
          (entryTime(age), toPixels(base * p.entryRatio * ratio)),
      ],
      // Home's own cards carry their entry as a price, not a position:
      // the history passes through those too, so the card's face sits on
      // its candles.
      for (final t in all.value)
        if (t.ticker == ticker && t.call == null)
          if (t.idea case final i?) ...[
            (entryTime(i.age), toPixels(i.callPrice)),
            if ((i.exitPrice, i.exitTime) case (final p?, final at?))
              (at, toPixels(p)),
          ],
    ];
  }

  /// The moment a post [age] old was made, back from the demo's now.
  static DateTime entryTime(String age) =>
      TradeMock.chartEnd.subtract(Duration(minutes: minutesAgo(age)));

  /// "now" → 0, "15m" → 15, "2h" → 120, "1d" → 1440.
  static int minutesAgo(String age) {
    if (age == 'now') return 0;
    final n = int.tryParse(age.substring(0, age.length - 1)) ?? 0;
    return switch (age[age.length - 1]) {
      'd' => n * 1440,
      'h' => n * 60,
      _ => n,
    };
  }
}
