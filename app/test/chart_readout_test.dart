import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/charting/charting.dart';

/// Press and hold a trade page's chart to read a candle.
void main() {
  const period = Duration(minutes: 15);
  // 200 candles from midnight on 5 Dec, 15 minutes apart, each closing one
  // higher than the last; the chart opens on the newest 40, so the first
  // in view is candle 160 (16:00 on 6 Dec, closing at 260).
  final candles = [
    for (var i = 0; i < ChartViewport.history; i++)
      Candle(DateTime(2026, 12, 5).add(period * i), 100, 102, 98, 100.0 + i),
  ];

  Future<void> pumpChart(WidgetTester tester, {bool inspectable = true}) =>
      tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 400,
                height: 300,
                child: ChartViewport(
                  candles: candles,
                  builder: (context, shown, atEnd) => PriceChart(
                    candles: shown,
                    period: period,
                    inspectable: inspectable,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  Finder readout(String text) => find.textContaining(text, findRichText: true);

  testWidgets('holding a candle shows its time and prices', (tester) async {
    await pumpChart(tester);
    expect(find.text('6 Dec 16:00'), findsNothing);

    final hold = await tester.startGesture(const Offset(2, 150));
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));

    expect(find.text('6 Dec 16:00'), findsOneWidget);
    expect(readout('O 100.00'), findsOneWidget);
    expect(readout('H 102.00'), findsOneWidget);
    expect(readout('L 98.00'), findsOneWidget);
    expect(readout('C 260.00'), findsOneWidget);
    expect(find.text('260.00'), findsOneWidget, reason: 'price-axis tag');

    // Sliding moves to the candle under the finger.
    await hold.moveTo(const Offset(2 + 9.0 * 4, 150));
    await tester.pump();
    expect(find.text('6 Dec 16:00'), findsNothing);
    expect(readout('C 26'), findsOneWidget);

    // Lifting puts the chart back.
    await hold.up();
    await tester.pump();
    expect(readout('C 2'), findsNothing);
  });

  testWidgets('a quick drag still pans rather than reading', (tester) async {
    await pumpChart(tester);
    await tester.dragFrom(const Offset(100, 150), const Offset(150, 0));
    await tester.pump();
    expect(readout('C '), findsNothing);
    expect(find.text('Reset'), findsOneWidget);
  });

  testWidgets('a chart left uninspectable ignores the hold', (tester) async {
    await pumpChart(tester, inspectable: false);
    final hold = await tester.startGesture(const Offset(2, 150));
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    expect(find.text('6 Dec 16:00'), findsNothing);
    await hold.up();
  });

  test('readout time is fuller than an axis mark', () {
    final t = DateTime(2026, 12, 6, 14, 5);
    expect(readoutTime(t, period), '6 Dec 14:05');
    expect(readoutTime(t, const Duration(days: 1)), '6 Dec 2026');
  });
}
