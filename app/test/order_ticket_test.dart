import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/trade/order_filled_sheet.dart';
import 'package:vista_colosseum/core/numeric/decimal_ops.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/account/account_state.dart';
import 'package:vista_colosseum/features/home/home_feed.dart';
import 'package:vista_colosseum/features/home/home_screen.dart';
import 'package:vista_colosseum/features/live/live_feed.dart';
import 'package:vista_colosseum/features/live/market_prices.dart';
import 'package:vista_colosseum/features/market/market_mock.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_mock.dart';
import 'package:vista_colosseum/features/settings/settings_state.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/features/trade/order_ticket.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'home_screen_test.dart' show phones;
import 'scenario_test.dart' show state;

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

void _phone(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(402, 874) * 3
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// [ticker]'s trade page with its order ticket (the keypad) open on Long.
Future<void> openTicket(WidgetTester tester, String ticker) async {
  _phone(tester);
  await tester.pumpWidget(VistaApp(home: AssetTradeScreen(ticker: ticker)));
  await tester.pumpAndSettle();
  showKeypadOrderTicket(
    tester.element(find.byType(AssetTradeScreen)),
    symbol: ticker,
    side: TradeSide.long,
  );
  await tester.pumpAndSettle();
}

/// From the open ticket to its review: the keypad's place button, and an
/// account's first-order warning when it asks.
Future<void> review(WidgetTester tester) async {
  await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
  await tester.pumpAndSettle();
  if (find.byType(RiskWarningSheet).evaluate().isNotEmpty) {
    await acceptRiskWarning(tester);
  }
}

/// Home's feed, turned to [ticker]'s card.
Future<void> homeCard(WidgetTester tester, String ticker) async {
  _phone(tester);
  await tester.pumpWidget(const VistaApp());
  await tester.pumpAndSettle();
  final feed = tester.widget<PageView>(find.byType(PageView).first);
  feed.controller!.jumpToPage(
    homeFeed.indexWhere((i) => HomeFeed.ideaOf(i).ticker == ticker),
  );
  await tester.pumpAndSettle();
}

/// An account's first order: the leverage warning must be ticked before
/// Continue goes through.
Future<void> acceptRiskWarning(WidgetTester tester) async {
  expect(find.byType(RiskWarningSheet), findsOneWidget);
  await tester.tap(find.text('Continue'));
  await tester.pumpAndSettle();
  // Continue stays off until the box is ticked.
  expect(find.byType(RiskWarningSheet), findsOneWidget);
  await tester.tap(find.text(RiskWarningSheet.understand));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Continue'));
  await tester.pumpAndSettle();
  expect(find.byType(RiskWarningSheet), findsNothing);
}

/// Inside the ticket (the keypad page, where the review rises).
Finder inSheet(Finder f) =>
    find.descendant(of: find.byType(KeypadOrderTicket), matching: f);

Finder inKeypad(Finder f) =>
    find.descendant(of: find.byType(KeypadOrderTicket), matching: f);

/// What the review's "You pay" figure shows: margin, fees and copy fee.
String paperFunds(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('You pay'))).data!;

/// Records every haptic the app asks for from here on.
List<String> captureHaptics(WidgetTester tester) {
  final haptics = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'HapticFeedback.vibrate') {
      haptics.add(call.arguments as String);
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return haptics;
}

