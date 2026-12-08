// The redesign's brand line chart (rollout plan S1, DESIGN_LANGUAGE §2b).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/charting/charting.dart';
import 'package:vista_colosseum/design_system/design_system.dart';

void main() {
  group('the fill', () {
    test('nothing in the gap under the line, so the line stays crisp', () {
      for (var seed = 0; seed < 50; seed++) {
        expect(BrandChartPainter.fillAlpha(0, seed), 0);
        expect(BrandChartPainter.fillAlpha(5.9, seed), 0);
      }
    });

    test('three bands that thin with distance, then nothing', () {
      expect(BrandChartPainter.fillAlpha(12), .55);
      expect(BrandChartPainter.fillAlpha(50), .30);
      expect(BrandChartPainter.fillAlpha(100), .14);
      expect(BrandChartPainter.fillAlpha(200), 0);
    });

    test('a band edge wanders a little per dot, never more than 4', () {
      final near = {
        for (var s = 0; s < 200; s++) BrandChartPainter.fillAlpha(28, s),
      };
      expect(near, {.55, .30}, reason: 'the edge is dithered');
      for (var s = 0; s < 200; s++) {
        expect(BrandChartPainter.fillAlpha(23.9, s), .55);
        expect(BrandChartPainter.fillAlpha(32.1, s), .30);
      }
    });

    test('the same dot gets the same band every frame', () {
      expect(
        BrandChartPainter.fillAlpha(28, 1234),
        BrandChartPainter.fillAlpha(28, 1234),
      );
    });
  });

  group('layout', () {
    test('fits the values with headroom, highest at the top', () {
      final pts = VistaBrandChart.layout([1, 3, 2], const Size(200, 100));
      expect(pts.map((p) => p.dx), [0, 100, 200]);
      expect(pts[1].dy, closeTo(12, 1e-9));
      expect(pts[0].dy, closeTo(88, 1e-9));
    });

    test('the entry is kept on the chart', () {
      final pts = VistaBrandChart.layout(
        [10, 11],
        const Size(100, 100),
        entry: 5,
      );
      expect(pts.every((p) => p.dy >= 12 && p.dy <= 88), isTrue);
      expect(pts.first.dy, lessThan(88));
    });

    test('a flat series doesn’t divide by zero', () {
      final pts = VistaBrandChart.layout([4, 4, 4], const Size(100, 100));
      expect(pts.every((p) => p.dy.isFinite), isTrue);
    });

    test('the line between points', () {
      const pts = [Offset(0, 10), Offset(10, 30)];
      expect(BrandChartPainter.yAt(pts, 5), 20);
      expect(BrandChartPainter.yAt(pts, -1), isNull);
    });
  });

  group('colour', () {
    test('by direction: up green, down red', () {
      expect(VistaBrandChart.directionOf([1, 2]), VistaColors.long);
      expect(VistaBrandChart.directionOf([2, 1]), VistaColors.short);
    });

    test('against the entry when there is one', () {
      expect(VistaBrandChart.directionOf([3, 2], entry: 1), VistaColors.long);
      expect(VistaBrandChart.directionOf([1, 2], entry: 3), VistaColors.short);
    });
  });

  testWidgets('draws at the narrowest phone with an entry, pins and a live '
      'end, and holds still', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 288,
            child: VistaBrandChart(
              values: const [100, 98, 104, 103, 110, 108, 115],
              entry: 99,
              verified: true,
              pins: const [
                BrandChartPin(index: 0, child: ColoredBox(color: Colors.red)),
                BrandChartPin(index: 6, child: ColoredBox(color: Colors.red)),
                BrandChartPin(index: 99, child: SizedBox()),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byType(ColoredBox), findsAtLeastNWidgets(2));
  });

  testWidgets('an empty or single-value series draws nothing broken', (
    t,
  ) async {
    for (final values in [
      <double>[],
      [5.0],
    ]) {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: VistaBrandChart(values: values)),
        ),
      );
      expect(t.takeException(), isNull);
    }
  });
}
