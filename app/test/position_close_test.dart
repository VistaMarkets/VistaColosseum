import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/portfolio/position_sheet.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'trader_record_test.dart' show pumpApp;

/// The position sheet's close (Figma done 248:3362, 662:5525): a share,
/// a confirm that says what it realises and returns, then the store.
void main() {
  setUp(Scenario.reset);

  Future<void> open(WidgetTester tester) async {
    final eth = Scenario.positions.value.firstWhere(
      (p) => p.detail.symbol == 'ETH',
    );
    await pumpApp(
      tester,
      home: Builder(
        builder: (c) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showPositionSheet(c, eth),
              child: const Text('go'),
            ),
          ),
        ),
      ),
      size: const Size(402, 1000),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
  }

  testWidgets('25% closes a quarter: the button, the confirm, then the '
      'store keeps three quarters', (tester) async {
    await open(tester);
    final before = Scenario.positions.value
        .firstWhere((p) => p.detail.symbol == 'ETH')
        .notionalCents;
    // All to start.
    expect(find.text(r'Close all / +$90.00'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Close 25%'));
    await tester.pumpAndSettle();
    expect(find.text(r'Close 25% / +$22.50'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Close position'));
    await tester.pumpAndSettle();
    expect(find.text('Close position?'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^25% / \$1,000 / ')), findsOneWidget);
    // The expected P/L leads, large, rather than sitting in a row.
    expect(find.bySemanticsLabel(r'Expected P/L +$22.50'), findsOneWidget);
    expect(find.text('P/L'), findsNothing);
    expect(
      find.text(
        'Market order. The final price can differ a little from this '
        'estimate.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.bySemanticsLabel('Close position').last);
    await tester.pumpAndSettle();
    final after = Scenario.positions.value
        .firstWhere((p) => p.detail.symbol == 'ETH')
        .notionalCents;
    expect(after, (before * 0.75).round());
    // Then its receipt, in the submitted receipt's frame: CLOSED in the
    // band, what closed and what it realised on the leaders. No undo: a
    // trade can't be taken back.
    expect(find.bySemanticsLabel('Position closed'), findsOneWidget);
    expect(find.text('market close / 25%'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Realised [+−]\$')), findsOneWidget);
    expect(find.text(r'+$22.50'), findsOneWidget);
    expect(find.text('YOU GOT BACK'), findsOneWidget);
    expect(find.bySemanticsLabel('Undo'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Done'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Position closed'), findsNothing);
  });

  testWidgets(
    'closing all prints its receipt, Done only, and it stays closed',
    (tester) async {
      await open(tester);
      final count = Scenario.positions.value.length;
      await tester.tap(find.bySemanticsLabel('Close position'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Close position').last);
      await tester.pumpAndSettle();
      expect(Scenario.positions.value, hasLength(count - 1));
      expect(find.byType(PositionSheet), findsNothing);
      expect(find.bySemanticsLabel('Position closed'), findsOneWidget);
      expect(find.text('market close'), findsOneWidget);
      expect(find.text(r'+$90.00'), findsOneWidget);
      expect(find.bySemanticsLabel('Undo'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Done'));
      await tester.pumpAndSettle();
      expect(Scenario.positions.value, hasLength(count - 1));
      expect(find.bySemanticsLabel('Position closed'), findsNothing);
    },
  );

  testWidgets(
    'Cancel on the confirm closes nothing, and puts the sheet away too',
    (tester) async {
      await open(tester);
      final count = Scenario.positions.value.length;
      await tester.tap(find.bySemanticsLabel('Close position'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Cancel'));
      await tester.pumpAndSettle();
      expect(Scenario.positions.value, hasLength(count));
      expect(find.text('Close position?'), findsNothing);
      expect(find.byType(PositionSheet), findsNothing);
    },
  );
}
