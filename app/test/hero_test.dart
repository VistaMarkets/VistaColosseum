import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/app_shell.dart';
import 'package:vista_colosseum/features/markets/explore_feeds.dart';
import 'package:vista_colosseum/features/market/trader_market_screen.dart';
import 'package:vista_colosseum/features/people/trader_avatar.dart';

import 'home_screen_test.dart' show openFromExploreSearch;

import 'package:vista_colosseum/features/profile/profile_screen.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

void main() {
  setUp(() {
    Scenario.reset();
    AppShell.tab.value = 0;
  });

  Future<void> open(WidgetTester tester, int tab) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    AppShell.tab.value = tab;
    await tester.pumpAndSettle();
  }

  /// Any picture tagged to fly into [page].
  Finder noHeroOn(Type page) =>
      find.descendant(of: find.byType(page), matching: find.byType(Hero));

  testWidgets(
    'an Explore search result opens the trade page with no coin flying in',
    (tester) async {
      await open(tester, AppShell.explore);
      await openFromExploreSearch(tester, 'ARB');
      expect(find.byType(AssetTradeScreen), findsOneWidget);
      expect(noHeroOn(AssetTradeScreen), findsNothing);
    },
  );

  testWidgets('a trader result opens their market plainly: no picture flies '
      'in, their photo is in its header', (tester) async {
    await open(tester, AppShell.explore);
    await tester.tap(find.bySemanticsLabel('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'orion');
    await tester.pumpAndSettle();
    // Their search result.
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is ExploreSearchRow && w.trader && w.market.id == 'Orion',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TraderMarketScreen), findsOneWidget);
    expect(noHeroOn(TraderMarketScreen), findsNothing);
    expect(
      find.descendant(
        of: find.byType(TraderMarketScreen),
        matching: find.byType(TraderAvatar),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'a People search result opens their profile with no picture flying in',
    (tester) async {
      await open(tester, AppShell.people);
      await tester.tap(find.bySemanticsLabel('Search people'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'kai');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kairo'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(noHeroOn(ProfileScreen), findsNothing);
    },
  );
}
