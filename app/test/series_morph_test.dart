import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/home/signal_replay_chart.dart';
import 'package:vista_colosseum/features/portfolio/series_chart.dart';

/// Picking a timeframe reshapes the chart's line from the old series into
/// the new one; a live tick on the same timeframe redraws at once.
void main() {
  List<Offset> line(WidgetTester tester) => tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((c) => c.painter)
      .whereType<ReplayLinePainter>()
      .single
      .points;

  Future<void> show(WidgetTester tester, List<double> s, Object key) =>
      tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 360,
              height: 200,
              child: SeriesChart(focus: s, morphKey: key),
            ),
          ),
        ),
      );

  // Rising, then falling: the line's heights flip.
  final up = [for (var i = 0; i < 20; i++) i.toDouble()];
  final down = [for (var i = 0; i < 40; i++) (40 - i).toDouble()];

  testWidgets('a new timeframe morphs from the old line into the new', (
    tester,
  ) async {
    await show(tester, up, '1D');
    final start = line(tester);
    await show(tester, down, '1W');
    await tester.pump(SeriesChart.morph ~/ 3);
    final mid = line(tester);
    await tester.pumpAndSettle();
    final end = line(tester);
    // The new line's shape, at the new length.
    expect(end, hasLength(down.length));
    expect(mid, hasLength(down.length));
    // Midway, between the two: the first point has left the old line's
    // height and not yet reached the new one's.
    expect(mid.first.dy, isNot(closeTo(start.first.dy, 0.5)));
    expect(mid.first.dy, isNot(closeTo(end.first.dy, 0.5)));
    final lo = [start.first.dy, end.first.dy].reduce((a, b) => a < b ? a : b);
    final hi = [start.first.dy, end.first.dy].reduce((a, b) => a > b ? a : b);
    expect(mid.first.dy, inInclusiveRange(lo, hi));
  });

  testWidgets('a live tick on the same timeframe redraws at once', (
    tester,
  ) async {
    await show(tester, up, '1D');
    final ticked = [...up]..[up.length - 1] = 30;
    await show(tester, ticked, '1D');
    final now = line(tester);
    await tester.pumpAndSettle();
    expect(line(tester), now);
  });
}
