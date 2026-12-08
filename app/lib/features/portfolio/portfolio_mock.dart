import 'package:decimal/decimal.dart';
import 'package:flutter/painting.dart';

import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../live/market_prices.dart';

/// One open position. Demo data only; nothing here is a real balance.
class PortfolioPosition {
  const PortfolioPosition({
    required this.id,
    required this.title,
    required this.side,
    required this.leverage,
    required this.sparkAsset,
    required this.pnl,
    required this.pnlPercent,
    required this.detail,
    required this.notionalCents,
    required this.marginCents,
    this.coinAsset,
    this.initial,
    this.fundingCents,
  });

  /// The order's action id for a fill; a fixed id for a seed position.
  final String id;
  final String title;
  final TradeSide side;
  final int leverage;
  final String sparkAsset;
  final String pnl;
  final String pnlPercent;

  /// Asset positions show a coin; trader (TPX) positions show an initial.
  final String? coinAsset;
  final String? initial;

  /// Sheet content. Only Ethereum's is designed (Figma 104:110); Solana's
  /// and 0xreal's are placeholders consistent with their rows.
  final PositionDetail detail;

  /// Size and the margin it holds, in cents, as filled (never recomputed).
  final int notionalCents;
  final int marginCents;

  /// Funding this position has paid (negative) or received (positive)
  /// since it opened, in cents: the Activity tab's Funding box (Figma
  /// 1070:6755). Null when the venue doesn't report it, and the box is
  /// left out rather than estimated.
  final int? fundingCents;

  bool get inProfit => !pnl.startsWith('−');
  Color get pnlColor => inProfit ? VistaColors.long : VistaColors.short;
  String get tag => '${side.label.toUpperCase()} ${leverage}x';
}

/// What the position sheet shows for a position (Figma 104:110). Prices are
/// exact Decimals (#4), so the take-profit / stop-loss steppers move them
/// without drift and every P/L on them is exact.
class PositionDetail {
  const PositionDetail({
    required this.avatar,
    required this.opened,
    required this.pnl,
    required this.size,
    required this.symbol,
    required this.price,
    required this.entry,
    required this.takeProfit,
    required this.stopLoss,
    this.decimals = 0,
    this.takeProfitSet = true,
    this.stopLossSet = true,
    this.liquidation,
  });

  /// False when the position has no such exit (a real position may have
  /// none); the sheet then says "Not set" and [takeProfit] / [stopLoss]
  /// only anchor the chart's scale at the entry.
  final bool takeProfitSet;
  final bool stopLossSet;

  /// The venue-reported liquidation price, for real positions; null makes
  /// the sheet estimate it as the tickets do.
  final Decimal? liquidation;

  /// Leading mark: an asset icon, or null for a trader initial.
  final String? avatar;
  final String opened;
  final String pnl;
  final String size;
  final String symbol;
  final Decimal price;
  final Decimal entry;
  final Decimal takeProfit;
  final Decimal stopLoss;
  final int decimals;
}

/// Mock content from the Figma frame (174:110). Simulated.
abstract final class PortfolioMock {
  static const handle = 'maya.eth';

  /// The user's cash, the Scenario seed: $12,480 in cents.
  static const cashCents = 1248000;

  /// The demo's second identity (VC-DEM-004): a copier with its own paper
  /// cash and no positions, orders or receipts.
  static const copierHandle = 'sam.sol';
  static const copierCashCents = 100000;
  static const change24h = r'+$91 (0.73%)';

  /// The user's own market (their TPX symbol). Its cap is
  /// `Scenario.ownCapCents`.
  static const marketSymbol = 'MAYA';

  /// As Figma prints them (done 103:1984).
  static const spans = ['1H', '4H', '1D', '1W', '1M', 'ALL'];

  static const defaultSpan = 2; // 1D

