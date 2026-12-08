import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/charting/charting.dart';
import 'package:vista_colosseum/core/numeric/decimal_ops.dart';
import 'package:vista_colosseum/features/assets/assets_repository.dart';
import 'package:vista_colosseum/features/calls/calls_store.dart';
import 'package:vista_colosseum/features/live/market_prices.dart';
import 'package:vista_colosseum/features/trade/trade_mock.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

void main() {
  setUp(Scenario.reset);

  test('every interval samples one path: the same moment, the same price', () {
    final path = PricePath(key: 'ETH', last: 2968.40, now: TradeMock.chartEnd);
    final hour = path.candles(
      period: const Duration(hours: 1),
      end: alignToPeriod(TradeMock.chartEnd, const Duration(hours: 1)),
    );
    final quarter = path.candles(
      period: const Duration(minutes: 15),
      end: TradeMock.chartEnd,
    );
    // An hour candle opens where the 15m candle opening then does.
    for (final h in hour) {
      final q = quarter.where((c) => c.time == h.time);
      if (q.isEmpty) continue;
      expect(h.open, closeTo(q.single.open, 1e-9));
    }
    expect(hour.last.close, 2968.40);
    expect(quarter.last.close, 2968.40);
  });

  test('a path passes exactly through its anchors', () {
    final at = TradeMock.chartEnd.subtract(const Duration(minutes: 40));
    final path = PricePath(
      key: 'ETH',
      last: 2968.40,
      now: TradeMock.chartEnd,
      anchors: [(at, 2963.0)],
    );
    expect(path.at(at), closeTo(2963.0, 1e-6));
    expect(path.at(TradeMock.chartEnd), closeTo(2968.40, 1e-9));
  });

  test(
    "each ETH caller's entry is inside its candle on every interval",
    () async {
      final entries = CallsStore.entriesOn('ETH');
      expect(entries, isNotEmpty);
      expect(toPixels(MarketPrices.base('ETH')), greaterThan(0));
      for (final g in CandleGranularity.values) {
        final candles = await const MockAssetsRepository().latestCandles(
          'ETH',
          g,
        );
        for (final (time, price) in entries) {
          if (time.isBefore(candles.first.time)) continue;
          final c = candles.lastWhere((c) => !c.time.isAfter(time));
          expect(
            price,
            inInclusiveRange(c.low - 1e-6, c.high + 1e-6),
            reason: '${g.wire} at $time',
          );
        }
      }
    },
  );
}
