import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/calls/take.dart';
import 'package:vista_colosseum/features/market/trader_market_screen.dart';
import 'package:vista_colosseum/features/people/follow_state.dart';
import 'package:vista_colosseum/features/people/people_discovery.dart';
import 'package:vista_colosseum/features/people/people_screen.dart';
import 'package:vista_colosseum/scenario/scenario.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';

import 'receipts_test.dart' show pumpApp;

/// "Where your circle stands" (owner, 2026-12-02): the open calls of the
/// people you follow, added up per market, out of everyone you follow.
void main() {
  setUp(Scenario.reset);

  Take take(String handle, String ticker, TradeSide side) => Take(
    handle: handle,
    side: side,
    accuracy: '',
    age: '1h',
    ticker: ticker,
    body: '',
    likes: 0,
  );

  test('each caller counts once a side; busiest market first', () {
    final rows = circleStanding([
      take('a', 'SOL', TradeSide.long),
      take('a', 'SOL', TradeSide.long), // a second SOL long from a
      take('b', 'SOL', TradeSide.long),
      take('c', 'SOL', TradeSide.short),
      take('a', 'ETH', TradeSide.long),
      take('d', 'BTC', TradeSide.short),
    ]);
    expect([for (final r in rows) r.ticker], ['SOL', 'BTC', 'ETH']);
    expect(rows.first.longs, ['a', 'b']);
    expect(rows.first.shorts, ['c']);
    expect(circleStanding(const []), isEmpty);
  });

  Future<void> openPeople(WidgetTester tester) async {
    await pumpApp(
      tester,
      home: const Scaffold(body: PeopleScreen()),
      size: const Size(402, 2000),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Your circle and Where they stand are two cards on one row; '
      'the card opens every market and a market opens its trade page', (
    tester,
  ) async {
    await openPeople(tester);
    final card = find.byType(CircleStandingCard);
    expect(card, findsOneWidget);
    expect(find.text('WHERE THEY STAND'), findsOneWidget);
    final circle = FollowState.following.value.length;
    // The count lives in the dots and VoiceOver, not a line (owner,
    // 2026-12-02).
    expect(find.text('of $circle you follow'), findsNothing);
    // Side by side, the same height, and no taller than they are wide.
    final mine = find.ancestor(
      of: find.text('YOUR CIRCLE'),
      matching: find.byType(VistaWidgetCard),
    );
    final theirs = find.ancestor(
      of: find.text('WHERE THEY STAND'),
      matching: find.byType(VistaWidgetCard),
    );
    for (final box in [tester.getRect(mine), tester.getRect(theirs)]) {
      expect(box.height, lessThan(box.width));
    }
    expect(tester.getRect(mine).height, tester.getRect(theirs).height);
    expect(tester.getRect(mine).top, tester.getRect(theirs).top);
    expect(tester.getRect(mine).right, lessThan(tester.getRect(theirs).left));
    // The busiest markets, at most three.
    final standing = tester.widget<CircleStandingCard>(card).standing;
    expect(standing, isNotEmpty);
    for (final r in standing.take(CircleStandingCard.shown)) {
      expect(
        find.descendant(of: card, matching: find.text(r.ticker)),
        findsOneWidget,
      );
    }
    // No Long/Short word; the bar says it (owner, 2026-12-02).
    for (final w in ['Long', 'Short', 'Split']) {
      expect(find.descendant(of: card, matching: find.text(w)), findsNothing);
    }
    // Every market, then one market's calls.
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('Where your circle stands'), findsOneWidget);
    expect(find.textContaining('Open calls of the'), findsNothing);
    final rows = find.byType(CircleStandingRow);
    expect(rows, findsNWidgets(standing.length));
    final first = tester.widget<CircleStandingRow>(rows.first).row;
    final split = [
      if (first.longs.isNotEmpty) '${first.longs.length} long',
      if (first.shorts.isNotEmpty) '${first.shorts.length} short',
    ].join(' · ');
    final lean = first.longs.length > first.shorts.length
        ? 'leans long'
        : first.shorts.length > first.longs.length
        ? 'leans short'
        : 'is split';
    expect(
      find.bySemanticsLabel(
        '${first.ticker} $lean: $split, of $circle you follow',
      ),
      findsOneWidget,
    );
    // A market opens its trade page (owner, 2026-12-02).
    await tester.tap(rows.first);
    await tester.pumpAndSettle();
    expect(
      Scenario.tradable(first.ticker)
          ? find.byType(AssetTradeScreen)
          : find.byType(TraderMarketScreen),
      findsOneWidget,
    );
  });

  testWidgets('with no open calls in your circle the square says so', (
    tester,
  ) async {
    Scenario.followed.value = const {};
    await openPeople(tester);
    expect(find.text('WHERE THEY STAND'), findsOneWidget);
    expect(find.text('No open calls'), findsOneWidget);
    expect(find.byType(CircleStandingRow), findsNothing);
  });
}
