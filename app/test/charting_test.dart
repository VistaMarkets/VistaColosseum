import 'package:flutter/material.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/core/numeric/decimal_ops.dart';
import 'package:vista_colosseum/charting/charting.dart';

void main() {
  group('roundTicks', () {
    test('BTC range lands on hundreds', () {
      final (ticks, step) = roundTicks(66946, 67615);
      expect(step, 100);
      expect(ticks, [67000, 67100, 67200, 67300, 67400, 67500, 67600]);
    });

    test('uses 2.5 steps and stays within the limit', () {
      final (ticks, step) = roundTicks(0, 0.001, maxTicks: 5);
      expect(step, closeTo(0.00025, 1e-12));
      expect(ticks.length, 5);
      expect(decimalsFor(step), 5);
      expect(roundTicks(0, 1000, maxTicks: 4).$1.length, lessThanOrEqualTo(4));
    });

    test('empty range gives no ticks', () {
      expect(roundTicks(5, 5).$1, isEmpty);
    });
  });

  test('PriceScale maps both ways and fits with headroom', () {
    final t = DateTime(2026);
    final scale = PriceScale.fit([Candle(t, 100, 110, 90, 105)]);
    expect(scale.max, greaterThan(110));
    expect(scale.min, lessThan(90));
    const plot = Rect.fromLTWH(0, 20, 100, 200);
    expect(scale.priceAt(scale.yFor(97, plot), plot), closeTo(97, 1e-9));
    expect(scale.yFor(scale.min, plot), plot.bottom);
  });

  test('groupDigits', () {
    expect(groupDigits(67412, 0), '67,412');
    expect(groupDigits(1234567.891, 2), '1,234,567.89');
    expect(groupDigits(214.9, 2), '214.90');
  });

  test('timeMarks picks clock boundaries far enough apart', () {
    final start = DateTime(2026, 9, 26, 5);
    final times = [
      for (var i = 0; i < 40; i++) start.add(Duration(minutes: 15 * i)),
    ];
    // 8.45pt candles: 1h would be 34pt apart, so labels go every 2h.
    final marks = timeMarks(times, 8.45);
    expect(
      [for (final i in marks) timeLabel(times[i], const Duration(minutes: 15))],
      ['06:00', '08:00', '10:00', '12:00', '14:00'],
    );
  });

  test('sampleCandles is repeatable, ends on the price and is well formed', () {
    List<Candle> make() => sampleCandles(
      key: 'SOL/1h',
      last: 214.9,
      period: const Duration(hours: 1),
      end: DateTime(2026, 9, 26, 14),
    );
    final a = make();
    expect(a.length, 40);
    expect(a.last.close, closeTo(214.9, 1e-9));
    expect(a.last.time, DateTime(2026, 9, 26, 14));
    expect([for (final c in a) c.close], [for (final c in make()) c.close]);
    for (final c in a) {
      expect(c.high, greaterThanOrEqualTo(c.open > c.close ? c.open : c.close));
      expect(c.low, lessThanOrEqualTo(c.open < c.close ? c.open : c.close));
    }
  });

  group('small prices', () {
    test('a sub-dollar price keeps four significant figures', () {
      expect(exactSubDollarPlaces(d('0.5')), 4);
      expect(exactSubDollarPlaces(d('0.1234')), 4);
      expect(exactSubDollarPlaces(d('0.01234')), 5);
      expect(exactSubDollarPlaces(d('0.00001234')), 8);
      expect(exactSubDollarPlaces(d('-0.00001234')), 8);
      expect(exactSubDollarPlaces(Decimal.zero), 4);
    });

    test('a tiny step keeps its places instead of rounding to none', () {
      expect(decimalsFor(0.0000001), 7);
      expect(decimalsFor(0.00000025), 8);
      expect(decimalsFor(0.25), 2);
      expect(decimalsFor(5), 0);
    });

    test('a flat series at a tiny price gets a range its own size', () {
      final scale = PriceScale.fit([
        Candle(DateTime.utc(2026), 0.00002, 0.00002, 0.00002, 0.00002),
      ]);
      expect(scale.max - scale.min, lessThan(0.000001));
      expect(scale.max, greaterThan(0.00002));
      expect(scale.min, lessThan(0.00002));
    });

    test('a flat series at zero still has a range', () {
      final scale = PriceScale.fit([Candle(DateTime.utc(2026), 0, 0, 0, 0)]);
      expect(scale.max, greaterThan(scale.min));
    });

    test('an exact price is grouped and rounded as a Decimal', () {
      expect(groupDecimal(d('67412.555'), 2), '67,412.56');
      expect(groupDecimal(d('0.00001234'), 8), '0.00001234');
      expect(groupDecimal(d('-1234.5'), 1), '−1,234.5');
    });
  });

  group('PriceChart', () {
    const period = Duration(minutes: 15);
    final t = DateTime(2026, 10, 21, 10);
    Candle at(int minutes) =>
        Candle(t.add(Duration(minutes: minutes)), 100, 101, 99, 100);
    Widget chart(
      List<Candle> candles, {
      bool byTime = true,
      bool showLast = true,
      PlotMode mode = PlotMode.candles,
    }) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 1200,
            height: 400,
            child: PriceChart(
              candles: candles,
              period: period,
              placeByTime: byTime,
              showLast: showLast,
              mode: mode,
            ),
          ),
        ),
      ),
    );

    testWidgets('a gap in the candles takes up room', (tester) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(chart([at(0), at(15), at(30), at(90), at(105)]));
      double x(String label) => tester.getCenter(find.text(label)).dx;
      final slot = x('10:30') - x('10:15');
      expect(x('11:30') - x('10:30'), closeTo(slot * 4, 1));
    });

    testWidgets('side by side, the same candles close the gap', (tester) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        chart([at(0), at(15), at(30), at(90), at(105)], byTime: false),
      );
      double x(String label) => tester.getCenter(find.text(label)).dx;
      final slot = x('10:30') - x('10:15');
      expect(x('11:30') - x('10:30'), closeTo(slot, 1));
    });

    testWidgets('the axis spacing comes from the period, not the first gap', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(chart([at(0), at(60), at(75)]));
      // Read from the first two candles, 11:15 wouldn't be on an hour's grid.
      expect(find.text('11:15'), findsOneWidget);
    });

    testWidgets('4h buckets aligned to UTC get time labels in this time zone', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const fourHours = Duration(hours: 4);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 1200,
                height: 400,
                child: PriceChart(
                  period: fourHours,
                  placeByTime: true,
                  candles: [
                    for (var i = 0; i < 40; i++)
                      Candle(
                        DateTime.utc(2026, 10, 15).add(fourHours * i).toLocal(),
                        100,
                        101,
                        99,
                        100,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining(RegExp(r'^\d\d:\d\d$')), findsWidgets);
    });

    testWidgets('a daily bucket is named for the UTC day it covers', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const day = Duration(days: 1);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 1200,
                height: 400,
                child: PriceChart(
                  period: day,
                  placeByTime: true,
                  candles: [
                    for (var i = 0; i < 6; i++)
                      Candle(
                        DateTime.utc(2026, 10, 8).add(day * i).toLocal(),
                        100,
                        101,
                        99,
                        100,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('8 Oct'), findsOneWidget);
      expect(find.text('7 Oct'), findsNothing);
    });

    testWidgets('the tag prints the exact close, rounded as a Decimal', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // 1.005 is below 1.005 as a double, so it rounds down if printed from one.
      await tester.pumpWidget(
        chart([Candle(t, 1, 1.1, 0.9, 1.005, exactClose: d('1.005'))]),
      );
      expect(find.text('1.01'), findsOneWidget);
    });

    testWidgets('history only: no last-price tag or line', (tester) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final candles = [Candle(t, 1, 1.1, 0.9, 1.005, exactClose: d('1.005'))];
      await tester.pumpWidget(chart(candles));
      expect(find.text('1.01'), findsOneWidget);
      // The last-price line is the chart's only picture.
      expect(find.byType(SvgPicture), findsOneWidget);

      await tester.pumpWidget(chart(candles, showLast: false));
      expect(find.text('1.01'), findsNothing);
      expect(find.byType(SvgPicture), findsNothing);
      // The candles themselves are still drawn, with their axis.
      expect(_plot(tester).showLast, isFalse);
      expect(find.textContaining(RegExp(r'^\d\d:\d\d$')), findsWidgets);
    });

    testWidgets('history only in line mode: the painter is told not to mark '
        'the last close', (tester) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final candles = [
        Candle(t, 1, 1.1, 0.9, 1.005, exactClose: d('1.005')),
        Candle(t.add(period), 1.005, 1.2, 1, 1.137, exactClose: d('1.137')),
      ];
      await tester.pumpWidget(chart(candles, mode: PlotMode.line));
      expect(find.text('1.14'), findsOneWidget);
      expect(_plot(tester).showLast, isTrue);

      await tester.pumpWidget(
        chart(candles, mode: PlotMode.line, showLast: false),
      );
      expect(find.text('1.14'), findsNothing);
      expect(_plot(tester).showLast, isFalse);
    });

    testWidgets('with no exact close, the tag prints the double', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(chart([Candle(t, 1, 1.1, 0.9, 1.005)]));
      expect(find.text('1.00'), findsOneWidget);
    });

    testWidgets('line mode\'s base tag prints the exact open', (tester) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 1200,
                height: 400,
                child: PriceChart(
                  mode: PlotMode.line,
                  period: period,
                  placeByTime: true,
                  candles: [
                    Candle(t, 1.005, 1.1, 0.9, 1.005, exactOpen: d('1.005')),
                    Candle(t.add(period), 2, 2, 2, 2),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('1.01'), findsOneWidget);
    });

    test('a trade keeps the exact open and replaces the exact close', () {
      final k = Candle(
        t,
        1,
        2,
        1,
        2,
        exactOpen: d('1.5'),
        exactClose: d('1.75'),
      ).trade(3, exact: d('3.25'));
      expect(k.exactOpen, d('1.5'));
      expect(k.exactClose, d('3.25'));
      expect(
        Candle(t, 1, 2, 1, 2, exactClose: d('2')).trade(3).exactClose,
        isNull,
      );
    });
  });

  test('candles fall in slots by their time, with gaps kept', () {
    final t = DateTime.utc(2026, 10, 21, 10);
    const period = Duration(minutes: 15);
    expect(
      PriceChart.slotsOf([
        for (final i in const [0, 1, 4, 9])
          Candle(t.add(period * i), 1, 1, 1, 1),
      ], period),
      [0, 1, 4, 9],
    );
  });

  group('timeMarks over months', () {
    // The Home card's 3M and 1Y: candles that rarely open on a calendar
    // boundary still get a label at the first of each stretch (2026-12-03).
    test('3-day candles over 3 months: one label a month', () {
      const period = Duration(days: 3);
      final end = DateTime(2026, 9, 26);
      final times = [for (var i = 29; i >= 0; i--) end.subtract(period * i)];
      final marks = timeMarks(times, 11.3, period: period);
      expect([for (final i in marks) times[i].month], [7, 8, 9]);
      // Each on the month's first candle; the window opens on 1 Jul.
      expect(times[marks.first], DateTime(2026, 7, 1));
      for (final i in marks.skip(1)) {
        expect(times[i - 1].month, isNot(times[i].month));
      }
    });

    test('weekly candles over a year: one every two months, not one', () {
      const period = Duration(days: 7);
      final end = DateTime(2026, 9, 21);
      final times = [for (var i = 51; i >= 0; i--) end.subtract(period * i)];
      final marks = timeMarks(times, 6.5, period: period);
      expect(marks.length, inInclusiveRange(5, 7));
      // Evenly spread: about 9 weeks apart.
      for (var k = 1; k < marks.length; k++) {
        expect(marks[k] - marks[k - 1], inInclusiveRange(8, 10));
      }
    });

    test('daily candles keep their weekly labels', () {
      const period = Duration(days: 1);
      final end = DateTime(2026, 9, 26);
      final times = [for (var i = 29; i >= 0; i--) end.subtract(period * i)];
      final marks = timeMarks(times, 11.3, period: period);
      expect(
        [for (final i in marks) timeLabel(times[i], period)],
        ['3 Sep', '10 Sep', '17 Sep', '24 Sep'],
      );
    });
  });

  group('timeMarks with the interval given', () {
    test('marks UTC-aligned buckets by the UTC clock, not the local one', () {
      const period = Duration(hours: 4);
      final times = [
        for (var i = 0; i < 40; i++)
          DateTime.utc(2026, 10, 15).add(period * i).toLocal(),
      ];
      // At this width the labels sit 12 hours apart: every third candle.
      expect(timeMarks(times, 29, period: period, utcBoundaries: true), [
        for (var i = 0; i < 40; i += 3) i,
      ]);
    });

    test('a single candle can still get a mark', () {
      final t = DateTime(2026, 10, 21, 10);
      expect(timeMarks([t], 40, period: const Duration(hours: 1)), [0]);
    });

    test('a gap between the first two candles does not change the spacing', () {
      final t = DateTime(2026, 10, 21, 10);
      final times = [
        t,
        t.add(const Duration(hours: 1)),
        t.add(const Duration(hours: 1, minutes: 15)),
      ];
      // 15 minutes a candle, 60 wide: the labels may sit on every candle.
      expect(timeMarks(times, 60, period: const Duration(minutes: 15)), [
        0,
        1,
        2,
      ]);
      // Read from the first two, it would take an hour a candle.
      expect(timeMarks(times, 60), [0, 1]);
    });
  });

  group('LiveCandles.settled', () {
    final t = DateTime.utc(2026, 10, 21, 10);
    const period = Duration(minutes: 5);
    LiveCandles series(ValueNotifier<TimedPrice?> quote, {bool open = true}) =>
        LiveCandles.settled(
          seed: [
            Candle(t.subtract(period), 100, 101, 99, 100),
            Candle(t, 100, 101, 99, 100, minuteCount: 2, complete: !open),
          ],
          period: period,
          quote: quote,
        );

    test('trades only into an open candle, inside its bucket', () {
      final quote = ValueNotifier<TimedPrice?>(null);
      final live = series(quote);
      expect(live.candles.last.close, 100); // no quote, no trade

      quote.value = (
        price: 102,
        exact: d('102'),
        at: t.add(const Duration(minutes: 1)),
      );
      expect(live.candles.last.close, 102);
      expect(live.candles.last.high, 102);
      expect(live.candles.last.minuteCount, 2);
      expect(live.candles.last.complete, isFalse);
      expect(live.revision, 1);

      // Quoted at the bucket's end, and before it began: neither counts.
      quote.value = (price: 200, exact: d('200'), at: t.add(period));
      quote.value = (
        price: 50,
        exact: d('50'),
        at: t.subtract(const Duration(seconds: 1)),
      );
      expect(live.candles.last.close, 102);
      expect(live.revision, 1);
    });

    test('never opens a candle by counting updates', () {
      final quote = ValueNotifier<TimedPrice?>(null);
      final live = series(quote);
      for (var i = 0; i < 20; i++) {
        quote.value = (
          price: 100.0 + i,
          exact: Decimal.fromInt(100 + i),
          at: t.add(Duration(seconds: i)),
        );
      }
      expect(live.candles, hasLength(2));
      expect(live.candles.last.time, t);
    });

    test('a complete candle does not move, even from the constructor', () {
      final quote = ValueNotifier<TimedPrice?>((
        price: 150,
        exact: d('150'),
        at: t.add(const Duration(minutes: 1)),
      ));
      final live = series(quote, open: false);
      expect(live.candles.last.close, 100);
      quote.value = (
        price: 160,
        exact: d('160'),
        at: t.add(const Duration(minutes: 2)),
      );
      expect(live.candles.last.close, 100);
      expect(live.revision, 0);
    });

    test('an open candle takes a quote it opens with', () {
      final quote = ValueNotifier<TimedPrice?>((
        price: 103,
        exact: d('103'),
        at: t.add(const Duration(minutes: 1)),
      ));
      expect(series(quote).candles.last.close, 103);
    });

    test('stops listening when disposed', () {
      final quote = ValueNotifier<TimedPrice?>(null);
      final live = series(quote)..dispose();
      quote.value = (
        price: 102,
        exact: d('102'),
        at: t.add(const Duration(minutes: 1)),
      );
      expect(live.candles.last.close, 100);
    });
  });

  test('LiveCandles trades into the last candle, then rolls the window', () {
    final t = DateTime(2026, 9, 26, 14);
    final price = ValueNotifier<double>(101);
    final live = LiveCandles(
      seed: [Candle(t, 99, 100, 98, 100), Candle(t, 100, 100, 100, 100)],
      period: const Duration(minutes: 15),
      price: price,
      updatesPerCandle: 2,
    );
    // Anchored to the live price on start.
    expect(live.candles.last.close, 101);
    expect(live.candles.last.high, 101);

    price.value = 97;
    expect(live.candles.last.low, 97);
    expect(live.candles.length, 2);

    price.value = 99;
    expect(live.candles.length, 2, reason: 'window keeps its length');
    expect(live.candles.last.open, 99);
    expect(live.candles.last.time, t.add(const Duration(minutes: 15)));
    expect(live.candles.first.close, 99);
    expect(live.revision, 2);
    live.dispose();
  });

  testWidgets('on a line the line bends through a pin, at its own price', (
    tester,
  ) async {
    final t0 = DateTime(2026, 9, 1);
    final candles = [
      for (var i = 0; i < 4; i++)
        Candle(
          t0.add(Duration(days: i)),
          100.0 + i * 10,
          140,
          80,
          110.0 + i * 10,
        ),
    ];
    // Half a day into the second candle, well off any close.
    final at = t0.add(const Duration(days: 1, hours: 12));
    final probe = ChartShapeProbe();
    Future<Offset> pinAt(double price, PlotMode mode) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 300,
              child: PriceChart(
                candles: candles,
                period: const Duration(days: 1),
                mode: mode,
                morphKey: 'pin',
                probe: probe,
                pins: [
                  ChartPin(
                    time: at,
                    price: price,
                    child: const SizedBox(key: Key('pin')),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return tester.getCenter(find.byKey(const Key('pin')));
    }

    // On a line, the face keeps its price, and the line gains a point
    // there: the four closes and the pin, the live end still last.
    final high = await pinAt(135, PlotMode.line);
    final low = await pinAt(85, PlotMode.line);
    expect(low.dy - high.dy, greaterThan(50));
    expect(high.dx, closeTo(low.dx, 0.5));
    final points = probe.shape!.points;
    expect(points, hasLength(5));
    expect(points[1].dx, lessThan(points[2].dx));
    expect(points.last.dx, greaterThan(points[3].dx));
    // On candles it sits at the same price, and the line has no part.
    final candle = await pinAt(85, PlotMode.candles);
    expect(candle.dy, closeTo(low.dy, 0.5));
  });
}

/// The chart's plot painter, read through its one public flag.
dynamic _plot(WidgetTester tester) => tester
    .widget<CustomPaint>(
      find
          .descendant(
            of: find.byType(PriceChart),
            matching: find.byType(CustomPaint),
          )
          .first,
    )
    .painter;
