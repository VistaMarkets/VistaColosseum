import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/charting/charting.dart';

/// The trade pages' line chart reshapes from the old timeframe's line into
/// the new one's, as Portfolio's does; a live tick redraws at once.
void main() {
  List<Offset> line(WidgetTester tester) => tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((c) => c.painter)
      .where((p) => p.runtimeType.toString() == '_PlotPainter')
      .map((p) => (p as dynamic).linePoints as List<Offset>?)
      .whereType<List<Offset>>()
      .single;

  List<Candle> candles(List<double> closes) => [
    for (var i = 0; i < closes.length; i++)
      Candle(
        DateTime.utc(2026, 11, 5).add(Duration(minutes: 15 * i)),
        i == 0 ? closes[0] : closes[i - 1],
        closes[i] + 1,
        closes[i] - 1,
        closes[i],
      ),
  ];

  Future<void> show(
    WidgetTester tester,
    List<double> closes,
    Object key, {
    PlotMode mode = PlotMode.line,
  }) => tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 360,
            height: 260,
            child: PriceChart(
              candles: candles(closes),
              period: const Duration(minutes: 15),
              mode: mode,
              morphKey: key,
            ),
          ),
        ),
      ),
    ),
  );

  // Rising, then falling: the line's heights flip.
  final up = [for (var i = 0; i < 20; i++) 100.0 + i];
  final down = [for (var i = 0; i < 40; i++) 140.0 - i];

  testWidgets('a new timeframe morphs from the old line into the new', (
    tester,
  ) async {
    await show(tester, up, 3);
    final start = line(tester);
    await show(tester, down, 5);
    await tester.pump(const Duration(milliseconds: 140));
    final mid = line(tester);
    await tester.pumpAndSettle();
    final end = line(tester);
    expect(end, hasLength(down.length));
    expect(mid, hasLength(down.length));
    expect(mid.first.dy, isNot(closeTo(start.first.dy, 0.5)));
    expect(mid.first.dy, isNot(closeTo(end.first.dy, 0.5)));
    final lo = [start.first.dy, end.first.dy].reduce((a, b) => a < b ? a : b);
    final hi = [start.first.dy, end.first.dy].reduce((a, b) => a > b ? a : b);
    expect(mid.first.dy, inInclusiveRange(lo, hi));
  });

  testWidgets('a live tick on the same timeframe redraws at once', (
    tester,
  ) async {
    await show(tester, up, 3);
    final ticked = [...up]..[up.length - 1] = 125;
    await show(tester, ticked, 3);
    final now = line(tester);
    await tester.pumpAndSettle();
    expect(line(tester), now);
  });

  testWidgets('candles reshape too, and draw no line', (tester) async {
    // Candles used to jump; they now stretch into the new timeframe's
    // (owner, 2026-12-01; chart_morph_test.dart has the detail).
    await show(tester, up, 3, mode: PlotMode.candles);
    await show(tester, down, 5, mode: PlotMode.candles);
    expect(
      tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((c) => c.painter)
          .where((p) => p.runtimeType.toString() == '_PlotPainter')
          .every((p) => (p as dynamic).linePoints == null),
      isTrue,
    );
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });
}
