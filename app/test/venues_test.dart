import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/api/gateway_client.dart';
import 'package:vista_colosseum/api/wire_decimal.dart';
import 'package:vista_colosseum/features/assets/assets_repository.dart';
import 'package:vista_colosseum/features/live/prices_repository.dart';
import 'package:vista_colosseum/features/live/venues.dart';

final _now = DateTime.utc(2026, 10, 21, 11, 0, 30);
final _edge = DateTime.utc(2026, 10, 21, 11);

AssetPrice _quote(
  String venue, {
  Duration age = Duration.zero,
  bool cached = false,
}) => AssetPrice(
  asset: 'SOL',
  exchange: venue,
  price: WireDecimal.parse('150.00'),
  change24hPct: null,
  at: _now.subtract(age),
  servedFromCache: cached,
);

/// A detail for [venues], each mapped to how long ago its newest candle was;
/// null is no candles at all.
AssetDetail _detail(Map<String, Duration?> venues) => AssetDetail(
  summary: AssetSummary(
    assetId: 'SOL',
    symbol: 'SOL',
    name: 'Solana',
    priceVenues: venues.keys.toList(),
  ),
  settledEdge: _edge,
  byVenue: [
    for (final MapEntry(key: venue, value: ago) in venues.entries)
      AssetVenueDetail(
        venue: venue,
        lastCandleAt: ago == null ? null : _edge.subtract(ago),
      ),
  ],
);

const _recent = Duration(minutes: 1);
const _old = Duration(hours: 1);
const _staleAge = Duration(seconds: 31);

