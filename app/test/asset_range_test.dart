import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/core/numeric/decimal_ops.dart';
import 'package:vista_colosseum/features/live/market_prices.dart';
import 'package:vista_colosseum/features/trade/trade_mock.dart';

void main() {
  test("each asset's 24h range is its own, around its price", () {
    for (final MapEntry(key: ticker, value: q) in TradeMock.quotes.entries) {
      final last = toPixels(MarketPrices.base(ticker));
      final (low, high) = TradeMock.range24h(
        ticker,
        last: last,
        changePct: q.changePct,
      );
      final dayAgo = last / (1 + q.changePct / 100);
      expect(low, lessThanOrEqualTo(last), reason: ticker);
      expect(high, greaterThanOrEqualTo(last), reason: ticker);
      // It takes in the move the header states.
      expect(low, lessThanOrEqualTo(dayAgo), reason: ticker);
      expect(high, greaterThanOrEqualTo(dayAgo), reason: ticker);
      // Within a day's reach of the price, not another market's.
      expect(low, greaterThan(last * 0.8), reason: ticker);
      expect(high, lessThan(last * 1.2), reason: ticker);
    }
  });
}
