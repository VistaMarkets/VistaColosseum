import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/home/mock_trade_idea.dart';
import 'package:vista_colosseum/core/numeric/decimal_ops.dart' show toPixels;
import 'package:vista_colosseum/features/portfolio/portfolio_mock.dart';
import 'package:vista_colosseum/features/trade/order_receipt.dart';
import 'package:vista_colosseum/features/trade/order_ticket.dart';
import 'package:vista_colosseum/charting/dot_matrix_chart.dart';
import 'package:vista_colosseum/features/trade/caller_thread.dart' show CallerFace;
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'order_ticket_test.dart' show acceptRiskWarning, captureHaptics;

Future<void> _loadFonts() async {
  for (final family in ['OpenRunde', 'OpenRundeTabular']) {
    final loader = FontLoader(family);
    for (final weight in ['Regular', 'Medium', 'Semibold', 'Bold']) {
      final bytes = File('assets/fonts/$family-$weight.otf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

Future<void> _open(
  WidgetTester tester, {
  TradeIdea? call,
  TradeSide side = TradeSide.long,
  Size size = const Size(402, 874),
  String symbol = 'ETH',
  bool pill = false,
}) async {
  tester.view
    ..physicalSize = size * 3
    ..devicePixelRatio = 3
    ..padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final price = ValueNotifier(Decimal.parse('2968'));
  addTearDown(price.dispose);
  await tester.pumpWidget(
    VistaApp(
      simulationPill: pill,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showKeypadOrderTicket(
              context,
              symbol: call?.ticker ?? symbol,
              side: call?.side ?? side,
              call: call,
              sourceCallId: call == null ? null : 'call-123',
              price: price,
            ),
            child: const Text('Trade'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await _tap(tester, 'Trade');
}

Future<void> _tap(WidgetTester tester, String label) async {
  // The review's Confirm arms after a tap's length.
  await tester.pump(const Duration(milliseconds: 400));
  final button = find.text(label).hitTestable();
  await tester.tap(button.first);
  await tester.pumpAndSettle();
}

Future<void> _semantic(WidgetTester tester, String label) async {
  final button = find.bySemanticsLabel(label);
  await tester.ensureVisible(button);
  // The review's Confirm arms after a tap's length.
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_loadFonts);
  setUp(Scenario.reset);

  testWidgets('asset opens the keypad and limit orders require confirmation', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text(r'$200'), findsOneWidget);
    expect(find.text(r'$400 position at 2x'), findsOneWidget);
    expect(find.text('Add stop loss'), findsOneWidget);
    expect(tester.getRect(find.byKey(KeypadOrderTicket.placeKey)).top, 778);

    await _tap(tester, 'Limit');
    await _semantic(tester, 'Limit price');
    for (final label in ['2', '9', '0', '0', '.', '5']) {
      await _tap(tester, label);
    }
    expect(find.text(r'$2,900.5'), findsOneWidget);
    await _semantic(tester, 'Cash to use');
    await _tap(tester, 'Clear');
    await _tap(tester, '9');
    await _tap(tester, '0');
    await _tap(tester, 'Review order');
    expect(Scenario.openOrders.value, hasLength(OpenOrdersMock.orders.length));
    expect(find.text(r'$2,900.50'), findsOneWidget);
    await _tap(tester, 'Confirm limit');
    final order = Scenario.openOrders.value.first;
    expect(order.limitPrice, Decimal.parse('2900.5'));
    expect(order.leverage, 2);
    expect(order.takeProfit, isNull);
    expect(order.stopLoss, isNull);
    expect(find.bySemanticsLabel('Order submitted'), findsOneWidget);
  });

  testWidgets('Market to Limit morphs the cash card instead of jumping', (
    tester,
  ) async {
    await _open(tester);
    final market = find.byKey(const ValueKey('cash-market'));
    final limit = find.byKey(const ValueKey('cash-limit'));
    expect(market, findsOneWidget);
    expect(limit, findsNothing);

    await tester.tap(find.text('Limit').hitTestable().first);
    await tester.pump();
    await tester.pump(VistaMotion.state ~/ 2);
    // Mid-way both layouts are drawn: the old fading, the new arriving.
    expect(market, findsOneWidget);
    expect(limit, findsOneWidget);
    await tester.pumpAndSettle();
    expect(market, findsNothing);
    expect(limit, findsOneWidget);
    expect(find.text('Limit price'), findsOneWidget);

    // And back.
    await tester.tap(find.text('Market').hitTestable().first);
    await tester.pumpAndSettle();
    expect(market, findsOneWidget);
    expect(limit, findsNothing);
  });

  testWidgets('backing a call carries independent exits and copy attribution', (
    tester,
  ) async {
    await _open(tester, call: mockTradeIdea);
    expect(find.text(mockTradeIdea.question), findsOneWidget);
    expect(find.text(mockTradeIdea.callerHandle), findsOneWidget);
    await _tap(tester, 'Add stop loss');
    expect(find.text('Set exits'), findsOneWidget);
    expect(find.text('Stop loss'), findsOneWidget);
    expect(find.text('Take profit'), findsOneWidget);
    expect(find.text('Off'), findsNWidgets(4));

    await _semantic(tester, 'Stop loss 3%');
    await _semantic(tester, 'Take profit 5%');
    await _semantic(tester, 'Increase take profit distance');
    await _tap(tester, 'Open ETH Long');
    expect(Scenario.receipts.value, isEmpty);
    expect(find.text(r'$2,878.96'), findsOneWidget);
    expect(find.text(r'$3,146.08'), findsOneWidget);
    // Figma 1014:6640: the copy fee is the receipt's own row.
    expect(find.text('COPY FEE'), findsOneWidget);
    expect(find.text(r'$5.00 to @kaito.eth'), findsOneWidget);
    await _semantic(tester, 'Confirm long');
    final receipt = Scenario.receipts.value.single;
    expect(receipt.sourceCallId, 'call-123');
    expect(receipt.sourceAuthorHandle, mockTradeIdea.callerHandle);
    expect(receipt.copyFeeCents, 500);
    final position = Scenario.positions.value.first;
    expect(position.detail.stopLoss, Decimal.parse('2878.96'));
    expect(position.detail.takeProfit, Decimal.parse('3146.08'));
  });

  testWidgets('custom leverage updates the position and persists with Done', (
    tester,
  ) async {
    await _open(tester, call: mockTradeIdea);
    await _tap(tester, 'Custom');
    expect(find.text('Set leverage'), findsOneWidget);
    // The header names it; the row gives the label's room to the bar.
    expect(find.text('Leverage'), findsNothing);
    final slider = find.byType(Slider);
    final rect = tester.getRect(slider);
    await tester.tapAt(Offset(rect.left + rect.width * .875, rect.center.dy));
    await tester.pumpAndSettle();
    expect(find.text('9x'), findsOneWidget);
    expect(find.text('Moderate'), findsOneWidget);
    expect(find.text(r'$1,800 position at 9x'), findsOneWidget);
    await _tap(tester, 'Done');
    expect(find.byType(Slider), findsNothing);
    expect(find.text(r'$1,800 position at 9x'), findsOneWidget);
  });

  testWidgets('first-time review waits for the risk warning', (tester) async {
    Scenario.switchPersona();
    await _open(tester, side: TradeSide.short);
    await _tap(tester, 'Review order');
    await acceptRiskWarning(tester);
    expect(find.text('SHORT'), findsOneWidget);
    expect(find.text('ETH 2x'), findsOneWidget);
    expect(Scenario.receipts.value, isEmpty);
    // No title bar on the review: Cancel goes back to the keypad.
    await _tap(tester, 'Cancel');
    expect(find.byKey(const ValueKey('Review order')), findsNothing);
    expect(find.byType(KeypadOrderTicket), findsOneWidget);
    expect(Scenario.receipts.value, isEmpty);
  });

  testWidgets('short phone can scroll the keypad at 1.3× text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, call: mockTradeIdea, size: const Size(320, 568));
    await _semantic(tester, 'Custom');
    expect(find.text('Set leverage'), findsOneWidget);
    await _tap(tester, 'Done');
    await _semantic(tester, 'Add stop loss');
    await _semantic(tester, 'Take profit 5%');
    expect(find.text(r'$3,116.40'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("a trader market's call opens the keypad with no leverage, "
      'no liquidation, and a taller chart', (tester) async {
    final semantics = tester.ensureSemantics();
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3
      ..padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
    addTearDown(tester.view.reset);
    final nova = mockFeed.firstWhere((idea) => idea.ticker == 'Nova');
    // Home's Long and Short reach every call through showCallOrderTicket.
    await tester.pumpWidget(
      VistaApp(
        simulationPill: false,
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                for (final (label, idea) in [
                  ('Asset', mockTradeIdea),
                  ('Trader', nova),
                ])
                  TextButton(
                    onPressed: () => showCallOrderTicket(
                      context,
                      idea: idea,
                      sourceCallId: 'call-${idea.ticker}',
                    ),
                    child: Text(label),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    double cashTop() =>
        tester.getRect(find.bySemanticsLabel(RegExp('^Cash to use'))).top;

    await _tap(tester, 'Asset');
    final asset = cashTop();
    expect(find.text('Leverage'), findsOneWidget);
    Navigator.of(tester.element(find.byType(KeypadOrderTicket))).pop();
    await tester.pumpAndSettle();

    await _tap(tester, 'Trader');
    expect(find.byType(KeypadOrderTicket), findsOneWidget);
    // A trader's market trades at 1×, paid in full: nothing to choose and
    // no liquidation. The leverage row's 58 goes to the chart, so the cash
    // input sits that much lower.
    expect(find.text('Leverage'), findsNothing);
    expect(find.text('1x'), findsNothing);
    expect(find.text('Custom'), findsNothing);
    expect(find.text(r'$200 position'), findsOneWidget);
    expect(find.textContaining('EST. LIQ.'), findsNothing);
    expect(cashTop() - asset, 58);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets("the caller's face sits on the chart where they called, in "
      'their side\'s ring', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, call: mockTradeIdea);
    // kaito.eth went long 5h ago; the chart is the last 23 hours.
    final face = find.bySemanticsLabel("kaito.eth's long entry, 5h ago");
    expect(face, findsOneWidget);
    final mark = tester.widget<CallerFace>(find.byType(CallerFace));
    expect(mark.handle, 'kaito.eth');
    expect(mark.side, TradeSide.long);
    expect(mark.ring, isTrue);
    // Placed by time: 5h back from now, not where the price last crossed.
    final chart = tester.getRect(find.byType(VistaDotMatrixChart));
    final x = (tester.getCenter(face).dx - chart.left) / chart.width;
    expect(x, closeTo(1 - 5 / 23, .03));
    semantics.dispose();
  });

  testWidgets('a new leverage zooms the chart to take in the liquidation '
      'level', (tester) async {
    await _open(tester, call: mockTradeIdea);
    double edge() => tester
        .widget<VistaDotMatrixChart>(find.byType(VistaDotMatrixChart))
        .open;
    double liquidation(int leverage) =>
        toPixels(roughLiquidation(Decimal.parse('2968'), leverage, long: true));
    // At 2x the range reaches down to the liquidation price.
    expect(edge(), closeTo(liquidation(2), .01));
    await tester.tap(find.text('10x').hitTestable());
    // Mid-zoom, on its way in.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(edge(), greaterThan(liquidation(2)));
    expect(edge(), lessThan(liquidation(10)));
    await tester.pumpAndSettle();
    expect(edge(), closeTo(liquidation(10), .01));
    expect(find.textContaining('EST. LIQ.'), findsOneWidget);
  });

  testWidgets('the review is a receipt: what you pay in the band, the risk '
      'in plain words', (tester) async {
    await _open(tester, call: mockTradeIdea);
    await _tap(tester, 'Open ETH long');
    expect(find.byKey(const ValueKey('Review order')), findsOneWidget);
    expect(
      tester.widget<OrderReceiptSheet>(find.byType(OrderReceiptSheet)).kind,
      OrderReceiptKind.review,
    );
    expect(find.text('YOU PAY'), findsOneWidget);
    expect(find.byKey(const ValueKey('You pay')), findsOneWidget);
    // Figma 1014:6640: the receipt and the buttons; a copy of someone
    // else's call adds only the copy disclosure between (Terms §10).
    expect(find.text('LIQUIDATION'), findsOneWidget);
    expect(find.byKey(const ValueKey('Risk line')), findsNothing);
    expect(find.byType(CopyDisclosure), findsOneWidget);
  });

  testWidgets('a second quick tap on Open does not confirm: Confirm sits '
      'where Open was and arms after a tap', (tester) async {
    await _open(tester, call: mockTradeIdea);
    final open = tester.getCenter(find.byKey(KeypadOrderTicket.placeKey));
    await tester.tapAt(open);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const ValueKey('Review order')), findsOneWidget);
    // Mid-rise both pages are drawn; the review's Confirm is the last.
    // Where Open was is now Confirm: a quick second tap does nothing,
    // and Confirm says so (dimmed, not enabled).
    final confirm = find.byKey(KeypadOrderTicket.placeKey).last;
    expect(
      tester.getSemantics(confirm).flagsCollection.isEnabled,
      Tristate.isFalse,
    );
    await tester.tapAt(tester.getCenter(confirm));
    await tester.pumpAndSettle();
    expect(Scenario.receipts.value, isEmpty);
    expect(find.byKey(const ValueKey('Review order')), findsOneWidget);
    // Once armed, the same tap confirms.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(
      tester.getCenter(find.byKey(KeypadOrderTicket.placeKey)),
    );
    await tester.pumpAndSettle();
    expect(Scenario.receipts.value, hasLength(1));
  });

  testWidgets('the review rises over the keypad, which goes offstage at '
      'rest; Open ticks, not thumps', (tester) async {
    await _open(tester, call: mockTradeIdea);
    final haptics = captureHaptics(tester);
    await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Rising: the receipt is below its place and the keypad still shows.
    final rising = tester.getTopLeft(find.byType(OrderReceiptSheet)).dy;
    expect(find.text('Open ETH long'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byType(OrderReceiptSheet)).dy,
      lessThan(rising),
    );
    // At rest only the review is in the tree.
    expect(find.text('Open ETH long'), findsNothing);
    expect(haptics, ['HapticFeedbackType.selectionClick']);
  });

  testWidgets('a swipe from the left edge takes the review back to the '
      'keypad; a short one springs back', (tester) async {
    await _open(tester, call: mockTradeIdea);
    await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    final size = tester.getSize(find.byType(KeypadOrderTicket));
    final y = size.height / 2;
    // A short drag springs back to the review.
    await tester.dragFrom(Offset(4, y), const Offset(40, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('Review order')), findsOneWidget);
    // Past halfway it goes back to the keypad; nothing was placed.
    await tester.dragFrom(Offset(4, y), Offset(size.width * .7, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('Review order')), findsNothing);
    expect(find.text('Open ETH long'), findsOneWidget);
    expect(Scenario.receipts.value, isEmpty);
  });

  testWidgets('a fill prints the receipt: the band goes grey to Paper and '
      'holds, then the ticket closes with the fill\'s haptic', (tester) async {
    await _open(tester, call: mockTradeIdea);
    await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    final haptics = captureHaptics(tester);
    Color? band() => tester
        .widget<OrderReceiptSheet>(find.byType(OrderReceiptSheet))
        .bandColor;
    expect(band(), OrderReceiptKind.review.band);
    await tester.tapAt(
      tester.getCenter(find.byKey(KeypadOrderTicket.placeKey)),
    );
    await tester.pump();
    await tester.pump(VistaMotion.state);
    // Printed, and holding: still the review, Cancel quiet, no haptic yet.
    expect(band(), VistaColors.paper);
    expect(find.byKey(const ValueKey('Review order')), findsOneWidget);
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Cancel'))
          .flagsCollection
          .isEnabled,
      Tristate.isFalse,
    );
    expect(haptics, isEmpty);
    expect(Scenario.receipts.value, hasLength(1));
    await tester.pumpAndSettle();
    expect(find.byType(KeypadOrderTicket), findsNothing);
    expect(haptics, ['HapticFeedbackType.mediumImpact']);
  });

  testWidgets('Reduce Motion: the review fades in place, and a fill '
      'prints at once but still holds', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _open(tester, call: mockTradeIdea);
    await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    // Mid-fade the receipt is already in its place: nothing rises.
    final midway = tester.getTopLeft(find.byType(OrderReceiptSheet)).dy;
    await tester.pump(VistaMotion.reduced);
    expect(tester.getTopLeft(find.byType(OrderReceiptSheet)).dy, midway);
    // Done in the short fade: the keypad is already offstage.
    expect(find.text('Open ETH long'), findsNothing);
    await tester.pumpAndSettle();

    final haptics = captureHaptics(tester);
    // Confirm arms after a tap's length, Reduce Motion or not.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(
      tester.getCenter(find.byKey(KeypadOrderTicket.placeKey)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(
      tester
          .widget<OrderReceiptSheet>(find.byType(OrderReceiptSheet))
          .bandColor,
      VistaColors.paper,
    );
    // The hold is time to read, so it stays.
    expect(find.byKey(const ValueKey('Review order')), findsOneWidget);
    expect(haptics, isEmpty);
    await tester.pumpAndSettle();
    expect(find.byType(KeypadOrderTicket), findsNothing);
    expect(haptics, ['HapticFeedbackType.mediumImpact']);
  });

  testWidgets('the ticket says what is at stake in plain words, and the '
      'keypad fits above the button even with the demo pill', (tester) async {
    await _open(tester, pill: true);
    final risk = tester
        .widget<Text>(find.byKey(KeypadOrderTicket.riskKey))
        .data!;
    // The cash in is what liquidation takes, at a price below for a long.
    expect(risk, startsWith(r'You lose $'));
    expect(risk, contains('if ETH falls to about \$'));
    expect(risk, matches(RegExp(r'\(−\d+%\)$')));
    final scroll = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(KeypadOrderTicket),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(scroll.position.maxScrollExtent, 0);
  });

  testWidgets('a short names the price rising', (tester) async {
    await _open(tester, side: TradeSide.short);
    final risk = tester
        .widget<Text>(find.byKey(KeypadOrderTicket.riskKey))
        .data!;
    expect(risk, contains('if ETH rises to about \$'));
    expect(risk, matches(RegExp(r'\(\+\d+%\)$')));
  });
}
