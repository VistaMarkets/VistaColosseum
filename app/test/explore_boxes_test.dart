import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/markets/explore_boxes.dart';
import 'package:vista_colosseum/features/markets/explore_screen.dart';
import 'package:vista_colosseum/features/profile/profile_screen.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/features/trade/trade_mock.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'trader_record_test.dart' show pumpApp;

/// Explore's Assets: "Your favorites" and "Where traders lean" on one row
/// under Market movers (owner, 2026-12-02).
void main() {
  tearDown(Scenario.reset);

  test('leans: every market with a long share, most one-sided first', () {
    final leans = marketLeans();
    expect(leans.length, TradeMock.markets.length);
    for (var i = 1; i < leans.length; i++) {
      expect(
        (leans[i - 1].longShare - .5).abs(),
        greaterThanOrEqualTo((leans[i].longShare - .5).abs()),
      );
    }
  });

  Future<void> openAssets(WidgetTester tester) async {
    await pumpApp(
      tester,
      home: const Scaffold(body: ExploreScreen()),
      size: const Size(402, 2400),
    );
    await tester.tap(find.bySemanticsLabel('Assets').first);
    await tester.pumpAndSettle();
  }

  testWidgets('two cards on one row; the lean card opens every market and '
      'a market opens its trade page', (tester) async {
    await openAssets(tester);
    final mine = find.ancestor(
      of: find.text('YOUR FAVORITES'),
      matching: find.byType(VistaWidgetCard),
    );
    final theirs = find.ancestor(
      of: find.text('WHERE TRADERS LEAN'),
      matching: find.byType(VistaWidgetCard),
    );
    expect(mine, findsOneWidget);
    expect(theirs, findsOneWidget);
    expect(tester.getRect(mine).top, tester.getRect(theirs).top);
    expect(tester.getRect(mine).height, tester.getRect(theirs).height);
    // Under Market movers, above Open interest.
    expect(
      tester.getRect(find.text('Market movers')).top,
      lessThan(tester.getRect(mine).top),
    );
    expect(
      tester.getRect(mine).bottom,
      lessThan(tester.getRect(find.text('Open interest')).top),
    );
    // The three most one-sided markets.
    for (final l in marketLeans().take(3)) {
      expect(
        find.descendant(of: theirs, matching: find.text(l.ticker)),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(of: theirs, matching: find.byType(VistaSplitDots)),
      findsNWidgets(3),
    );

    await tester.tap(theirs);
    await tester.pumpAndSettle();
    expect(find.byType(MarketLeansScreen), findsOneWidget);
    expect(find.byType(MarketLeanRow), findsNWidgets(marketLeans().length));
    await tester.tap(find.byType(MarketLeanRow).first);
    await tester.pumpAndSettle();
    expect(
      tester.widget<AssetTradeScreen>(find.byType(AssetTradeScreen)).ticker,
      marketLeans().first.ticker,
    );
  });

  testWidgets('with no favorites the card says so', (tester) async {
    Scenario.favoriteAssets.value = const [];
    await openAssets(tester);
    expect(find.text('YOUR FAVORITES'), findsOneWidget);
    expect(find.text('No favorites yet'), findsOneWidget);
  });

  test('best record: only established records, best rate first', () {
    final best = bestRecords();
    expect(best, isNotEmpty);
    for (final r in best) {
      expect(r.settled, greaterThanOrEqualTo(minSettledForRate));
    }
    for (var i = 1; i < best.length; i++) {
      expect(best[i - 1].pct, greaterThanOrEqualTo(best[i].pct));
    }
  });

  testWidgets('Traders: favorites and best record on one row under Active '
      'trader markets; the card opens every record, a row the Record tab', (
    tester,
  ) async {
    await pumpApp(
      tester,
      home: const Scaffold(body: ExploreScreen()),
      size: const Size(402, 2400),
    );
    await tester.tap(find.bySemanticsLabel('Traders').first);
    await tester.pumpAndSettle();
    final mine = find.ancestor(
      of: find.text('YOUR FAVORITES'),
      matching: find.byType(VistaWidgetCard),
    );
    final best = find.ancestor(
      of: find.text('BEST RECORD'),
      matching: find.byType(VistaWidgetCard),
    );
    expect(mine, findsOneWidget);
    expect(best, findsOneWidget);
    expect(tester.getRect(mine).top, tester.getRect(best).top);
    expect(tester.getRect(mine).height, tester.getRect(best).height);
    expect(
      tester.getRect(find.text('Active trader markets')).top,
      lessThan(tester.getRect(mine).top),
    );
    expect(
      tester.getRect(mine).bottom,
      lessThan(tester.getRect(find.text('By market cap')).top),
    );
    final top = bestRecords().take(3).toList();
    for (final r in top) {
      expect(
        find.descendant(of: best, matching: find.text(r.handle)),
        findsOneWidget,
      );
    }

    await tester.tap(best);
    await tester.pumpAndSettle();
    expect(find.byType(BestRecordScreen), findsOneWidget);
    expect(find.byType(BestRecordRow), findsNWidgets(bestRecords().length));
    await tester.tap(find.byType(BestRecordRow).first);
    await tester.pumpAndSettle();
    final profile = tester.widget<ProfileScreen>(find.byType(ProfileScreen));
    expect(profile.handle, top.first.handle);
    expect(profile.tab, ProfileTab.record);
  });
}
