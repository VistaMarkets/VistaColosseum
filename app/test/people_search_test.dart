import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/app_shell.dart';
import 'package:vista_colosseum/features/moderation/moderation.dart';
import 'package:vista_colosseum/features/people/people_mock.dart';
import 'package:vista_colosseum/features/people/people_screen.dart';
import 'package:vista_colosseum/features/people/people_search.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_mock.dart';
import 'package:vista_colosseum/features/profile/profile_screen.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/features/profile/trader_profile.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

/// People search, as Explore's: a field under the account bar; focused,
/// the sections give way to everyone findable, narrowed as you type, and
/// Cancel brings them back.
// The search icon opens the field; Cancel or tapping off an empty one
// closes it.
Future<void> _loadFonts() async {
  for (final family in ['OpenRunde', 'OpenRundeTabular']) {
    final loader = FontLoader(family);
    for (final w in ['Regular', 'Medium', 'Semibold', 'Bold']) {
      final bytes = File('assets/fonts/$family-$w.otf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

void main() {
  setUpAll(_loadFonts);
  setUp(() {
    Scenario.reset();
    AppShell.tab.value = 0;
  });

  Future<void> openPeople(
    WidgetTester tester, [
    Size size = const Size(402, 874),
  ]) async {
    tester.view
      ..physicalSize = size * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    AppShell.tab.value = AppShell.people;
    await tester.pumpAndSettle();
  }

  Finder field() => find.descendant(
    of: find.byType(PeopleScreen),
    matching: find.byType(TextField),
  );

  group('matching', () {
    test('everyone findable: People, private accounts and callers; '
        'never you or someone blocked', () {
      final all = PeopleSearch.everyone().map((r) => r.handle).toSet();
      for (final t in PeopleMock.everyone) {
        expect(all, contains(t.handle));
      }
      expect(all, contains('nara'));
      expect(all, contains('kaito.eth'));
      expect(all, isNot(contains(PortfolioMock.handle)));
      Moderation.block('kaito.eth');
      expect(
        PeopleSearch.everyone().map((r) => r.handle),
        isNot(contains('kaito.eth')),
      );
    });

    test('notes: private accounts say so, callers show their record', () {
      final by = {for (final r in PeopleSearch.everyone()) r.handle: r};
      // nara has a market, so she is a public trader (owner, 2026-12-01).
      expect(by['nara']!.trader, isNotNull);
      // No market makes an account private (owner, 2026-12-01), so a
      // caller without one is labelled as nara is.
      expect(by['kaito.eth']!.note, 'Private account');
      expect(by['kaito.eth']!.trader, isNull);
      expect(by[PeopleMock.spotlight]!.trader, isNotNull);
    });

    test('exact, then starts with, then contains; case and @ ignored', () {
      final handles = PeopleSearch.match('@KAITO.ETH').map((r) => r.handle);
      expect(handles.first, 'kaito.eth');
      final k = PeopleSearch.match('k').map((r) => r.handle.toLowerCase());
      final firstContains = k.toList().indexWhere((h) => !h.startsWith('k'));
      if (firstContains != -1) {
        expect(k.skip(firstContains).every((h) => !h.startsWith('k')), isTrue);
      }
      expect(PeopleSearch.match('zzzz-nobody'), isEmpty);
    });
  });

  testWidgets('focusing swaps the sections for everyone; typing narrows; '
      'Cancel brings the sections back', (tester) async {
    await openPeople(tester);
    expect(find.text('CALLER OF THE WEEK'), findsOneWidget);
    // An icon in the bar until opened.
    expect(field(), findsNothing);

    await tester.tap(find.bySemanticsLabel('Search people'));
    await tester.pumpAndSettle();
    expect(field(), findsOneWidget);
    expect(find.text('CALLER OF THE WEEK'), findsNothing);
    expect(find.text('Cancel'), findsOneWidget);

    await tester.enterText(field(), 'kaito');
    await tester.pumpAndSettle();
    expect(find.text('kaito.eth'), findsOneWidget);
    expect(find.text('Private account'), findsOneWidget);

    await tester.enterText(field(), 'zzzz-nobody');
    await tester.pumpAndSettle();
    expect(find.text('No matches'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('CALLER OF THE WEEK'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    expect(field(), findsNothing);
  });

  testWidgets('a caller opens their private profile; a trader the full one', (
    tester,
  ) async {
    await openPeople(tester);
    await tester.tap(find.bySemanticsLabel('Search people'));
    await tester.pumpAndSettle();
    await tester.enterText(field(), 'kaito');
    await tester.pumpAndSettle();
    await tester.tap(find.text('kaito.eth'));
    await tester.pumpAndSettle();
    expect(find.text('Private account'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();

    await tester.enterText(field(), PeopleMock.spotlight);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(PeopleScreen),
        matching: find.byWidgetPredicate(
          (w) => w is Text && w.data == PeopleMock.spotlight,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
  });

  testWidgets('a result opens a profile where you can follow them', (
    tester,
  ) async {
    await openPeople(tester);
    await tester.tap(find.bySemanticsLabel('Search people'));
    await tester.pumpAndSettle();
    await tester.enterText(field(), 'kaito');
    await tester.pumpAndSettle();
    expect(Scenario.followed.value, isNot(contains('kaito.eth')));
    await tester.tap(find.text('kaito.eth'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Follow'));
    await tester.pumpAndSettle();
    expect(Scenario.followed.value, contains('kaito.eth'));
  });

  testWidgets('results fit a small phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openPeople(tester, const Size(375, 667));
    await tester.tap(find.bySemanticsLabel('Search people'));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'caller of the week shows the graded record and opens the profile',
    (tester) async {
      await openPeople(tester);
      final caller = PeopleMock.spotlight;
      // The call record once established, else the trading record with its
      // count: never a bare percentage.
      final mine = Scenario.record(caller);
      final record = mine.shownHitRatePct != null
          ? mine.rightLabel!
          : rightLabelOf(
                  TraderProfile.of(caller).settled,
                  PeopleMock.byHandle(caller)!.mostRight,
                ) ??
                mine.rightLabel!;
      expect(record, isNot(endsWith('% right')));
      final card = find
          .ancestor(
            of: find.text('CALLER OF THE WEEK'),
            matching: find.byType(Stack),
          )
          .first;
      Finder inside(Finder element) =>
          find.descendant(of: card, matching: element);
      expect(inside(find.text(caller)), findsOneWidget);
      expect(inside(find.text(record)), findsOneWidget);
      expect(inside(find.bySemanticsLabel('Follow $caller')), findsOneWidget);
      expect(inside(find.text(PeopleMock.byHandle(caller)!.bio)), findsNothing);
      await tester.tap(inside(find.text(caller)));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
    },
  );
}
