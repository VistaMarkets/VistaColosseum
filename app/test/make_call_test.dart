import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/trade/order_receipt.dart';
import 'package:vista_colosseum/app_shell.dart';
import 'package:vista_colosseum/features/calls/calls_store.dart';
import 'package:vista_colosseum/features/calls/compose_take_screen.dart';
import 'package:vista_colosseum/features/calls/make_call.dart';
import 'package:vista_colosseum/features/market/your_market_screen.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_mock.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

/// Make a call: Home's + and Your market's button both pick one of your
/// positions, then write the call over it.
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

  Future<void> launch(WidgetTester tester, [Widget? home]) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      home == null ? const VistaApp() : VistaApp(home: home),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Home has + at the top right: pick a position, write, post', (
    tester,
  ) async {
    await launch(tester);
    final before = CallsStore.all.value.length;
    await tester.tap(find.bySemanticsLabel('Make a call'));
    await tester.pumpAndSettle();
    expect(find.byType(PickPositionSheet), findsOneWidget);
    expect(
      find.text('Pick the position your call is backed by.'),
      findsOneWidget,
    );
    final first = Scenario.positions.value.first;
    await tester.tap(
      find.descendant(
        of: find.byType(PickPositionSheet),
        matching: find.text(first.title),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ComposeTakeScreen), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Holding this into Friday');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Post').first);
    await tester.pumpAndSettle();
    // Posted, and its receipt says so (Figma done 395:4103): POSTED in the
    // band, the call's words, the side taken and the position behind it.
    expect(find.byType(ComposeTakeScreen), findsNothing);
    final receipt = find.byType(OrderReceiptSheet);
    expect(receipt, findsOneWidget);
    expect(
      tester.widget<OrderReceiptSheet>(receipt).kind,
      OrderReceiptKind.posted,
    );
    Finder inReceipt(Finder f) => find.descendant(of: receipt, matching: f);
    expect(inReceipt(find.text('Call')), findsOneWidget);
    expect(inReceipt(find.text('Holding this into Friday')), findsOneWidget);
    expect(inReceipt(find.text('YOUR SIDE')), findsOneWidget);
    expect(inReceipt(find.text('BACKED BY')), findsOneWidget);
    expect(inReceipt(find.text('Share call')), findsOneWidget);
    await tester.tap(inReceipt(find.text('Done')));
    await tester.pumpAndSettle();
    expect(receipt, findsNothing);
    expect(CallsStore.all.value.length, before + 1);
    expect(
      CallsStore.all.value.any(
        (t) =>
            t.handle == PortfolioMock.handle &&
            t.body == 'Holding this into Friday',
      ),
      isTrue,
    );
  });

  testWidgets('Your market\'s Make a call opens the same sheet', (
    tester,
  ) async {
    await launch(tester, const YourMarketScreen());
    await tester.tap(find.text('Make a call'));
    await tester.pumpAndSettle();
    expect(find.byType(PickPositionSheet), findsOneWidget);
    expect(find.textContaining('not in the demo yet'), findsNothing);
  });

  testWidgets('Account’s empty call card opens the call position picker', (
    tester,
  ) async {
    Scenario.callReceipts.value = const [];
    await launch(tester);
    await tester.tap(find.bySemanticsLabel('Account'));
    await tester.pumpAndSettle();
    final card = find.bySemanticsLabel('Your calls. No calls yet. Make a call');
    await tester.scrollUntilVisible(
      card,
      240,
      scrollable: find.byType(Scrollable).first,
    );
    // Clear of the floating tab bar: pending orders under Positions push
    // the card to the bottom edge.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.byType(PickPositionSheet), findsOneWidget);
  });

  testWidgets('no positions: the sheet says why and points to Explore', (
    tester,
  ) async {
    Scenario.positions.value = const [];
    await launch(tester);
    await tester.tap(find.bySemanticsLabel('Make a call'));
    await tester.pumpAndSettle();
    expect(
      find.text('Every call is backed by a position. Open one first.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Explore markets'));
    await tester.pumpAndSettle();
    expect(find.byType(PickPositionSheet), findsNothing);
    expect(AppShell.tab.value, AppShell.explore);
  });

  testWidgets('the compose page is Figma\'s make call page (248:3792)', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: ComposeTakeScreen(position: Scenario.positions.value.first),
      ),
    );
    await tester.pumpAndSettle();
    // Your strip, as a draft on your own open position.
    expect(find.text('Draft'), findsOneWidget);
    expect(find.textContaining(' / Holding'), findsOneWidget);
    expect(find.text("What's your call?"), findsOneWidget);
    // The position under it, its move since entry.
    expect(find.text('since entry'), findsOneWidget);
    expect(find.text('280'), findsOneWidget);
    // Submit Call waits for text, then posts like Post.
    expect(find.text('Submit Call'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Breakout holds above 3k.');
    await tester.pump();
    expect(find.text('256'), findsOneWidget);
  });
}
