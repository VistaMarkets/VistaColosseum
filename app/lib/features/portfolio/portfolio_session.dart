import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

import '../../api/repositories.dart';
import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../live/live_feed.dart';
import '../live/market_prices.dart';
import '../markets/markets_mock.dart';
import 'portfolio_mock.dart';
import 'portfolio_repository.dart';

/// Live mode's portfolio (`API_STAGED=portfolio`): equity, open positions
/// and open orders from the Gateway, polled every [interval].
///
/// Positions and orders are written into the same store the Portfolio tab
/// already reads (`Scenario.positions`, `Scenario.openOrders`), mapped to
/// its shapes. While this is live, every money-moving action stays off:
/// paper orders are refused (`Scenario.problem`), and positions and orders
/// are view-only, so nothing simulated is mixed into a real portfolio.
abstract final class PortfolioSession {
  /// The last summary; null in the demo and until the first one arrives.
  static final summary = ValueNotifier<PortfolioSummary?>(null);

  /// Equity in dollars, for the Wallet's live number; follows [summary].
  static final equity = ValueNotifier<Decimal>(Decimal.zero);

  /// Why the last poll failed, or null.
  static final problem = ValueNotifier<Object?>(null);

  static Timer? _timer;

  static bool get live => Repositories.portfolioLive;

  static void start({Duration interval = const Duration(seconds: 5)}) {
    if (!live) return;
    unawaited(refresh());
    _timer ??= Timer.periodic(interval, (_) => refresh());
  }

  /// One poll. A failure keeps what is on screen and records why.
  static Future<void> refresh() async {
    final repo = Repositories.portfolio;
    try {
      final (s, positions, orders) = await (
        repo.summary(),
        repo.positions(),
        repo.orders(),
      ).wait;
      summary.value = s;
      equity.value = s.equityUsd.value;
      Scenario.positions.value = List.unmodifiable([
        for (final p in positions) positionOf(p),
      ]);
      Scenario.openOrders.value = List.unmodifiable([
        for (final o in orders.items) ?orderOf(o),
      ]);
      problem.value = null;
    } on ParallelWaitError catch (e) {
      // The three reads run together; report the first that failed.
      final (a, b, c) = e.errors as (AsyncError?, AsyncError?, AsyncError?);
      _failed((a ?? b ?? c)?.error ?? e);
    } catch (e) {
      _failed(e);
    }
  }

  static void _failed(Object e) {
    problem.value = e;
    debugPrint('PortfolioSession: $e');
  }

  /// The balance the top bar and Wallet show: equity in live mode, the
  /// demo's paper cash otherwise (until the first summary arrives too).
  static int get balanceCents {
    final s = summary.value;
    return s == null ? Scenario.cashCents.value : centsOf(s.equityUsd.value);
  }

  /// Stops polling while the app is off screen (AppActivity); [start]
  /// refreshes and resumes. Keeps what's loaded.
  static void pause() {
    _timer?.cancel();
    _timer = null;
  }

  @visibleForTesting
  static void reset() {
    _timer?.cancel();
    _timer = null;
    summary.value = null;
    problem.value = null;
  }
}

/// The asset's row icon when the app has art for it.
String? _icon(String symbol) {
  for (final m in MarketsMock.assets) {
    if (m.id == symbol) return m.rowIcon;
  }
  return null;
}

/// "+$90" / "−$30.00": a signed dollar figure, rounded once as a Decimal.
String _signedUsd(Decimal v, {int decimals = 0}) =>
    '${v < Decimal.zero ? '−' : '+'}'
    '${formatUsd(toPixels(v.abs(), scale: decimals), decimals: decimals)}';

/// "20h ago", "2d ago", "just now".
String _ago(DateTime at) {
  final d = DateTime.now().difference(at);
  if (d.inDays > 0) return '${d.inDays}d ago';
  if (d.inHours > 0) return '${d.inHours}h ago';
  if (d.inMinutes > 0) return '${d.inMinutes}m ago';
  return 'just now';
}

/// A Gateway position in the Wallet's shape. The mark also feeds the
/// asset's shared live price, so the row and every other screen agree.
@visibleForTesting
PortfolioPosition positionOf(LivePosition p) {
  // Money is cents or text from here; the prices go to the sheet's chart and
  // steppers, which only draw and compare them.
  final entry = p.entryPrice.value;
  final mark = p.markPrice.value;
  final pnl = p.unrealizedPnlUsd.value;
  final pct = p.unrealizedPnlPct.value;
  final notional = p.notionalUsd.value;
  final icon = _icon(p.symbol);
  if (MarketPrices.assets.contains(p.symbol)) {
    LiveFeed.set(MarketPrices.feedKey(p.symbol), mark);
  }
  return PortfolioPosition(
    id: p.positionId,
    title: p.name,
    side: p.long ? TradeSide.long : TradeSide.short,
    leverage: p.leverage.value.round().toBigInt().toInt(),
    coinAsset: icon ?? VistaAssets.coinPlaceholder,
    initial: icon == null && p.symbol.isNotEmpty ? p.symbol[0] : null,
    sparkAsset: VistaAssets.spark24UpA,
    pnl: _signedUsd(pnl),
    pnlPercent: signedPctOf(pct),
    notionalCents: centsOf(notional),
    marginCents: centsOf(p.marginUsd.value),
    detail: PositionDetail(
      avatar: icon,
      opened: _ago(p.openedAt),
      pnl: _signedUsd(pnl, decimals: 2),
      size: '${formatUsd(toPixels(notional, scale: 0))} position',
      symbol: p.symbol,
      price: mark,
      entry: entry,
      // Unset exits sit at the entry for the chart's scale; the sheet
      // says "Not set" rather than drawing a level that isn't there.
      takeProfit: p.takeProfitPrice?.value ?? entry,
      stopLoss: p.stopLossPrice?.value ?? entry,
      takeProfitSet: p.takeProfitPrice != null,
      stopLossSet: p.stopLossPrice != null,
      liquidation: p.liquidationPrice.value,
      decimals: MarketPrices.decimalsOf(entry, compact: true),
    ),
  );
}

/// A Gateway order in Open orders' shape, or null for one the list does
/// not show (a market order, or a limit without a price).
@visibleForTesting
OpenOrder? orderOf(LiveOrder o) {
  final limit = o.limitPrice?.value;
  if (o.orderType != 'LIMIT' || limit == null) return null;
  final quantity = o.quantity.value;
  final text = o.quantity.text;
  final dot = text.indexOf('.');
  return OpenOrder(
    id: o.orderId,
    asset: MarketsMock.assetNames[o.assetId] ?? o.assetId,
    symbol: o.assetId,
    coinAsset: _icon(o.assetId) ?? VistaAssets.coinPlaceholder,
    side: o.buy ? TradeSide.long : TradeSide.short,
    leverage: o.leverage.value.round().toBigInt().toInt(),
    limitPrice: limit,
    quantity: quantity,
    filled: o.filled,
    decimals: MarketPrices.decimalsOf(limit, compact: true),
    quantityDecimals: dot < 0 ? 0 : text.length - dot - 1,
    takeProfit: o.takeProfitPrice?.value,
    stopLoss: o.stopLossPrice?.value,
    reduceOnly: o.reduceOnly,
  );
}
