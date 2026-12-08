import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show ValueKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/trade/order_filled_sheet.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/account/account_state.dart';
import 'package:vista_colosseum/features/calls/calls_store.dart';
import 'package:vista_colosseum/features/live/live_feed.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_mock.dart';
import 'package:vista_colosseum/features/settings/settings_state.dart';
import 'package:vista_colosseum/features/trade/caller_play_screen.dart';
import 'package:vista_colosseum/features/trade/order_ticket.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'order_ticket_test.dart'
    show acceptRiskWarning, homeCard, inKeypad, paperFunds;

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

void main() {
  setUpAll(_loadFonts);
  setUp(() {
    Scenario.reset();
    AccountState.listMarket('MAYA');
    SettingsState.reset();
  });

  testWidgets(r'copy review shows the $5.00 copy fee in the total', (
    tester,
  ) async {
    Scenario.switchPersona(); // the copier opens kaito.eth's ETH call
    await homeCard(tester, 'ETH');
    await tester.tap(
      find.widgetWithText(VistaPillButton, 'Long').hitTestable().first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    await acceptRiskWarning(tester);

    const line = r'$5.00 to @kaito.eth';
    expect(
      inKeypad(find.byKey(const ValueKey('Review order'))),
      findsOneWidget,
    );
    expect(inKeypad(find.text(line)), findsOneWidget);
    final reviewed = paperFunds(tester);

    await tester.ensureVisible(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    final receipt = Scenario.receipts.value.single;
    expect(receipt.copyFeeCents, 500);
    expect(receipt.sourceCallId, 'kaito.eth/ETH');
    expect(
      receipt.totalCents,
      receipt.marginCents + receipt.feeCents + receipt.copyFeeCents,
    );
    // Review, receipt and store agree to the cent.
    expect(reviewed, formatCents(receipt.totalCents));
    expect(
      Scenario.cashCents.value,
      PortfolioMock.copierCashCents - receipt.totalCents,
    );
    // The filled popup: what was paid, and the copy card to share.
    expect(
      find.descendant(
        of: find.byType(OrderFilledSheet),
        matching: find.bySemanticsLabel('Order filled'),
      ),
      findsOneWidget,
    );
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
    expect(
      find.descendant(
        of: find.byType(OrderFilledSheet),
        matching: find.text('Share copy card ›'),
      ),
      findsOneWidget,
    );
  });

  testWidgets("a caller's play copies their call with the fee", (tester) async {
    Scenario.switchPersona(); // the copier opens lunaq's ETH call
    final post = CallsStore.callersOn('ETH')
        .singleWhere((p) => p.handle == 'lunaq');
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      VistaApp(home: CallerPlayScreen(idea: callerPlayIdea(post, 'ETH'))),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(VistaPillButton, 'Long').hitTestable().first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    await acceptRiskWarning(tester);

    const line = r'$5.00 to @lunaq';
    expect(
      inKeypad(find.byKey(const ValueKey('Review order'))),
      findsOneWidget,
    );
    expect(inKeypad(find.text(line)), findsOneWidget);
    await tester.ensureVisible(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    final receipt = Scenario.receipts.value.single;
    expect(receipt.sourceCallId, 'lunaq/ETH');
    expect(receipt.copyFeeCents, 500);
    expect(Scenario.copyFees.single.sourceCallId, 'lunaq/ETH');
    expect(
      find.descendant(
        of: find.byType(OrderFilledSheet),
        matching: find.text('Share copy card ›'),
      ),
      findsOneWidget,
    );
  });
}
