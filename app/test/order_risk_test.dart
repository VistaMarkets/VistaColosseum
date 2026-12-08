import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/trade/order_ticket.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'receipts_test.dart' show pumpApp;

/// Issue #44 (Terms §8, §15): every fee before Place, what liquidation
/// costs, a risk line under both tickets, and a first-trade leverage
/// warning that shows once per account and can't be skipped.
/// The app's font, so text measures as on a device.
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
  setUp(Scenario.reset);

  Future<void> open(WidgetTester tester, void Function(BuildContext) show) =>
      pumpApp(
        tester,
        home: Builder(
          builder: (c) => Center(
            child: TextButton(
              onPressed: () => show(c),
              child: const Text('go'),
            ),
          ),
        ),
      ).then((_) async {
        await tester.tap(find.text('go'));
        await tester.pumpAndSettle();
      });

  testWidgets('the creator has traded before: no warning', (tester) async {
    expect(Scenario.needsRiskWarning, isFalse);
    await open(
      tester,
      (c) => showKeypadOrderTicket(c, symbol: 'ETH', side: TradeSide.long),
    );
    expect(find.byType(RiskWarningSheet), findsNothing);
  });
}
