import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../live/market_prices.dart';
import 'portfolio_mock.dart';

/// A position you've closed: what it was, where it opened and closed, and
/// the P/L it realised. Simulated.
class ClosedTrade {
  const ClosedTrade({
    required this.title,
    required this.symbol,
    required this.side,
    required this.leverage,
    required this.entry,
    required this.exit,
    required this.pnl,
    required this.pnlPercent,
    required this.closed,
    this.coinAsset,
    this.initial,
  });

  /// From an open position, closed now at the live price.
  factory ClosedTrade.from(PortfolioPosition p) => ClosedTrade(
    title: p.title,
    symbol: p.detail.symbol,
    side: p.side,
    leverage: p.leverage,
    entry: p.detail.entry,
    exit: MarketPrices.shown(MarketPrices.of(p.detail.symbol).value),
    pnl: p.pnl,
    pnlPercent: p.pnlPercent,
    closed: 'now',
    coinAsset: p.coinAsset,
    initial: p.initial,
  );

  final String title;
  final String symbol;
  final TradeSide side;
  final int leverage;
  final Decimal entry;
  final Decimal exit;

  /// Realised, e.g. "+$90" / "−$30".
  final String pnl;
  final String pnlPercent;

  /// When it closed: "now", "2d".
  final String closed;
  final String? coinAsset;
  final String? initial;

  bool get inProfit => !pnl.startsWith('−');
  Color get pnlColor => inProfit ? VistaColors.long : VistaColors.short;
  String get tag => '${side.label.toUpperCase()} ${leverage}x';
}

/// Your closed trades, newest first. Closing a position adds one; its
/// Undo takes it back. Held in memory; seeded with a few past trades.
abstract final class TradeHistory {
  static final closed = ValueNotifier<List<ClosedTrade>>(_seed);

  static void add(ClosedTrade t) =>
      closed.value = List.unmodifiable([t, ...closed.value]);

  static void remove(ClosedTrade t) =>
      closed.value = List.unmodifiable([...closed.value]..remove(t));

  static void reset() => closed.value = _seed;

  static final _seed = List<ClosedTrade>.unmodifiable([
    ClosedTrade(
      title: 'Bitcoin',
      symbol: 'BTC',
      side: TradeSide.long,
      leverage: 3,
      entry: d('64920'),
      exit: d('66340'),
      pnl: r'+$131',
      pnlPercent: '+6.6%',
      closed: '2d',
      coinAsset: VistaAssets.coinBtcRow,
    ),
    // ETH's three, as the asset page's Activity tab draws them (Figma
    // 1070:6755).
    ClosedTrade(
      title: 'Ethereum',
      symbol: 'ETH',
      side: TradeSide.long,
      leverage: 3,
      entry: d('2640.20'),
      exit: d('2755.00'),
      pnl: r'+$65.20',
      pnlPercent: '+13.0%',
      closed: '3d',
      coinAsset: VistaAssets.coinEth,
    ),
    ClosedTrade(
      title: 'Solana',
      symbol: 'SOL',
      side: TradeSide.short,
      leverage: 5,
      entry: d('201.30'),
      exit: d('196.80'),
      pnl: r'+$56',
      pnlPercent: '+11.2%',
      closed: '5d',
      coinAsset: VistaAssets.coinSolRow,
    ),
    ClosedTrade(
      title: 'Ethereum',
      symbol: 'ETH',
      side: TradeSide.short,
      leverage: 5,
      entry: d('2910.00'),
      exit: d('2962.50'),
      pnl: r'−$27.06',
      pnlPercent: '−9.0%',
      closed: '6d',
      coinAsset: VistaAssets.coinEth,
    ),
    ClosedTrade(
      title: 'Arbitrum',
      symbol: 'ARB',
      side: TradeSide.long,
      leverage: 10,
      entry: d('1.14'),
      exit: d('1.09'),
      pnl: r'−$44',
      pnlPercent: '−43.9%',
      closed: '1w',
      coinAsset: VistaAssets.coinArbRow,
    ),
    ClosedTrade(
      title: 'Ethereum',
      symbol: 'ETH',
      side: TradeSide.long,
      leverage: 2,
      entry: d('2488.00'),
      exit: d('2702.40'),
      pnl: r'+$172.30',
      pnlPercent: '+17.2%',
      closed: '12d',
      coinAsset: VistaAssets.coinEth,
    ),
  ]);
}
