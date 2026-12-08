import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/account/account_state.dart';
import 'package:vista_colosseum/features/calls/calls_store.dart';
import 'package:vista_colosseum/features/people/people_mock.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_mock.dart';
import 'package:vista_colosseum/features/profile/profile_screen.dart';
import 'package:vista_colosseum/features/profile/trader_profile.dart';
import 'package:vista_colosseum/features/trade/caller_thread.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'receipts_test.dart' show pumpApp;

/// Someone who makes calls but has no market opens as a private profile:
/// their public calls, and no "Go to" a market that isn't there.
void main() {
  setUp(Scenario.reset);

  Future<void> open(WidgetTester tester, String handle) async {
    await pumpApp(tester, home: const Scaffold());
    Navigator.of(tester.element(find.byType(Scaffold)))
        .push(ProfileScreen.route(handle));
    await tester.pumpAndSettle();
  }

  final callersOnly = {
    for (final t in CallsStore.all.value)
      if (t.handle != PortfolioMock.handle &&
          TraderProfile.of(t.handle).market == null &&
          PeopleMock.byHandle(t.handle) == null)
        t.handle,
  }.toList();

  test('the demo has callers without a market', () {
    expect(callersOnly, isNotEmpty);
    for (final h in callersOnly) {
      expect(ProfileScreen.isPrivate(h), isTrue, reason: h);
    }
  });

  testWidgets('a caller without a market opens the private layout', (
    tester,
  ) async {
    final handle = callersOnly.first;
    await open(tester, handle);
    expect(find.text('Private account'), findsOneWidget);
    expect(find.textContaining(r'Go to $'), findsNothing);
    expect(find.text('Positions are private'), findsOneWidget);
    expect(find.text(TraderProfile.of(handle).bio), findsOneWidget);
  });

  testWidgets('no market, no Record tab', (tester) async {
    expect(TraderProfile.of('kaito.eth').market, isNull);
    await pumpApp(tester, home: const ProfileScreen(handle: 'kaito.eth'));
    final tabs = tester.widget<VistaTitleTabs>(find.byType(VistaTitleTabs));
    expect(tabs.labels, ['Calls']);
    expect(find.text('Record'), findsNothing);
  });

  testWidgets('every call on a profile sits in the same order card', (
    tester,
  ) async {
    await pumpApp(
      tester,
      home: const ProfileScreen(handle: 'kaito.eth'),
      size: const Size(402, 3000),
    );
    final takes = CallsStore.all.value
        .where((t) => t.handle == 'kaito.eth')
        .toList();
    // Backed calls and feed calls alike: one card per call.
    expect(takes.any((t) => t.call == null), isTrue);
    expect(find.byType(CallOrderCard), findsNWidgets(takes.length));
  });

  testWidgets('a private profile opens on Calls, even from a Record link', (
    tester,
  ) async {
    await pumpApp(tester, home: const Scaffold());
    Navigator.of(tester.element(find.byType(Scaffold)))
        .push(ProfileScreen.route('mirin', tab: ProfileTab.record));
    await tester.pumpAndSettle();
    final tabs = tester.widget<VistaTitleTabs>(find.byType(VistaTitleTabs));
    // Private means no market, so no Record either (owner, 2026-12-01).
    expect(tabs.labels, ['Calls']);
    expect(tabs.selectedIndex, 0);
  });

  testWidgets('a trader with a market keeps the full profile and Go to', (
    tester,
  ) async {
    final handle = CallsStore.all.value
        .map((t) => t.handle)
        .firstWhere((h) => TraderProfile.of(h).market != null);
    expect(ProfileScreen.isPrivate(handle), isFalse);
    await open(tester, handle);
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.textContaining(r'Go to $'), findsOneWidget);
  });

  group('every account is private or has a market (owner, 2026-12-01)', () {
    // On People but with no market: private, not a half-public page.
    final peopleOnly = [
      for (final t in PeopleMock.everyone)
        if (TraderProfile.of(t.handle).market == null) t.handle,
    ];

    test('People\'s traders without a market are private', () {
      for (final h in peopleOnly) {
        expect(ProfileScreen.isPrivate(h), isTrue, reason: h);
      }
    });

    testWidgets('a public page always has its market to go to', (tester) async {
      for (final t in PeopleMock.everyone) {
        if (ProfileScreen.isPrivate(t.handle)) continue;
        expect(TraderProfile.of(t.handle).market, isNotNull, reason: t.handle);
      }
    });

    testWidgets('your page with no market is private and offers to make one', (
      tester,
    ) async {
      Scenario.reset(withMarket: false);
      await open(tester, PortfolioMock.handle);
      expect(find.text('Positions are private'), findsOneWidget);
      expect(find.textContaining('Make a market to share'), findsOneWidget);
      expect(find.textContaining('Holding now'), findsNothing);
      expect(
        find.widgetWithText(VistaPillButton, 'Make a market'),
        findsOneWidget,
      );
      expect(find.textContaining(r'Go to $'), findsNothing);
    });

    testWidgets('with a market, your page is public with Go to', (
      tester,
    ) async {
      Scenario.reset(withMarket: false);
      AccountState.listMarket('MAYA');
      await open(tester, PortfolioMock.handle);
      expect(find.text('Positions are private'), findsNothing);
      expect(
        find.widgetWithText(VistaPillButton, r'Go to $MAYA'),
        findsOneWidget,
      );
    });
  });
}
