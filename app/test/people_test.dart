import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/app_shell.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/market/trader_market_screen.dart';
import 'package:vista_colosseum/features/people/follow_state.dart';
import 'package:vista_colosseum/features/people/people_screen.dart';
import 'package:vista_colosseum/features/profile/profile_screen.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

/// The app's fonts, so text measures as it does on a phone.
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

  Future<void> openPeople(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    AppShell.tab.value = AppShell.people;
    await tester.pumpAndSettle();
    expect(find.byType(PeopleScreen), findsOneWidget);
  }

  Future<void> openBoard(WidgetTester tester) async {
    final link = find.text('Full board ›');
    await tester.scrollUntilVisible(
      link,
      250,
      scrollable: find
          .descendant(
            of: find.byType(PeopleScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await Scrollable.ensureVisible(tester.element(link), alignment: 0.45);
    await tester.pumpAndSettle();
    await tester.tap(link);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trader rankings ›'));
    await tester.pumpAndSettle();
  }

  /// The handles of the ranked rows, top to bottom.
  List<String> ranked(WidgetTester tester) => [
    for (final s in tester.widgetList<Semantics>(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics && (w.properties.label ?? '').startsWith('Number '),
      ),
    ))
      s.properties.label!.split(', ')[1],
  ];

  testWidgets('For You ranks top gainers; the other sorts re-rank', (
    tester,
  ) async {
    await openPeople(tester);
    await openBoard(tester);
    expect(find.text('Top Traders'), findsWidgets);
    // By the market's 24-hour change: Nova +15.3%, Orion +12.6%, Kairo +8.9%.
    expect(ranked(tester).take(3), ['Nova', 'Orion', 'Kairo']);
    // Rows show the market's price and its change.
    expect(
      find.bySemanticsLabel(RegExp(r'Nova, \$0\.1980, \+15\.3% today')),
      findsOneWidget,
    );
    Future<void> sortBy(String chip) async {
      await tester.ensureVisible(find.text(chip));
      await tester.pumpAndSettle();
      await tester.tap(find.text(chip));
      await tester.pumpAndSettle();
    }

    await sortBy('Most right');
    expect(ranked(tester).first, 'Zenith'); // 77% right
    expect(find.text('Battle wins'), findsNothing);
    await sortBy('Market cap');
    expect(ranked(tester).first, 'Orion'); // $41.2M
  });

  testWidgets('Follow on the spotlight; the Following tab lists them', (
    tester,
  ) async {
    await openPeople(tester);
    expect(FollowState.isFollowing('Orion'), isFalse);
    await tester.tap(find.bySemanticsLabel('Follow Orion'));
    await tester.pumpAndSettle();
    expect(FollowState.isFollowing('Orion'), isTrue);
    expect(find.bySemanticsLabel('Following Orion'), findsOneWidget);
    await openBoard(tester);

    // No "People you follow" row or › any more: a tab beside Top Traders.
    expect(find.text('People you follow'), findsNothing);
    expect(find.bySemanticsLabel('All Top Traders'), findsNothing);
    await tester.tap(
      find.descendant(
        of: find.byType(VistaUnderlineTabs),
        matching: find.text('Following'),
      ),
    );
    await tester.pumpAndSettle();
    // Orion joins the traders you already follow (lunaq, kilo.sol), and
    // the sort chips are Top Traders' only.
    final shown = [
      for (final s in tester.widgetList<Semantics>(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              (w.properties.label ?? '').contains(r'$') &&
              w.properties.button == true,
        ),
      ))
        s.properties.label!.split(', ').first,
    ];
    expect(shown, containsAll(['Orion', 'lunaq', 'kilo.sol']));
    expect(find.text('Most right'), findsNothing);
  });

  testWidgets('the Following tab with no one followed says so and offers '
      'Top Traders', (tester) async {
    Scenario.followed.value = const {};
    await openPeople(tester);
    await openBoard(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(VistaUnderlineTabs),
        matching: find.text('Following'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Not following anyone yet'), findsOneWidget);
    await tester.tap(find.text('See Top Traders'));
    await tester.pumpAndSettle();
    expect(find.text('Most right'), findsOneWidget);
  });

  testWidgets('a row opens the trader\'s profile', (tester) async {
    await openPeople(tester);
    await openBoard(tester);
    await tester.tap(find.bySemanticsLabel(RegExp(r'^Number 2, ')));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
  });

  testWidgets('Top Traders lists the whole ranking on the page, no ›', (
    tester,
  ) async {
    await openPeople(tester);
    await openBoard(tester);
    expect(find.bySemanticsLabel('All Top Traders'), findsNothing);
    // Every established trader, not just the top five.
    expect(ranked(tester).length, greaterThan(5));
  });

  testWidgets('Go to \$NOVA on her profile opens her trader market page', (
    tester,
  ) async {
    await openPeople(tester);
    await openBoard(tester);
    await tester.tap(find.bySemanticsLabel(RegExp(r'^Number 1, Nova, ')));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
    // One button pinned under the page, not a link in the market card
    // (owner, 2026-12-01).
    final go = find.widgetWithText(VistaPillButton, r'Go to $NOVA');
    expect(go, findsOneWidget);
    expect(find.text(r'Go to $NOVA'), findsOneWidget);
    final screen = tester.getSize(find.byType(ProfileScreen));
    expect(tester.getBottomLeft(go).dy, greaterThan(screen.height - 100));
    // It stays put while the page scrolls.
    final before = tester.getTopLeft(go).dy;
    await tester.drag(find.byType(ListView).last, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(go).dy, before);
    await tester.tap(go);
    await tester.pumpAndSettle();
    expect(find.byType(TraderMarketScreen), findsOneWidget);
    // The same price and 24h change People shows for her.
    expect(find.textContaining(r'$0.198'), findsWidgets);
    // The change line shows the size of the move; its arrow says which way.
    expect(find.textContaining('15.30%'), findsWidgets);
  });
}