  static final positions = [
    PortfolioPosition(
      id: 'p-eth',
      title: 'Ethereum',
      notionalCents: 400000,
      marginCents: 80000,
      // ETH's funding is −0.004%: shorts pay longs, two periods since
      // 20h ago on $4,000.
      fundingCents: 32,
      side: TradeSide.long,
      leverage: 5,
      coinAsset: VistaAssets.coinEth,
      sparkAsset: VistaAssets.sparkEth,
      pnl: r'+$90',
      pnlPercent: '+11.3%',
      detail: PositionDetail(
        avatar: VistaAssets.positionAvatarEth,
        opened: '20h ago',
        pnl: r'+$90.00',
        size: r'$4,000 position',
        symbol: 'ETH',
        price: d('2968.40'),
        entry: d('2902.70'),
        takeProfit: d('2989.50'),
        stopLoss: d('2844.80'),
      ),
    ),
    PortfolioPosition(
      id: 'p-sol',
      title: 'Solana',
      notionalCents: 50000,
      marginCents: 5000,
      // SOL's funding is +0.012%: longs pay shorts, six periods since
      // 2d ago on $500.
      fundingCents: 36,
      side: TradeSide.short,
      leverage: 10,
      coinAsset: VistaAssets.coinSolPortfolio,
      sparkAsset: VistaAssets.sparkSol,
      pnl: r'−$30',
      pnlPercent: '−6.0%',
      detail: PositionDetail(
        avatar: VistaAssets.coinSolSmall,
        opened: '2d ago',
        pnl: r'−$30.00',
        size: r'$500 position',
        symbol: 'SOL',
        price: d('214.90'),
        entry: d('213.62'),
        takeProfit: d('210.77'),
        stopLoss: d('217.90'),
        decimals: 2,
      ),
    ),
    PortfolioPosition(
      id: 'p-0xreal',
      title: '0xreal',
      notionalCents: 6750,
      marginCents: 6750,
      // A trader market's holding cost, 0.47% a day, for five days.
      fundingCents: -159,
      side: TradeSide.long,
      leverage: 1,
      initial: '0',
      sparkAsset: VistaAssets.spark0xreal,
      pnl: r'+$2.16',
      pnlPercent: '+3.2%',
      detail: PositionDetail(
        avatar: null,
        opened: '5d ago',
        pnl: r'+$2.16',
        size: r'$67.50 position',
        symbol: '0xreal',
        price: d('0.3820'),
        entry: d('0.3702'),
        // No exits: many real positions have none, so the demo shows the
        // sheet without its Exits section too (owner, 2026-11-29).
        takeProfit: d('0.4000'),
        stopLoss: d('0.3500'),
        takeProfitSet: false,
        stopLossSet: false,
        decimals: 4,
      ),
    ),
  ];
}

/// A resting limit order (market orders fill at once, so only limits sit
/// open). Fields follow the backend's `Order` (request + status); its
/// prices and sizes are exact Decimals (#4). Demo data only.
class OpenOrder {
  const OpenOrder({
    required this.id,
    required this.asset,
    required this.symbol,
    required this.coinAsset,
    required this.side,
    required this.leverage,
    required this.limitPrice,
    required this.quantity,
    required this.filled,
    this.decimals = 2,
    this.quantityDecimals = 2,
    this.takeProfit,
    this.stopLoss,
    this.reduceOnly = false,
    this.addTo,
  });

  final String id;
  final String asset;
  final String symbol;
  final String coinAsset;
  final TradeSide side;
  final int leverage;
  final Decimal limitPrice;

  /// The market's live price, for how far the limit is from filling.
  Decimal get markPrice => MarketPrices.shown(MarketPrices.now(symbol));

  /// Order size and how much of it has filled, in asset units.
  final Decimal quantity;
  final Decimal filled;
  final int decimals;
  final int quantityDecimals;
  final Decimal? takeProfit;
  final Decimal? stopLoss;
  final bool reduceOnly;

  /// The open position, by id, this order adds to when it fills: from the
  /// position sheet's Add to position.
  final String? addTo;

  String get tag => '${side.label.toUpperCase()} ${leverage}x';
  bool get partlyFilled => filled > Decimal.zero;

  /// Order value at the limit price, exactly.
  Decimal get notional => limitPrice * quantity;

  /// How far the mark must move to reach the limit, in percent of the mark,
  /// at the one place shown; null without a mark.
  Decimal? get distancePct => divide(
    (limitPrice - markPrice).abs() * Decimal.fromInt(100),
    markPrice,
    scale: 1,
  );
  bool get limitBelowMark => limitPrice < markPrice;
}

/// Open orders for the Portfolio "Open orders" tab. Marks match the
/// market prices every other screen shows. Simulated.
abstract final class OpenOrdersMock {
  static final orders = [
    OpenOrder(
      id: 'o-eth-1',
      asset: 'Ethereum',
      symbol: 'ETH',
      coinAsset: VistaAssets.coinEthRow,
      side: TradeSide.long,
      leverage: 5,
      limitPrice: d('2850'),
      quantity: d('0.75'),
      filled: d('0'),
      takeProfit: d('3060'),
      stopLoss: d('2790'),
    ),
    OpenOrder(
      id: 'o-sol-1',
      asset: 'Solana',
      symbol: 'SOL',
      coinAsset: VistaAssets.coinSolRow,
      side: TradeSide.short,
      leverage: 10,
      limitPrice: d('222.50'),
      quantity: d('4.5'),
      filled: d('1.2'),
      quantityDecimals: 1,
      takeProfit: d('205'),
    ),
    // Reduce-only: trims the ETH long above the market, never adds to it.
    OpenOrder(
      id: 'o-eth-2',
      asset: 'Ethereum',
      symbol: 'ETH',
      coinAsset: VistaAssets.coinEthRow,
      side: TradeSide.short,
      leverage: 5,
      limitPrice: d('3080'),
      quantity: d('0.4'),
      filled: d('0'),
      reduceOnly: true,
    ),
  ];
}
