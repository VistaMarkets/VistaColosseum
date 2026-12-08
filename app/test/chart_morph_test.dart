import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/charting/charting.dart';
import 'package:vista_colosseum/design_system/design_system.dart';

/// A new timeframe reshapes Portfolio's dot-matrix chart and the trade
/// page's candles from what is on screen into the new series, as the line
/// charts already did; a live tick redraws at once, and Reduce Motion skips
/// the morph.
void main() {
  test('blendLine: the old height at each new x, part of the way', () {
    final from = [const Offset(0, 0), const Offset(10, 10)];
    final to = [const Offset(0, 10), const Offset(5, 10), const Offset(10, 0)];
    expect(blendLine(from, to, 0), [
      const Offset(0, 0),
      const Offset(5, 5),
      const Offset(10, 10),
    ]);
    expect(blendLine(from, to, 1), to);
    expect(blendLine(from, to, .5)[1], const Offset(5, 7.5));
  });

  test('blendBars: each new candle grows out of the nearest old one', () {
    const a = (x: 0.0, open: 0.0, high: 0.0, low: 0.0, close: 0.0);
    const b = (x: 10.0, open: 10.0, high: 10.0, low: 10.0, close: 10.0);
    const to = [
      (x: 1.0, open: 4.0, high: 2.0, low: 6.0, close: 4.0),
      (x: 9.0, open: 4.0, high: 2.0, low: 6.0, close: 4.0),
    ];
    final start = blendBars([a, b], to, 0);
    expect(start[0].open, 0); // from a, nearest x 1
    expect(start[1].open, 10); // from b, nearest x 9
    expect(start[0].x, 1); // the new candle's own place
    final half = blendBars([a, b], to, .5);
    expect(half[0].high, 1);
    expect(half[1].low, 8);
    expect(blendBars([a, b], to, 1), to);
  });

  group('a timeframe change is a zoom (owner, 2026-12-03)', () {
    // A day into a week: the old window is a seventh of the new one.
    final zoom = ChartZoom(const Duration(days: 1), const Duration(days: 7));

    test('pulls back from the old window to the new one', () {
      expect(zoom.zooms, isTrue);
      expect(zoom.widthAt(0), closeTo(1 / 7, 1e-9));
      expect(zoom.widthAt(1), 1);
      // Geometric: halfway it shows the old window's square root.
      expect(zoom.widthAt(0.5), closeTo(1 / 2.6458, 1e-3));
    });

    test('the old chart shrinks into its stretch at the right edge', () {
      const old = [Offset(0, 0.5), Offset(1, 0.2)];
      // At the start it fills the plot; at the end it is the last seventh.
      expect(zoom.leaving(old, 0).first.dx, closeTo(0, 1e-9));
      expect(zoom.leaving(old, 1).first.dx, closeTo(6 / 7, 1e-9));
      // Now stays at the right edge throughout.
      expect(zoom.leaving(old, 0.4).last.dx, closeTo(1, 1e-9));
    });

    test('the new chart arrives from outside the plot', () {
      const arriving = [Offset(0, 0.5), Offset(6 / 7, 0.4), Offset(1, 0.2)];
      final start = zoom.arriving(arriving, 0);
      // Its last seventh fills the plot; the rest is off the left edge.
      expect(start[1].dx, closeTo(0, 1e-9));
      expect(start.first.dx, lessThan(-5));
      expect(zoom.arriving(arriving, 1).first.dx, 0);
    });

    test('the other way pushes in, and an unknown window reshapes', () {
      final pushIn = ChartZoom(
        const Duration(days: 7),
        const Duration(days: 1),
      );
      expect(pushIn.widthAt(0), closeTo(7, 1e-9));
      expect(ChartZoom(null, const Duration(days: 1)).zooms, isFalse);
    });

    test('a thousandfold zoom is capped, and the magnified set fades', () {
      // Eight hours to a year.
      final far = ChartZoom(
        const Duration(hours: 8),
        const Duration(days: 365),
      );
      expect(far.ratio, 1 / 16);
      // Pulling back, the new candles wait until the camera is moving.
      expect(far.fadeAt(0.2), 0);
      expect(far.fadeAt(1), 1);
      // Pushing in, the old ones give way early.
      final back = ChartZoom(
        const Duration(days: 365),
        const Duration(hours: 8),
      );
      expect(back.ratio, 16);
      expect(back.fadeAt(0.5), 1);
      // The old chart fills the plot as the zoom starts, either way.
      const old = [Offset(0, 0.5), Offset(1, 0.2)];
      expect(far.leaving(old, 0).first.dx, closeTo(0, 1e-9));
      expect(back.leaving(old, 0).first.dx, closeTo(0, 1e-9));
    });
  });

  group('Portfolio\'s dot-matrix chart', () {
    DotMatrixChartPainter painter(WidgetTester t) => t
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((c) => c.painter)
        .whereType<DotMatrixChartPainter>()
        .single;

    Future<void> show(
      WidgetTester t,
      List<double> v,
      Object key, {
      bool reduce = false,
    }) => t.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: Center(
          child: SizedBox(
            width: 360,
            child: VistaDotMatrixChart(
              values: v,
              open: v.first,
              height: 170,
              style: DotMatrixStyle.portfolio,
              morphKey: key,
            ),
          ),
        ),
      ),
    );

    final up = [for (var i = 0; i < 20; i++) i.toDouble()];
    final down = [for (var i = 0; i < 40; i++) (40 - i).toDouble()];

    testWidgets('a new span morphs from the old line into the new', (t) async {
      await show(t, up, 1);
      expect(painter(t).from, isNull);
      await show(t, down, 2);
      await t.pump(VistaMotion.morph ~/ 3);
      final mid = painter(t);
      expect(mid.from, isNotNull);
      expect(mid.t, inExclusiveRange(0, 1));
      await t.pumpAndSettle();
      expect(painter(t).from, isNull);
    });

    testWidgets('a live tick on the same span redraws at once', (t) async {
      await show(t, up, 1);
      await show(t, [...up]..[up.length - 1] = 30, 1);
      expect(painter(t).from, isNull);
    });

    testWidgets('Reduce Motion: the new span at once', (t) async {
      await show(t, up, 1, reduce: true);
      await show(t, down, 2, reduce: true);
      await t.pump(VistaMotion.morph ~/ 3);
      expect(painter(t).from, isNull);
    });
  });

  group('the trade page\'s candles', () {
    List<Candle> series(int n, {required bool rising}) => [
      for (var i = 0; i < n; i++)
        () {
          final o = rising ? 100.0 + i : 200.0 - i;
          return Candle(
            DateTime(2026, 12, 1).add(Duration(hours: i)),
            o,
            o + 2,
            o - 2,
            rising ? o + 1 : o - 1,
          );
        }(),
    ];

    Future<void> show(
      WidgetTester t,
      List<Candle> k,
      Object key, {
      PlotMode mode = PlotMode.candles,
    }) => t.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 380,
            height: 300,
            child: PriceChart(
              candles: k,
              period: const Duration(hours: 1),
              mode: mode,
              morphKey: key,
            ),
          ),
        ),
      ),
    );

    // The plot painter is private to the chart; its blended candles are
    // read by name.
    List<dynamic>? bars(WidgetTester t) {
      for (final c in t.widgetList<CustomPaint>(find.byType(CustomPaint))) {
        final p = c.painter;
        if (p != null && p.runtimeType.toString() == '_PlotPainter') {
          return (p as dynamic).bars as List<dynamic>?;
        }
      }
      throw StateError('no plot');
    }

    testWidgets('a new timeframe stretches the candles into the new ones', (
      t,
    ) async {
      await show(t, series(24, rising: true), '1h');
      expect(bars(t), isNull);
      await show(t, series(48, rising: false), '15m');
      await t.pump(VistaMotion.morph ~/ 3);
      // Mid-morph, a day out to two: one candle for each new one, the
      // camera pulling back, so the oldest are still off the left edge and
      // now stays at the right.
      final mid = bars(t)!;
      expect(mid, hasLength(48));
      expect((mid.first.x as double), lessThan(0));
      expect((mid.last.x as double), greaterThan(280));
      await t.pumpAndSettle();
      expect(bars(t), isNull);
    });

    testWidgets('a switch to the line is not a reshape', (t) async {
      await show(t, series(24, rising: true), '1h');
      await show(t, series(24, rising: true), '1h', mode: PlotMode.line);
      await t.pump(VistaMotion.morph ~/ 3);
      expect(bars(t), isNull);
    });
  });

  group('a profile\'s market chart (the brand line)', () {
    List<Offset> line(WidgetTester t) => t
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((c) => c.painter)
        .whereType<BrandChartPainter>()
        .single
        .points;

    Future<void> show(
      WidgetTester t,
      List<double> v,
      Object key, {
      bool reduce = false,
    }) => t.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 360,
              child: VistaBrandChart(
                values: v,
                entry: v.first,
                height: 120,
                morphKey: key,
              ),
            ),
          ),
        ),
      ),
    );

    final up = [for (var i = 0; i < 20; i++) i.toDouble()];
    final down = [for (var i = 0; i < 48; i++) (48 - i).toDouble()];

    testWidgets('a new span reshapes the line', (t) async {
      await show(t, up, 2);
      final start = line(t);
      await show(t, down, 3);
      await t.pump(VistaMotion.morph ~/ 3);
      final mid = line(t);
      await t.pumpAndSettle();
      final end = line(t);
      expect(mid, hasLength(down.length));
      // Midway, the last point is between where it was and where it goes.
      final lo = start.last.dy < end.last.dy ? start.last.dy : end.last.dy;
      final hi = start.last.dy < end.last.dy ? end.last.dy : start.last.dy;
      expect(mid.last.dy, inExclusiveRange(lo, hi));
    });

    testWidgets('Reduce Motion: the new span at once', (t) async {
      await show(t, up, 2, reduce: true);
      await show(t, down, 3, reduce: true);
      final now = line(t);
      await t.pumpAndSettle();
      expect(line(t), now);
    });
  });
}
