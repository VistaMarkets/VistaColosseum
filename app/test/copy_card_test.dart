import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/trade/order_filled_sheet.dart';
import 'package:vista_colosseum/app_shell.dart';
import 'package:vista_colosseum/core/numeric/decimal_ops.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/account/account_state.dart';
import 'package:vista_colosseum/features/market/receipt_screens.dart';
import 'package:vista_colosseum/features/settings/settings_state.dart';
import 'package:vista_colosseum/features/share/copy_card.dart';
import 'package:vista_colosseum/features/share/system_share.dart';
import 'package:vista_colosseum/features/trade/order_ticket.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'order_ticket_test.dart'
    show acceptRiskWarning, homeCard, openTicket, review;
import 'receipts_test.dart' show pumpApp;
import 'share_capture.dart';
import 'scenario_test.dart' show state;

/// A copier's fill of kilo.sol's SOL call, through the store.
void copySol() {
  Scenario.switchPersona();
  final result = Scenario.placeOrder(
    OrderIntent(
      actionId: 'card-1',
      symbol: 'SOL',
      name: 'Solana',
      side: TradeSide.long,
      units: divide(d('100'), d('214.90'), scale: 12)!,
      price: d('214.90'),
      leverage: 5,
      sourceCallId: 'kilo.sol/SOL',
      sourceAuthorHandle: 'kilo.sol',
    ),
  );
  expect(result, isA<OrderFilled>());
}

const row = 'Share copy card · @sam.sol · SOL';
const cardLines = [
  'Copied @kilo.sol · SOL',
  r'$5.00 copy fee → @maya.eth',
  'by @sam.sol · Simulated',
];

/// One share went to the phone: the copy card, and its lines as text.
void expectShared(List<SharePayload> shared) {
  final p = shared.single;
  final card = p.card! as CopyCard;
  expect(
    (card.copier, card.author, card.symbol, card.feeCents),
    ('sam.sol', 'kilo.sol', 'SOL', 500),
  );
  expect(
    p.text,
    'Copied @kilo.sol · SOL\n\$5.00 copy fee → @maya.eth\nby @sam.sol',
  );
}

List<String> mockClipboard(WidgetTester tester) {
  final copied = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return copied;
}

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
    AppShell.tab.value = 0;
  });

  testWidgets('the ledger row shares the copy card', (tester) async {
    copySol();
    final shared = captureShares();
    await pumpApp(tester, home: const LedgerScreen());
    expect(find.text('Copy fee · @sam.sol · SOL'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(row));
    await tester.pumpAndSettle();
    expectShared(shared);
    expect(tester.takeException(), isNull);
  });

  testWidgets('order filled offers the copy card for a copy', (tester) async {
    Scenario.switchPersona();
    await homeCard(tester, 'SOL');
    await tester.tap(
      find.widgetWithText(VistaPillButton, 'Long').hitTestable().first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    // The copier's first order: the leverage warning first.

    await acceptRiskWarning(tester);
    await tester.ensureVisible(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(RegExp(r'^Confirm (long|short)$')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(OrderFilledSheet),
        matching: find.bySemanticsLabel('Order filled'),
      ),
      findsOneWidget,
    );
    expect(Scenario.receipts.value.single.copyFeeCents, 500);

    final shared = captureShares();
    await tester.tap(find.text('Share copy card ›'));
    await tester.pumpAndSettle();
    expectShared(shared);
    // The popup's Done closes it; the ticket is already gone.
    await tester.tap(
      find.descendant(
        of: find.byType(OrderFilledSheet),
        matching: find.text('Done'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(OrderFilledSheet), findsNothing);
    expect(find.byType(KeypadOrderTicket), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an ordinary fill offers no card', (tester) async {
    await openTicket(tester, 'BTC');
    await review(tester);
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
    expect(Scenario.receipts.value.single.copyFeeCents, 0);
    expect(find.text('Share copy card ›'), findsNothing);
  });

  testWidgets('sharing the card never writes', (tester) async {
    copySol();
    final shared = captureShares();
    final before = state();
    await pumpApp(tester, home: const LedgerScreen());
    await tester.tap(find.bySemanticsLabel(row));
    await tester.pumpAndSettle();
    expect(shared, hasLength(1));
    expect(state(), equals(before));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the card draws its lines', (tester) async {
    await pumpApp(
      tester,
      home: const Center(
        child: CopyCard(
          copier: 'sam.sol',
          author: 'kilo.sol',
          symbol: 'SOL',
          feeCents: 500,
        ),
      ),
    );
    for (final line in cardLines) {
      expect(find.text(line), findsOneWidget, reason: line);
    }
  });
}