void main() {
  group('isStaleQuote', () {
    const held = Duration(seconds: 1);
    AssetPrice at(Duration age, {bool cached = false}) => AssetPrice(
      asset: 'SOL',
      exchange: 'JUPITER',
      price: WireDecimal.parse('150'),
      change24hPct: null,
      at: _now.subtract(age),
      servedFromCache: cached,
    );

    test('exactly 30 seconds old is still fresh; a moment more is not', () {
      expect(
        isStaleQuote(at(const Duration(seconds: 30)), _now, held),
        isFalse,
      );
      expect(
        isStaleQuote(
          at(const Duration(seconds: 30, milliseconds: 1)),
          _now,
          held,
        ),
        isTrue,
      );
    });

    test('a quote from the cache is stale however new', () {
      expect(isStaleQuote(at(Duration.zero, cached: true), _now, held), isTrue);
    });

    test('a timestamp that stopped moving is stale by the monotonic clock', () {
      final q = at(Duration.zero);
      expect(isStaleQuote(q, _now, const Duration(seconds: 30)), isFalse);
      expect(isStaleQuote(q, _now, const Duration(seconds: 31)), isTrue);
    });

    test(
      'a negative age is unmeasured, and only the monotonic clock decides',
      () {
        final ahead = at(const Duration(minutes: -5));
        expect(isStaleQuote(ahead, _now, held), isFalse);
        expect(isStaleQuote(ahead, _now, const Duration(seconds: 31)), isTrue);
      },
    );
  });

  group('quoteAgeText', () {
    const held = Duration(seconds: 1);
    AssetPrice quote({
      Duration age = Duration.zero,
      int? upstream,
      bool cached = false,
      int? cacheAge,
    }) => AssetPrice(
      asset: 'SOL',
      exchange: 'JUPITER',
      price: WireDecimal.parse('150'),
      change24hPct: null,
      at: _now.subtract(age),
      upstreamAgeMs: upstream,
      servedFromCache: cached,
      cacheAgeMs: cacheAge,
    );

    test('shows the venue\'s age, and never calls a null one fresh', () {
      expect(quoteAgeText(quote(upstream: 850), _now, held), 'Age under 1s');
      expect(quoteAgeText(quote(upstream: 2500), _now, held), 'Age 2s');
      expect(quoteAgeText(quote(), _now, held), 'Age not measured');
    });

    test('the stale marker wins over the venue\'s age', () {
      expect(
        quoteAgeText(
          quote(age: const Duration(seconds: 45), upstream: 850),
          _now,
          held,
        ),
        'Stale, 45s old',
      );
    });

    test('a cached quote says so, with how long it has been held', () {
      expect(
        quoteAgeText(quote(cached: true, cacheAge: 12000), _now, held),
        'Stale, from cache 12s old',
      );
      expect(
        quoteAgeText(quote(cached: true), _now, held),
        'Stale, from cache',
      );
    });

    test(
      'a clock running behind can\'t understate how long it has been held',
      () {
        expect(
          quoteAgeText(
            quote(age: const Duration(minutes: -5)),
            _now,
            const Duration(seconds: 31),
          ),
          'Stale, 31s old',
        );
        expect(
          quoteAgeText(
            quote(age: const Duration(seconds: 20)),
            _now,
            const Duration(seconds: 60),
          ),
          'Stale, 60s old',
        );
      },
    );
  });

  group('PriceFeedHealth', () {
    setUp(PriceFeedHealth.reset);

    for (final (name, e) in const [
      ('502', GatewayException(502, 'bad_gateway')),
      ('503', GatewayException(503, 'service_unavailable')),
      ('504', GatewayException(504, 'gateway_timeout')),
      ('a timeout', GatewayException(0, 'timeout')),
      ('no network', GatewayException(0, 'network')),
    ]) {
      test('two polls in a row with $name make it unavailable', () {
        PriceFeedHealth.failed(e);
        expect(PriceFeedHealth.unavailable, isFalse);
        PriceFeedHealth.failed(e);
        expect(PriceFeedHealth.unavailable, isTrue);
        PriceFeedHealth.succeeded();
        expect(PriceFeedHealth.unavailable, isFalse);
      });
    }

    for (final (name, e) in <(String, Object)>[
      ('401', const GatewayException(401, 'unauthorized')),
      ('429', const GatewayException(429, 'rate_limited')),
      ('500', const GatewayException(500, 'internal_error')),
      ('no token', const GatewayException(0, 'no_token')),
      ('a parse error', const FormatException('bad')),
    ]) {
      test('$name keeps the last price, and breaks a run of outages', () {
        PriceFeedHealth.failed(e);
        PriceFeedHealth.failed(e);
        expect(PriceFeedHealth.unavailable, isFalse);

        PriceFeedHealth.failed(const GatewayException(503, 'down'));
        PriceFeedHealth.failed(e);
        PriceFeedHealth.failed(const GatewayException(503, 'down'));
        expect(PriceFeedHealth.unavailable, isFalse);
      });
    }

    test('another error during an outage does not bring the price back', () {
      const down = GatewayException(503, 'service_unavailable');
      PriceFeedHealth.failed(down);
      PriceFeedHealth.failed(down);
      PriceFeedHealth.failed(const GatewayException(500, 'internal_error'));
      expect(PriceFeedHealth.unavailable, isTrue);
      PriceFeedHealth.failed(const GatewayException(401, 'unauthorized'));
      expect(PriceFeedHealth.unavailable, isTrue);
      PriceFeedHealth.succeeded();
      expect(PriceFeedHealth.unavailable, isFalse);
    });

    test('every poll is heard, good or bad', () {
      final before = PriceFeedHealth.polls.value;
      PriceFeedHealth.succeeded();
      PriceFeedHealth.failed(const GatewayException(401, 'unauthorized'));
      expect(PriceFeedHealth.polls.value, before + 2);
    });
  });

  group('isMissingMarket', () {
    test('only the named tokens mean a missing market', () {
      for (final e in const [
        GatewayException(404, 'asset_not_listed'),
        GatewayException(400, 'invalid_asset'),
        GatewayException(404, 'not_priced_at_venue'),
      ]) {
        expect(isMissingMarket(e), isTrue, reason: '$e');
      }
      for (final e in <Object>[
        const GatewayException(404, 'not_found'),
        const GatewayException(503, 'asset_not_listed'),
        const GatewayException(400, 'invalid_range'),
        StateError('asset_not_listed'),
      ]) {
        expect(isMissingMarket(e), isFalse, reason: '$e');
      }
    });
  });

  group('pickRowVenue', () {
    const all = ['PACIFICA', 'JUPITER', 'GMTRADE'];

    test('takes the first fresh venue in order, not the listed order', () {
      expect(
        pickRowVenue(all, {
          'PACIFICA': _quote('PACIFICA'),
          'JUPITER': _quote('JUPITER'),
        }, _now),
        'JUPITER',
      );
    });

    test('skips a stale venue for a fresh one', () {
      expect(
        pickRowVenue(all, {
          'JUPITER': _quote('JUPITER', age: const Duration(minutes: 5)),
          'PACIFICA': _quote('PACIFICA'),
        }, _now),
        'PACIFICA',
      );
    });

    test('skips a venue whose timestamp stopped moving', () {
      expect(
        pickRowVenue(
          all,
          {'JUPITER': _quote('JUPITER'), 'PACIFICA': _quote('PACIFICA')},
          _now,
          heldFor: (v) =>
              v == 'JUPITER' ? const Duration(seconds: 31) : Duration.zero,
        ),
        'PACIFICA',
      );
    });

    test('with nothing fresh, takes the first that quotes', () {
      expect(
        pickRowVenue(all, {
          'GMTRADE': _quote('GMTRADE', age: const Duration(minutes: 5)),
        }, _now),
        'GMTRADE',
      );
    });

    test('with no quotes, takes the first listed', () {
      expect(pickRowVenue(all, const {}, _now), 'PACIFICA');
    });

    test('never takes a quote at a venue that does not price the asset', () {
      expect(
        pickRowVenue(
          const ['PHOENIX'],
          {'JUPITER': _quote('JUPITER'), 'PHOENIX': _quote('PHOENIX')},
          _now,
        ),
        'PHOENIX',
      );
    });
  });

  group('pickVenue', () {
    test(
      'goes through the venues in order, whatever order they are listed',
      () {
        expect(
          pickVenue(_detail({'PACIFICA': _recent, 'JUPITER': _recent}), {
            'PACIFICA': _quote('PACIFICA'),
            'JUPITER': _quote('JUPITER'),
          }, _now),
          'JUPITER',
        );
      },
    );

    test('a fresh quote without recent candles gives way to one with both', () {
      expect(
        pickVenue(_detail({'JUPITER': _old, 'PACIFICA': _recent}), {
          'JUPITER': _quote('JUPITER'),
          'PACIFICA': _quote('PACIFICA'),
        }, _now),
        'PACIFICA',
      );
    });

    test('a dead top venue with a stale quote is skipped', () {
      expect(
        pickVenue(_detail({'JUPITER': _recent, 'PACIFICA': _recent}), {
          'JUPITER': _quote('JUPITER', age: _staleAge),
          'PACIFICA': _quote('PACIFICA'),
        }, _now),
        'PACIFICA',
      );
    });

    test('a quote served from the cache is not fresh', () {
      expect(
        pickVenue(_detail({'JUPITER': _recent, 'PACIFICA': _recent}), {
          'JUPITER': _quote('JUPITER', cached: true),
          'PACIFICA': _quote('PACIFICA'),
        }, _now),
        'PACIFICA',
      );
    });

    test('with no recent candles anywhere, the first fresh quote', () {
      expect(
        pickVenue(_detail({'JUPITER': _old, 'PACIFICA': _old}), {
          'JUPITER': _quote('JUPITER', age: _staleAge),
          'PACIFICA': _quote('PACIFICA'),
        }, _now),
        'PACIFICA',
      );
    });

    test('with nothing fresh, the first that quotes', () {
      expect(
        pickVenue(_detail({'JUPITER': null, 'PACIFICA': _recent}), {
          'PACIFICA': _quote('PACIFICA', age: _staleAge),
        }, _now),
        'PACIFICA',
      );
    });

    test('with no quote, the first with candles', () {
      expect(
        pickVenue(_detail({'JUPITER': null, 'PACIFICA': _old}), const {}, _now),
        'PACIFICA',
      );
    });

    test('with no quote and no candles, the first listed', () {
      expect(
        pickVenue(_detail({'PHOENIX': null, 'JUPITER': null}), const {}, _now),
        'PHOENIX',
      );
    });

    test('a venue that does not price the asset is never picked', () {
      expect(
        pickVenue(_detail({'PACIFICA': _recent}), {
          'JUPITER': _quote('JUPITER'),
          'PACIFICA': _quote('PACIFICA'),
        }, _now),
        'PACIFICA',
      );
    });

    test('a device clock behind the quote still counts it as fresh', () {
      expect(
        pickVenue(_detail({'JUPITER': _recent}), {
          'JUPITER': _quote('JUPITER', age: const Duration(minutes: -5)),
        }, _now),
        'JUPITER',
      );
    });
  });

  group('Venues.label', () {
    test('names where the price comes from', () {
      expect(Venues.label('JUPITER'), 'Jupiter spot');
      expect(Venues.label('GMTRADE'), 'GMTrade (Pyth oracle)');
      expect(Venues.label('PACIFICA'), 'Pacifica Perps');
      expect(Venues.label('PHOENIX'), 'Phoenix Perps');
    });
  });

  group('VenueQuotes', () {
    tearDown(VenueQuotes.reset);

    test('compares venue tokens case-insensitively', () {
      VenueQuotes.put(_quote('jupiter'));
      expect(VenueQuotes.of('SOL', 'JUPITER').value, isNotNull);
    });

    test('heldFor counts from the last newer timestamp, and only then', () {
      var clock = Duration.zero;
      VenueQuotes.monotonic = () => clock;
      VenueQuotes.put(_quote('JUPITER'));
      clock = const Duration(seconds: 20);
      expect(VenueQuotes.heldFor('SOL', 'JUPITER'), clock);

      // The same timestamp again doesn't count as moving.
      VenueQuotes.put(_quote('JUPITER'));
      expect(VenueQuotes.heldFor('SOL', 'JUPITER'), clock);

      VenueQuotes.put(_quote('JUPITER', age: const Duration(seconds: -5)));
      expect(VenueQuotes.heldFor('SOL', 'JUPITER'), Duration.zero);
    });

    test('priceOf is null until a quote, then keeps following it', () {
      expect(VenueQuotes.priceOf('SOL', 'JUPITER'), isNull);
      VenueQuotes.put(_quote('JUPITER'));
      final price = VenueQuotes.priceOf('SOL', 'JUPITER')!;
      final before = price.value;
      var heard = 0;
      price.addListener(() => heard++);
      VenueQuotes.put(
        AssetPrice(
          asset: 'SOL',
          exchange: 'JUPITER',
          price: WireDecimal.parse('1234.5'),
          change24hPct: null,
          at: _now.add(const Duration(seconds: 1)),
        ),
      );
      expect(heard, 1);
      expect(price.value, isNot(before));
      expect(price.value, WireDecimal.parse('1234.5').value);
    });

    test('a quote held too long loses to a fresh venue when picking', () {
      final venues = pickVenue(
        _detail({'JUPITER': _recent, 'PACIFICA': _recent}),
        {
          'JUPITER': _quote('JUPITER', age: const Duration(minutes: -5)),
          'PACIFICA': _quote('PACIFICA'),
        },
        _now,
        heldFor: (v) =>
            v == 'JUPITER' ? const Duration(seconds: 31) : Duration.zero,
      );
      expect(venues, 'PACIFICA');
    });

    test('drops a venue outside Phase 1', () {
      VenueQuotes.put(_quote('HYPERLIQUID'));
      expect(VenueQuotes.ofAsset('SOL'), isEmpty);
      expect(VenueQuotes.of('SOL', 'HYPERLIQUID').value, isNull);
    });

    test('a slow poll never moves a quote backwards', () {
      VenueQuotes.put(_quote('JUPITER'));
      final held = VenueQuotes.of('SOL', 'JUPITER').value;
      VenueQuotes.put(_quote('JUPITER', age: const Duration(seconds: 5)));
      expect(VenueQuotes.of('SOL', 'JUPITER').value, same(held));
      final newer = _quote('JUPITER', age: const Duration(seconds: -5));
      VenueQuotes.put(newer);
      expect(VenueQuotes.of('SOL', 'JUPITER').value, same(newer));
    });

    test('a listener hears the new quote', () {
      var heard = 0;
      VenueQuotes.of('SOL', 'JUPITER').addListener(() => heard++);
      VenueQuotes.put(_quote('JUPITER'));
      expect(heard, 1);
    });
  });
}
