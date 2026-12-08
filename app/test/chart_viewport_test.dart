import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/charting/charting.dart';
import 'package:vista_colosseum/features/market/trader_market_screen.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

/// Pinch to zoom and drag to slide on a trade page's chart.
void main() {
  setUp(Scenario.reset);

  const period = Duration(minutes: 15);
  List<Candle> series(int n) => [
    for (var i = 0; i < n; i++)
      Candle(DateTime(2026, 12, 5).add(period * i), 100, 102, 98, 100.0 + i),
  ];

  late List<Candle> shown;
  late bool atEnd;

  Future<void> pumpViewport(
    WidgetTester tester,
    List<Candle> candles, {
    Object? resetKey,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 400,
          height: 300,
          child: ChartViewport(
            candles: candles,
            resetKey: resetKey,
            builder: (context, s, end) {
              shown = s;
              atEnd = end;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    ),
  );

  /// Two fingers from [gap] apart to [to] apart, about the middle.
  Future<void> pinch(WidgetTester tester, double gap, double to) async {
    const mid = Offset(200, 150);
    final a = await tester.startGesture(mid - Offset(gap / 2, 0), pointer: 1);
    final b = await tester.startGesture(mid + Offset(gap / 2, 0), pointer: 2);
    for (var s = 1; s <= 10; s++) {
      final g = gap + (to - gap) * s / 10;
      await a.moveTo(mid - Offset(g / 2, 0));
      await b.moveTo(mid + Offset(g / 2, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pump();
  }

  testWidgets('opens on the newest candles, following the live one', (
    tester,
  ) async {
    final candles = series(200);
    await pumpViewport(tester, candles);
    expect(shown, hasLength(ChartViewport.opening));
    expect(shown.last, candles.last);
    expect(atEnd, isTrue);
    expect(find.text('Reset'), findsNothing);
  });

  testWidgets('a series shorter than the opening view is shown whole', (
    tester,
  ) async {
    await pumpViewport(tester, series(25));
    expect(shown, hasLength(25));
    await tester.dragFrom(const Offset(100, 150), const Offset(200, 0));
    await tester.pump();
    expect(atEnd, isTrue);
    expect(find.text('Reset'), findsNothing);
  });

  testWidgets('pinching out zooms in, never past the fewest candles; '
      'pinching in shows up to the whole history; Reset brings back the '
      'opening view', (tester) async {
    final candles = series(200);
    await pumpViewport(tester, candles);
    await pinch(tester, 100, 200);
    expect(shown.length, inInclusiveRange(18, 22));
    expect(atEnd, isTrue);
    expect(find.text('Reset'), findsOneWidget);

    await pinch(tester, 40, 360);
    expect(shown, hasLength(ChartViewport.minCandles));

    // Pinching in can't show more than there is.
    await pinch(tester, 360, 10);
    expect(shown, hasLength(200));
    expect(atEnd, isTrue);

    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(shown, hasLength(ChartViewport.opening));
    expect(find.text('Reset'), findsNothing);
  });

  testWidgets('dragging right slides back through the history from the '
      'first touch, and left comes forward again, stopping at either end', (
    tester,
  ) async {
    final candles = series(200);
    await pumpViewport(tester, candles);

    await tester.dragFrom(const Offset(100, 150), const Offset(200, 0));
    await tester.pump();
    expect(atEnd, isFalse);
    expect(shown, hasLength(ChartViewport.opening));
    expect(shown.last.time.isBefore(candles.last.time), isTrue);
    expect(find.text('Reset'), findsOneWidget);

    // Far past the first candle: stops on it.
    for (var i = 0; i < 6; i++) {
      await tester.dragFrom(const Offset(20, 150), const Offset(360, 0));
      await tester.pump();
    }
    expect(shown.first, candles.first);

    // Far past the newest: back on it, following again.
    for (var i = 0; i < 6; i++) {
      await tester.dragFrom(const Offset(380, 150), const Offset(-360, 0));
      await tester.pump();
    }
    expect(atEnd, isTrue);
    expect(shown.last, candles.last);
  });

  testWidgets('slid back, the view stays on its candles as new ones roll in', (
    tester,
  ) async {
    final candles = series(200);
    await pumpViewport(tester, candles);
    await tester.dragFrom(const Offset(100, 150), const Offset(200, 0));
    await tester.pump();
    final last = shown.last;

    // The live series drops its oldest candle as a new one opens.
    final rolled = [
      ...candles.skip(1),
      Candle(candles.last.time.add(period), 100, 102, 98, 200),
    ];
    await pumpViewport(tester, rolled);
    expect(shown.last, last);
    expect(atEnd, isFalse);
  });

  testWidgets('another timeframe opens on the newest candles again', (
    tester,
  ) async {
    final candles = series(200);
    await pumpViewport(tester, candles, resetKey: 1);
    await pinch(tester, 100, 200);
    expect(shown.length, lessThan(ChartViewport.opening));
    await pumpViewport(tester, candles, resetKey: 2);
    expect(shown, hasLength(ChartViewport.opening));
    expect(find.text('Reset'), findsNothing);
  });

  test('pins after the candles in view are left off; earlier ones stay', () {
    final candles = series(10);
    final shown = candles.sublist(2, 6);
    ChartPin at(int i) => ChartPin(
      time: DateTime(2026, 12, 5).add(period * i),
      price: 100,
      child: const SizedBox(),
    );
    final kept = ChartViewport.pinsIn(
      [at(0), at(3), at(5), at(8)],
      shown,
      period,
    );
    expect(
      [for (final p in kept) p.time],
      [at(0).time, at(3).time, at(5).time],
    );
  });

  testWidgets('an asset\'s chart slides back from the first touch, with '
      'its last close no longer tagged as the price, and zooms', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const VistaApp(home: AssetTradeScreen(ticker: 'BTC')),
    );
    await tester.pumpAndSettle();
    final chart = find.byType(PriceChart);
    PriceChart drawn() => tester.widget<PriceChart>(chart);
    expect(drawn().candles, hasLength(ChartViewport.opening));
    expect(drawn().showLast, isTrue);
    final newest = drawn().candles.last.time;

    // A finger moves in small steps; the page's own vertical drag shares
    // the gesture until it is clearly sideways.
    final mid = tester.getCenter(chart);
    final drag = await tester.startGesture(mid);
    for (var s = 1; s <= 15; s++) {
      await drag.moveTo(mid + Offset(10.0 * s, 0));
      await tester.pump();
    }
    await drag.up();
    await tester.pump();
    expect(drawn().showLast, isFalse);
    expect(drawn().candles.last.time.isBefore(newest), isTrue);

    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(drawn().candles, hasLength(ChartViewport.opening));
    expect(drawn().showLast, isTrue);

    final a = await tester.startGesture(mid - const Offset(40, 0), pointer: 1);
    final b = await tester.startGesture(mid + const Offset(40, 0), pointer: 2);
    for (var s = 1; s <= 10; s++) {
      await a.moveTo(mid - Offset(40.0 + 8 * s, 0));
      await b.moveTo(mid + Offset(40.0 + 8 * s, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pump();
    expect(drawn().candles.length, lessThan(ChartViewport.opening));
  });

  testWidgets('a trader market\'s chart zooms too', (tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const VistaApp(home: TraderMarketScreen(handle: '0xreal')),
    );
    await tester.pumpAndSettle();
    final chart = find.byType(PriceChart);
    final full = tester.widget<PriceChart>(chart).candles.length;
    final mid = tester.getCenter(chart);
    final a = await tester.startGesture(mid - const Offset(40, 0), pointer: 1);
    final b = await tester.startGesture(mid + const Offset(40, 0), pointer: 2);
    for (var s = 1; s <= 10; s++) {
      await a.moveTo(mid - Offset(40.0 + 8 * s, 0));
      await b.moveTo(mid + Offset(40.0 + 8 * s, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pump();
    expect(tester.widget<PriceChart>(chart).candles.length, lessThan(full));
    expect(find.text('Reset'), findsOneWidget);
  });
}
