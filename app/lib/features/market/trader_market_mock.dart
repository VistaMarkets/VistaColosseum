import '../trade/trade_mock.dart';

import 'package:decimal/decimal.dart';

import '../../core/numeric/decimal_ops.dart';
import '../../design_system/vista_format.dart';
import '../../scenario/scenario.dart';
import '../people/people_mock.dart';
import '../people/trader_roster.dart';
import '../portfolio/portfolio_mock.dart';
import 'market_mock.dart';

/// Mock content from Figma 236:102, 237:373, 241:102, 237:530 and 237:694.
/// Simulated; not market data.
abstract final class TraderMarketMock {
  static const marketCap = r'$44.0M';
  static const capChange = r'+$1.8M';
  static const change24h = '+4.27%';

  /// Units in every trader market; cap = unit price × supply.
  static const supply = 100000000;

  /// "$44.0M" for a unit price of $0.44, "$10,000" for $0.0001.
  static String capFor(Decimal unitPrice) =>
      formatCap(centsOf(unitPrice * Decimal.fromInt(supply)));

  /// The user's trader market, which is their listed market (VC-MKT-001,
  /// ruled 2026-10-09). Explore, Trader market, Profile and
  /// `MarketPrices` read it here: the listing's cap once listed, and the
  /// seed's before any listing, so the default demo keeps its market.
  static const own = PortfolioMock.handle;
  static int get ownCapCents =>
      Scenario.ownCapCents ?? YourMarketMock.seededCapCents;

  /// Whether [own] has the seed's history: false only for a fresh listing.
  static bool get ownHasHistory =>
      Scenario.ownCapCents == null || Scenario.ownCapHasHistory;

  /// [own]'s 24h move in int cents: the seed's 1D move, or 0 when fresh.
  static int get ownDayMoveCents => ownHasHistory
      ? YourMarketMock.seededCapMovesCents[PortfolioMock.spans.indexOf('1D')]
      : 0;

  /// [own]'s unit price in dollars: $0.44 seeded, $0.0001 fresh. Rounded
  /// once to the four places a unit price is shown at ([formatUnitPrice]).
  static Decimal get ownUnitPrice => divide(
    Decimal.fromInt(ownCapCents).shift(-2),
    Decimal.fromInt(YourMarketMock.supplyUnits),
    scale: 4,
  )!;

  /// [own]'s 24h change in hundredths of a percent, half-up (seed: 427).
  static int get ownDayChangeBp {
    final move = ownDayMoveCents;
    final start = ownCapCents - move;
    final p = (move.abs() * 20000 + start) ~/ (2 * start);
    return move < 0 ? -p : p;
  }

  /// [ownDayChangeBp] in tenths, as Explore prints it (4.3).
  static double get ownDayChangePct =>
      ((ownDayChangeBp.abs() + 5) ~/ 10) * ownDayChangeBp.sign / 10;

  /// The header's cap move and 24h change for [handle]: [own]'s derived
  /// figures, the Figma fixture for every other trader.
  static String capChangeOf(String handle) {
    // A People trader: their cap's move over their own 24h change.
    if (PeopleMock.byHandle(handle) case final p?) {
      final capCents = (p.marketCapMillions * 1e8).round();
      final move = (capCents * p.change24 / (100 + p.change24)).round();
      return '${move < 0 ? '−' : '+'}${formatCap(move.abs())}';
    }
    if (handle != own) return capChange;
    final move = ownDayMoveCents;
    return '${move < 0 ? '−' : '+'}${formatCap(move.abs())}';
  }

  static String change24hOf(String handle) {
    // A People trader: the 24h change the People tab shows.
    if (PeopleMock.byHandle(handle) case final p?) {
      final c = p.change24;
      return signedPct(c, dp: 2);
    }
    if (handle != own) return change24h;
    final p = ownDayChangeBp;
    final a = p.abs();
    return '${p < 0 ? '−' : '+'}${a ~/ 100}.${(a % 100).toString().padLeft(2, '0')}%';
  }

  /// A trader market's chart offers the same timeframes as an asset's.
  static const intervals = TradeMock.intervals;
  static const defaultInterval = TradeMock.defaultInterval;

  // Market.

  /// The most a market's time decay reaches: what every holder pays a day
  /// on an unbacked market (TPX sandbox, proposed 2026-10-28; not in the
  /// spec yet).
  static const decayMax = 0.90;

  /// [handle]'s market: its open interest in dollars, what its own vault
  /// backs that with, the share covered, and the time decay every holder
  /// pays a day: `90% × (1 − coverage)`, 90% unbacked, 0% fully backed.
  /// Mock: a younger market has less behind it, a brand-new one nothing.
  static ({double openInterest, double backing, double coverage, double decay})
  vaultOf(String handle) {
    final t = TraderRoster.of(handle);
    final capUsd = handle == own ? ownCapCents / 100 : (t?.capM ?? 0) * 1e6;
    final days = handle == own ? (ownHasHistory ? 140 : 0) : (t?.days ?? 365);
    var h = 7;
    for (final c in handle.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    final seed = (h % 1000) / 1000;
    final openInterest = capUsd * (0.004 + seed * 0.008);
    final coverage = days == 0
        ? 0.0
        : ((days / 120).clamp(0.0, 1.0) * (0.55 + seed * 0.45)).clamp(0.0, 1.0);
    return (
      openInterest: openInterest,
      backing: openInterest * coverage,
      coverage: coverage,
      decay: decayMax * (1 - coverage),
    );
  }

  /// The market's trade count today, the last card after its backing.
  static const tradesToday = ('Trades today', '214');
}
