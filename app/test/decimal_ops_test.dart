import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/charting/price_scale.dart';
import 'package:vista_colosseum/core/numeric/decimal_ops.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/live/live_feed.dart';
import 'package:vista_colosseum/features/live/market_prices.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

void main() {
  // The one rounding into int cents (#4): half away from zero, on the exact
  // value. A double rounds 1.005 to 100 cents, because 1.005 is 1.00499…
  test('centsOf rounds the exact half cent away from zero', () {
    expect(centsOf(d('1.005')), 101);
    expect(centsOf(d('1.0049')), 100);
    expect(centsOf(d('-1.005')), -101);
    expect(centsOf(d('440.545')), 44055);
  });

  test('an order handed cents keeps them, held just past the cap', () {
    OrderIntent intent(int cents) => OrderIntent(
      actionId: 'a-cents',
      symbol: 'ETH',
      name: 'Ethereum',
      side: TradeSide.long,
      units: d('1'),
      price: d('1'),
      leverage: 1,
      notionalCents: cents,
    );
    expect(intent(44055).notionalCents, 44055);
    expect(
      intent(OrderIntent.maxNotionalCents * 2).notionalCents,
      OrderIntent.maxNotionalCents + 1,
    );
  });

  // Without cents handed in, an order works its notional out from its size
  // and price exactly (#4): 2.05 × 214.90 is 440.545, which a double makes
  // 440.54499… and rounds a cent short.
  test('an order rounds its own notional exactly', () {
    final intent = OrderIntent(
      actionId: 'a-own',
      symbol: 'SOL',
      name: 'Solana',
      side: TradeSide.long,
      units: d('2.05'),
      price: d('214.90'),
      leverage: 10,
    );
    expect(intent.notionalCents, 44055);
  });

  // The places a price prints at are read off the Decimal (#4): a double
  // makes this price 1.0, and so prints it with two places, not four.
  test('a price a hair under a dollar keeps four places', () {
    // The demo's trader markets keep their four places.
    expect(MarketPrices.formatDecimal(d('0.088')), r'$0.0880');
    expect(MarketPrices.decimalsOf(d('0.0001')), 4);
    expect(MarketPrices.decimalsFor(0.0001), 4);
    expect(MarketPrices.shown(d('0.08804')), d('0.088'));
    // A Gateway quote keeps four significant figures.
    expect(MarketPrices.formatQuote(d('0.00001234')), r'$0.00001234');
    expect(MarketPrices.formatQuote(d('0.088')), r'$0.08800');
    expect(MarketPrices.formatQuote(d('0.5')), r'$0.5000');
    expect(MarketPrices.formatQuote(d('214.9')), r'$214.90');
    expect(MarketPrices.formatQuote(d('67412'), compact: true), r'$67,412');
    expect(MarketPrices.formatDecimal(d('0.99999999999999999')), r'$1.0000');
  });

  // formatQuote prints from the rounded Decimal; the double route it replaced
  // gave these same strings, rounding and grouping included.
  test('formatQuote prints what the double route did, from the Decimal', () {
    String viaDouble(Decimal price, {required bool compact}) {
      final places = price < Decimal.one
          ? exactSubDollarPlaces(price)
          : MarketPrices.decimalsOf(price, compact: compact);
      return formatUsd(toPixels(price, scale: places), decimals: places);
    }

    for (final v in [
      '0.00001234',
      '0.00000123456',
      '0.088',
      '0.5',
      '0.0999999',
      '0.99995',
      '1',
      '150.25',
      '999.995',
      '1000',
      '1000.5',
      '67412.5',
      '1234567.891',
      '0',
      '-5.5',
      '-0.00001234',
    ]) {
      for (final compact in [false, true]) {
        expect(
          MarketPrices.formatQuote(d(v), compact: compact),
          viaDouble(d(v), compact: compact),
          reason: '$v compact=$compact',
        );
      }
    }
    expect(MarketPrices.formatQuote(d('1000.5')), r'$1,000.50');
    expect(MarketPrices.formatQuote(d('1000.5'), compact: true), r'$1,001');
    expect(MarketPrices.formatQuote(d('999.995')), r'$1,000.00');
    expect(MarketPrices.formatQuote(d('-5.5')), r'−$5.5000');
    expect(MarketPrices.formatQuote(d('0')), r'$0.0000');
  });
}
