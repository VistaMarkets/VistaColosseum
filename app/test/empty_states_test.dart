import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/app_shell.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/home/home_screen.dart';
import 'package:vista_colosseum/features/home/trade_idea_card.dart';
import 'package:vista_colosseum/features/market/receipt_screens.dart';
import 'package:vista_colosseum/features/people/follow_list_screen.dart';
import 'package:vista_colosseum/features/people/people_screen.dart';
import 'package:vista_colosseum/features/calls/make_call.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_mock.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_screen.dart';
import 'package:vista_colosseum/features/settings/settings_screen.dart';
import 'package:vista_colosseum/features/profile/profile_screen.dart';
import 'package:vista_colosseum/features/settings/settings_state.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'home_screen_test.dart' show expectPillClear, phones;
import 'scenario_test.dart' show ethLong;
import 'trader_record_test.dart' show pumpApp;

/// The app's font, so text measures as on a device.
Future<void> _loadFonts() async {
  // The text face and its fixed-width-digit twin for numbers.
  for (final family in ['OpenRunde', 'OpenRundeTabular']) {
    final loader = FontLoader(family);
    for (final w in ['Regular', 'Medium', 'Semibold', 'Bold']) {
      final bytes = File('assets/fonts/$family-$w.otf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

/// The phones the simulation strip is tightest on (360x640, 375x667).
final small = {
  for (final e in phones.entries)
    if (e.value.$1.width <= 375) e.key: e.value,
};

/// The screen's scrolling list (text fields scroll sideways).
Finder get list => find
    .byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    )
    .first;

const loadFailed = 'Couldn’t load markets';

Finder get failureSwitch => find.byWidgetPredicate(
  (w) => w is VistaSwitch && w.semanticLabel == 'Simulate load failure',
);

/// Every core list emptied: no positions, open orders, paper or call
/// receipts, follows, favourites or fee credits.
void emptyScenario() {
  Scenario.positions.value = const [];
  Scenario.openOrders.value = const [];
  Scenario.receipts.value = const [];
  Scenario.followers.value = const [];
  Scenario.following.value = const [];
  Scenario.followed.value = const {};
  Scenario.favoriteAssets.value = const [];
  Scenario.favoriteTraders.value = const [];
  Scenario.feeEntries.value = const [];
  Scenario.callReceipts.value = const [];
}

/// At the end of the screen's list, [line] shows with its one [action],
/// both drawn by the shared [VistaEmptyState], the action on screen and
/// clear of the simulation pill; nothing threw or overflowed.
Future<void> expectEmpty(
  WidgetTester tester,
  String line,
  String action, {
  required String reason,
}) async {
  if (list.evaluate().isNotEmpty) {
    await tester.drag(list, const Offset(0, -2000));
    await tester.pumpAndSettle();
  }
  expect(tester.takeException(), isNull, reason: reason);
  final state = find.byType(VistaEmptyState);
  expect(
    find.descendant(of: state, matching: find.text(line)),
    findsOneWidget,
    reason: reason,
  );
  final button = find.descendant(
    of: state,
    matching: find.widgetWithText(VistaPillButton, action),
  );
  expect(button.hitTestable(), findsWidgets, reason: reason);
  expectPillClear(tester, button);
}

/// Pushes [route] over whatever is showing, as a tap there would.
Future<void> pushOver(WidgetTester tester, Route<void> route) async {
  final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
  // Not awaited: the route's future ends when it pops.
  unawaited(nav.push(route));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_loadFonts);
  setUp(() {
    Scenario.reset();
    SettingsState.reset();
  });

  for (final MapEntry(key: name, value: (size, padding)) in small.entries) {
    testWidgets('every core list renders an emptied scenario without '
        'overflow or exception on $name at 1.3x', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      emptyScenario();
      Future<void> open({Widget? home, int? tab}) async {
        await pumpApp(tester, home: home, size: size, padding: padding);
        if (tab != null) {
          AppShell.tab.value = tab;
          await tester.pumpAndSettle();
        }
      }

      await open(
        home: const Scaffold(body: HomeScreen(feed: [])),
      );
      await expectEmpty(
        tester,
        'No calls to show',
        'Explore markets',
        reason: '$name Home feed',
      );

      // Portfolio: Figma's empty widgets (done 636:5423), all the way down.
      await open(tab: AppShell.portfolio);
      await tester.drag(list, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$name Portfolio');
      await tester.drag(list, const Offset(0, 2000));
      await tester.pumpAndSettle();
      expect(find.text('No open positions'), findsOneWidget);

      // Every position, order and closed trade: the lists page.
      await pushOver(tester, PortfolioListsScreen.route());
      await expectEmpty(
        tester,
        'No positions yet',
        'Explore markets',
        reason: '$name Positions',
      );
      await tester.tap(find.text('Orders'));
      await tester.pumpAndSettle();
      await expectEmpty(
        tester,
        'No open orders',
        'Explore markets',
        reason: '$name Open orders',
      );

      await open(home: const ReceiptsScreen(author: PortfolioMock.handle));
      await expectEmpty(
        tester,
        'No call receipts for ${PortfolioMock.handle} in fixture-v1',
        'Explore markets',
        reason: '$name Receipts',
      );
      expect(
        find.descendant(
          of: find.byType(VistaEmptyState),
          matching: find.text('No paper orders yet'),
        ),
        findsOneWidget,
        reason: name,
      );

      await open(home: const LedgerScreen());
      await expectEmpty(
        tester,
        'No fee credits yet',
        'Explore markets',
        reason: '$name Ledger',
      );

      await open(home: const FollowListScreen());
      await expectEmpty(
        tester,
        'No followers yet',
        'Make a call',
        reason: '$name Followers',
      );
      await tester.tap(find.text('Following').first);
      await tester.pumpAndSettle();
      await expectEmpty(
        tester,
        'Not following anyone yet',
        'Find people',
        reason: '$name Following',
      );

      await open(
        home: const ProfileScreen(handle: 'pip.eth', tab: ProfileTab.calls),
      );
      await expectEmpty(
        tester,
        'No calls from pip.eth yet',
        'Explore markets',
        reason: '$name Profile calls',
      );

      // The seeded failure's Retry keeps clear of the pill too.
      Scenario.marketsLoadFails.value = true;
      await open(tab: 1);
      await expectEmpty(tester, loadFailed, 'Retry', reason: '$name Explore');
    });
  }

  testWidgets('Explore markets leads to Explore, from a tab or a pushed list', (
    tester,
  ) async {
    emptyScenario();
    await pumpApp(tester);
    // Portfolio's empty Positions card leads there too.
    AppShell.tab.value = AppShell.portfolio;
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(VistaPaperPill, 'Explore'));
    await tester.pumpAndSettle();
    expect(AppShell.tab.value, 1);
    expect(find.text('Trending assets'), findsOneWidget);

    // From a pushed list it closes the list first.
    AppShell.tab.value = AppShell.portfolio;
    await tester.pumpAndSettle();
    await pushOver(tester, FollowListScreen.route(initialTab: 1));
    expect(find.byType(FollowListScreen), findsOneWidget);
    await tester.tap(find.text('Find people'));
    await tester.pumpAndSettle();
    expect(find.byType(FollowListScreen), findsNothing);
    expect(AppShell.tab.value, AppShell.people);
    expect(find.byType(PeopleScreen), findsOneWidget);

    // Open orders' own action, on the lists page.
    AppShell.tab.value = AppShell.portfolio;
    await tester.pumpAndSettle();
    await pushOver(tester, PortfolioListsScreen.route(initialTab: 1));
    await tester.ensureVisible(find.text('Explore markets'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Explore markets'));
    await tester.pumpAndSettle();
    expect(AppShell.tab.value, AppShell.explore, reason: 'Open orders');

    // Every other list's own action. Each list is the first route here, so
    // nothing pops: the tab is what the tap changes.
    final actions = find.descendant(
      of: find.byType(VistaEmptyState),
      matching: find.widgetWithText(VistaPillButton, 'Explore markets'),
    );
    Future<void> tapEach(Widget screen, int count, {String? segment}) async {
      await pumpApp(tester, home: screen);
      if (segment != null) {
        await tester.tap(find.text(segment).first);
        await tester.pumpAndSettle();
      }
      await tester.drag(list, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(actions, findsNWidgets(count), reason: '$screen');
      for (var i = 0; i < count; i++) {
        AppShell.tab.value = 0;
        await tester.ensureVisible(actions.at(i));
        await tester.pumpAndSettle();
        await tester.tap(actions.at(i));
        await tester.pumpAndSettle();
        expect(AppShell.tab.value, AppShell.explore, reason: '$screen #$i');
      }
    }

    await tapEach(const Scaffold(body: HomeScreen(feed: [])), 1);
    await tapEach(const ReceiptsScreen(author: PortfolioMock.handle), 2);
    await tapEach(const LedgerScreen(), 1);
    await pumpApp(tester, home: const FollowListScreen());
    await tester.tap(find.text('Make a call'));
    await tester.pumpAndSettle();
    expect(find.byType(PickPositionSheet), findsOneWidget);
    expect(find.text('Explore markets'), findsOneWidget);
    await tapEach(
      const ProfileScreen(handle: 'pip.eth', tab: ProfileTab.calls),
      1,
    );
  });

  testWidgets('Clear search brings back an emptied follow search', (
    tester,
  ) async {
    await pumpApp(tester, home: const FollowListScreen());
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.byType(VistaPersonRow), findsNothing);
    expect(find.text('No matches'), findsOneWidget);
    await tester.tap(find.text('Clear search'));
    await tester.pumpAndSettle();
    expect(find.byType(VistaPersonRow), findsWidgets);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, isEmpty);
  });

  testWidgets('Simulate load failure: only the Explore list fails; Retry '
      'clears the toggle and loads it', (tester) async {
    await pumpApp(tester);
    Future<void> openSettings() async {
      AppShell.tab.value = AppShell.portfolio;
      await tester.pumpAndSettle();
      await pushOver(tester, SettingsScreen.route());
      // Presenter-only, at the bottom.
      await tester.scrollUntilVisible(failureSwitch, 200, scrollable: list);
      await tester.pumpAndSettle();
    }

    await openSettings();
    expect(tester.widget<VistaSwitch>(failureSwitch).value, isFalse);
    await tester.tap(failureSwitch);
    await tester.pumpAndSettle();
    expect(tester.widget<VistaSwitch>(failureSwitch).value, isTrue);
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();

    // No other tab depends on it. The pushed lists (Receipts, Ledger,
    // Follow) are checked with it on in 'seeded lists show no empty state'.
    for (final (tab, loaded) in [
      (AppShell.home, find.byType(TradeIdeaCard)),
      (AppShell.people, find.bySemanticsLabel('Search people')),
      (AppShell.portfolio, find.bySemanticsLabel('See all')),
    ]) {
      AppShell.tab.value = tab;
      await tester.pumpAndSettle();
      expect(loaded, findsWidgets, reason: 'tab $tab');
      expect(find.text(loadFailed), findsNothing, reason: 'tab $tab');
    }

    AppShell.tab.value = 1;
    await tester.pumpAndSettle();
    expect(find.text(loadFailed), findsOneWidget);
    expect(find.text('Trending assets'), findsNothing);

    await tester.tap(find.widgetWithText(VistaPillButton, 'Retry'));
    await tester.pumpAndSettle();
    expect(find.text(loadFailed), findsNothing);
    expect(find.text('Trending assets'), findsOneWidget);

    // Retry turned the toggle off.
    await openSettings();
    expect(tester.widget<VistaSwitch>(failureSwitch).value, isFalse);
  });

  testWidgets('Explore keeps its scroll offset across a failure and Retry', (
    tester,
  ) async {
    // Small enough that the markets list scrolls.
    await pumpApp(tester, size: const Size(360, 640));
    AppShell.tab.value = 1;
    await tester.pumpAndSettle();
    final markets = find
        .ancestor(
          of: find.text('Trending assets'),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.drag(markets, const Offset(0, -300));
    await tester.pumpAndSettle();
    double offset() =>
        Scrollable.of(tester.element(find.text('Trending assets')))
            .position
            .pixels;
    final before = offset();
    expect(before, greaterThan(0));

    Scenario.marketsLoadFails.value = true;
    await tester.pumpAndSettle();
    expect(find.text(loadFailed), findsOneWidget);
    await tester.tap(find.widgetWithText(VistaPillButton, 'Retry'));
    await tester.pumpAndSettle();
    expect(Scenario.marketsLoadFails.value, isFalse);
    expect(find.text('Trending assets'), findsOneWidget);
    expect(offset(), before);
  });

  testWidgets('seeded lists show no empty state, with the load failure on', (
    tester,
  ) async {
    Scenario.reset(withMarket: true);
    Scenario.placeOrder(ethLong('paper-fill'));
    // Only the Explore list reads the toggle.
    Scenario.marketsLoadFails.value = true;
    // Tall enough to build every row, so no stray state stays unbuilt.
    const tall = Size(402, 3000);
    await pumpApp(tester, size: tall);
    AppShell.tab.value = AppShell.portfolio;
    await tester.pumpAndSettle();
    expect(find.text('No open positions'), findsNothing, reason: 'Portfolio');
    await pushOver(tester, PortfolioListsScreen.route());
    expect(find.byType(VistaEmptyState), findsNothing, reason: 'Positions');
    await tester.tap(find.text('Orders'));
    await tester.pumpAndSettle();
    expect(find.byType(VistaEmptyState), findsNothing, reason: 'Open orders');
    Navigator.of(tester.element(find.byType(PortfolioListsScreen))).pop();
    await tester.pumpAndSettle();

    for (final screen in const [
      ReceiptsScreen(author: PortfolioMock.handle),
      LedgerScreen(),
      FollowListScreen(),
    ]) {
      await pumpApp(tester, home: screen, size: tall);
      expect(find.byType(VistaEmptyState), findsNothing, reason: '$screen');
    }
  });
}