void main() {
  setUpAll(_loadFonts);
  setUp(() {
    Scenario.reset();
    AccountState.listMarket('MAYA');
    SettingsState.reset();
  });

  final seedPositions = PortfolioMock.positions.length;

  testWidgets('double tap confirm places one position', (tester) async {
    await openTicket(tester, 'BTC');
    await review(tester);
    // The review shows what the store will take, before it takes it.
    expect(inSheet(find.byKey(const ValueKey('Review order'))), findsOneWidget);
    // No demo footnote on the review.
    expect(inSheet(find.text('Simulated — no real order')), findsNothing);
    final required = tester
        .widget<Text>(find.byKey(const ValueKey('You pay')))
        .data!;
    expect(Scenario.positions.value, hasLength(seedPositions));
    final haptics = captureHaptics(tester);

    // Two quick taps on the same spot.
    final confirm = tester.getCenter(
      find.textContaining(RegExp(r'^Confirm (long|short)$')),
    );
    // The review's Confirm arms after a tap's length.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(confirm);
    await tester.tapAt(confirm);
    // The receipt prints, then the fill's haptic arrives with its popup.
    await tester.pumpAndSettle();
    // The second tap found Confirm shut: one submission, one haptic.
    expect(haptics, ['HapticFeedbackType.mediumImpact']);

    expect(Scenario.positions.value, hasLength(seedPositions + 1));
    expect(Scenario.receipts.value, hasLength(1));
    final receipt = Scenario.receipts.value.single;
    expect(
      Scenario.cashCents.value,
      PortfolioMock.cashCents - receipt.totalCents,
    );
    // Review, receipt and the filled popup agree to the cent.
    expect(required, formatCents(receipt.totalCents));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('Review order')), findsNothing);
    expect(
      find.descendant(
        of: find.byType(OrderFilledSheet),
        matching: find.bySemanticsLabel('Order filled'),
      ),
      findsOneWidget,
    );
    // Figma's receipt prints the margin and the fee that make it up.
    expect(
      find.descendant(
        of: find.byType(OrderFilledSheet),
        matching: find.text(
          '${formatCents(receipt.marginCents)} + '
          '${formatCents(receipt.feeCents + receipt.copyFeeCents)} fee',
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('cancel from review leaves the store unchanged', (tester) async {
    final before = state();
    await openTicket(tester, 'BTC');
    expect(state(), equals(before)); // opening changes nothing
    await review(tester);
    await tester.tap(inSheet(find.text('Cancel')));
    await tester.pumpAndSettle();
    // Cancel goes back to the keypad, and nothing was placed.
    expect(find.byKey(const ValueKey('Review order')), findsNothing);
    expect(state(), equals(before));
  });

  testWidgets('a stale price fails with no position; Retry fills once', (
    tester,
  ) async {
    await openTicket(tester, 'AVAX');
    await review(tester);
    final haptics = captureHaptics(tester);
    // The review's Confirm arms after a tap's length.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.textContaining(RegExp(r'^Confirm (long|short)$')));
    await tester.pumpAndSettle();
    expect(inSheet(find.textContaining('PRICE EXPIRED')), findsOneWidget);
    // The failure arrives with a heavy haptic, as the review eases out.
    expect(haptics, ['HapticFeedbackType.heavyImpact']);
    expect(find.byKey(const ValueKey('Review order')), findsNothing);
    expect(Scenario.positions.value, hasLength(seedPositions));
    expect(Scenario.cashCents.value, PortfolioMock.cashCents);
    expect(Scenario.receipts.value, isEmpty);

    await tester.tap(find.text('Try again'));
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(OrderFilledSheet),
        matching: find.bySemanticsLabel('Order filled'),
      ),
      findsOneWidget,
    );
    expect(Scenario.positions.value, hasLength(seedPositions + 1));
    expect(Scenario.receipts.value, hasLength(1));
    expect(Scenario.positions.value.first.title, 'Avalanche');
  });

  testWidgets('feed ticket confirm adds a position and View in Portfolio shows '
      'it', (tester) async {
    _phone(tester);
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(VistaPillButton, 'Long').first);
    await tester.pumpAndSettle();
    final before = state();
    // The review's Confirm arms after a tap's length.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    expect(
      inKeypad(find.byKey(const ValueKey('Review order'))),
      findsOneWidget,
    );
    expect(state(), equals(before)); // review changes nothing
    // $200 margin at 2x: $400 of ETH, a 5 bps fee of $0.20, and the
    // $5.00 copy fee: kaito.eth's call is not the creator's own.
    expect(inKeypad(find.text(r'$205.20')), findsOneWidget);
    await tester.ensureVisible(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    // The review's Confirm arms after a tap's length.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.textContaining(RegExp(r'^Confirm (long|short)$')));
    await tester.pumpAndSettle();
    expect(Scenario.positions.value, hasLength(seedPositions + 1));
    expect(Scenario.cashCents.value, PortfolioMock.cashCents - 20520);
    expect(Scenario.positions.value.first.marginCents, 20000);
    // The creator copied kaito.eth: she pays the $5.00, and the ledger is
    // hers, so it gains no row (she would credit herself).
    expect(Scenario.feeEntries.value, same(YourMarketMock.fees));

    // The ticket closes; the filled popup says so.
    expect(
      find.descendant(
        of: find.byType(OrderFilledSheet),
        matching: find.bySemanticsLabel('Order filled'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('Review order')), findsNothing);
  });

  for (final MapEntry(key: name, value: (size, padding)) in phones.entries) {
    testWidgets('review and receipt render without overflow on $name', (
      tester,
    ) async {
      tester.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3
        ..padding = FakeViewPadding(
          top: padding.top * 3,
          bottom: padding.bottom * 3,
        );
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const VistaApp(home: AssetTradeScreen(ticker: 'BTC')),
      );
      await tester.pumpAndSettle();
      showKeypadOrderTicket(
        tester.element(find.byType(AssetTradeScreen)),
        symbol: 'BTC',
        side: TradeSide.long,
      );
      await tester.pumpAndSettle();
      await review(tester);
      expect(tester.takeException(), isNull);
      // The review's Confirm arms after a tap's length.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.textContaining(RegExp(r'^Confirm (long|short)$')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(OrderFilledSheet),
          matching: find.bySemanticsLabel('Order filled'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets("a Home trader-market card's ticket fills through the review "
      'and the filled popup', (tester) async {
    await homeCard(tester, 'lunaq');
    await tester.tap(
      find.widgetWithText(VistaPillButton, 'Long').hitTestable().first,
    );
    await tester.pumpAndSettle();
    // Figma's keypad ticket, as for an asset's call. A trader market trades
    // at 1x: no leverage to choose.
    expect(find.byType(KeypadOrderTicket), findsOneWidget);
    expect(find.text('Leverage'), findsNothing);
    expect(find.text('Custom'), findsNothing);
    await tester.tap(find.text('Open lunaq long').hitTestable());
    await tester.pumpAndSettle();
    // The review's Confirm arms after a tap's length.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.bySemanticsLabel('Confirm long'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(OrderFilledSheet),
        matching: find.bySemanticsLabel('Order filled'),
      ),
      findsOneWidget,
    );
    expect(Scenario.positions.value.first.detail.symbol, 'lunaq');
  });

  testWidgets('Retry at a moved price goes back to review; Confirm fills '
      'what was reviewed', (tester) async {
    final avax = MarketPrices.of('AVAX') as ValueNotifier<Decimal>;
    addTearDown(() => avax.value = MarketPrices.base('AVAX'));
    await openTicket(tester, 'AVAX');
    await review(tester);
    final reviewed = paperFunds(tester);
    // The review's Confirm arms after a tap's length.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.textContaining(RegExp(r'^Confirm (long|short)$')));
    await tester.pumpAndSettle();
    expect(inSheet(find.textContaining('PRICE EXPIRED')), findsOneWidget);
    avax.value = d('40'); // the price moved while its context was stale
    final haptics = captureHaptics(tester);
    await tester.tap(find.text('Try again'));
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    // Nothing fills at a total no one reviewed: the new figures come first.
    expect(Scenario.receipts.value, isEmpty);
    expect(haptics, isEmpty);
    expect(inSheet(find.byKey(const ValueKey('Review order'))), findsOneWidget);
    expect(inSheet(find.text(r'$40.00')), findsOneWidget);
    // The keypad keeps the dollars: the same total, more or fewer units.
    final requoted = paperFunds(tester);
    expect(requoted, reviewed);
    // The review's Confirm arms after a tap's length.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.textContaining(RegExp(r'^Confirm (long|short)$')));
    await tester.pumpAndSettle();
    final receipt = Scenario.receipts.value.single;
    expect(receipt.price, Decimal.parse('40'));
    expect(formatCents(receipt.totalCents), requoted);
    expect(
      Scenario.cashCents.value,
      PortfolioMock.cashCents - receipt.totalCents,
    );
  });

  testWidgets('feed ticket Retry re-quotes the same dollars at the new '
      'price, for review', (tester) async {
    final eth = MarketPrices.of('ETH') as ValueNotifier<Decimal>;
    addTearDown(() => eth.value = MarketPrices.base('ETH'));
    Scenario.stalePrices.value = const {'ETH'};
    _phone(tester);
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(VistaPillButton, 'Long').first);
    await tester.pumpAndSettle();
    // The review's Confirm arms after a tap's length.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    // The review's Confirm arms after a tap's length.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.textContaining(RegExp(r'^Confirm (long|short)$')));
    await tester.pumpAndSettle();
    expect(inKeypad(find.textContaining('PRICE EXPIRED')), findsOneWidget);
    eth.value = d('3000');
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(Scenario.receipts.value, isEmpty);
    expect(
      inKeypad(find.byKey(const ValueKey('Review order'))),
      findsOneWidget,
    );
    expect(inKeypad(find.text(MarketPrices.format(3000))), findsOneWidget);
    // The same $200 at 2x, plus the copy fee of kaito.eth's call.
    expect(paperFunds(tester), r'$205.20');
    await tester.ensureVisible(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    // The review's Confirm arms after a tap's length.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    final r = Scenario.receipts.value.single;
    expect(
      [r.price, r.marginCents, r.totalCents],
      [Decimal.parse('3000'), 20000, 20520],
    );
  });

  for (final MapEntry(key: name, value: (size, padding)) in phones.entries) {
    testWidgets('feed review and receipt render without overflow on $name', (
      tester,
    ) async {
      tester.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3
        ..padding = FakeViewPadding(
          top: padding.top * 3,
          bottom: padding.bottom * 3,
        );
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(VistaPillButton, 'Long').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(KeypadOrderTicket.placeKey));
      await tester.pumpAndSettle();
      // The review's Confirm arms after a tap's length.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
      await tester.pumpAndSettle();
      expect(
        inKeypad(find.byKey(const ValueKey('Review order'))),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(
        find.textContaining(RegExp(r'^Confirm (long|short)$')),
      );
      await tester.pumpAndSettle();
      // The review's Confirm arms after a tap's length.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.textContaining(RegExp(r'^Confirm (long|short)$')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(OrderFilledSheet),
          matching: find.bySemanticsLabel('Order filled'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('feed ticket cancel from review leaves the store unchanged', (
    tester,
  ) async {
    _phone(tester);
    final before = state();
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(VistaPillButton, 'Long').first);
    await tester.pumpAndSettle();
    // The review's Confirm arms after a tap's length.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    await tester.ensureVisible(inKeypad(find.text('Cancel')));
    await tester.pumpAndSettle();
    await tester.tap(inKeypad(find.text('Cancel')));
    await tester.pumpAndSettle();
    // Cancel goes back to the keypad (the review has no title bar).
    expect(find.byKey(const ValueKey('Review order')), findsNothing);
    expect(state(), equals(before));
  });

  testWidgets('Reduce Motion: a failure swaps in within the short fade', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await openTicket(tester, 'AVAX');
    await review(tester);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.textContaining(RegExp(r'^Confirm (long|short)$')));
    await tester.pump();
    await tester.pump(VistaMotion.reduced);
    await tester.pump();
    expect(inSheet(find.textContaining('PRICE EXPIRED')), findsOneWidget);
    expect(find.byKey(const ValueKey('Review order')), findsNothing);
  });
}
