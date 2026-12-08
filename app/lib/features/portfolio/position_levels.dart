import '../../charting/charting.dart';
import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../notifications/position_watch.dart';
import 'orders_state.dart';
import 'portfolio_mock.dart';

/// [p] ruled on its market's chart: where it opened, its take profit and
/// stop loss when set, and where it liquidates. The colours are the
/// position panel plan's (entry `textSecondary`, take profit `long`, stop
/// loss `short`) plus liquidation in `amber`, the warnings colour, since it
/// is the price the app warns before. The liquidation is the one the
/// position sheet shows ([liquidationOf]).
List<ChartLevel> positionLevels(PortfolioPosition p) {
  final d = p.detail;
  return [
    ChartLevel(
      price: toPixels(d.entry),
      label: 'Entry',
      color: VistaColors.textSecondary,
    ),
    if (d.takeProfitSet)
      ChartLevel(
        price: toPixels(d.takeProfit),
        label: 'TP',
        color: VistaColors.long,
      ),
    if (d.stopLossSet)
      ChartLevel(
        price: toPixels(d.stopLoss),
        label: 'SL',
        color: VistaColors.short,
      ),
    ChartLevel(
      price: toPixels(liquidationOf(p)),
      label: 'Liq.',
      color: VistaColors.amber,
    ),
  ];
}

/// Your pending orders on [symbol]'s market, each at its limit price,
/// labelled with its side ("Long 2,850"). In `fees`, the colour of what is
/// open and not yet settled, so an order waiting to fill never reads as the
/// green take profit or red stop loss beside it.
List<ChartLevel> orderLevels(String symbol, List<OpenOrder> orders) => [
  for (final o in orders)
    if (o.symbol == symbol)
      ChartLevel(
        price: toPixels(o.limitPrice),
        label: o.side.label,
        color: VistaColors.fees,
      ),
];

/// What a market's chart rules for you: each position held there, then
/// each order waiting to fill there ([OrdersState.open]).
List<ChartLevel> chartLevelsOn(
  String symbol,
  List<PortfolioPosition> positions,
) => [
  for (final p in positions)
    if (p.detail.symbol == symbol) ...positionLevels(p),
  ...orderLevels(symbol, OrdersState.open.value),
];
