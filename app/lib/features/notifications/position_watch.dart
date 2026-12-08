import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../app_shell.dart';
import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../live/live_feed.dart';
import '../live/market_prices.dart';
import '../portfolio/portfolio_mock.dart';
import '../portfolio/position_sheet.dart';
import '../portfolio/positions_state.dart';
import '../portfolio/trade_history.dart';
import '../settings/settings_state.dart';
import 'notifications_screen.dart';

/// What a price did to an open position.
enum PositionEvent { nearLiquidation, liquidated, stopLoss, takeProfit }

/// [p]'s liquidation price: the venue's for a real position, otherwise the
/// rough one the tickets and the position sheet show ([roughLiquidation]).
Decimal liquidationOf(PortfolioPosition p) =>
    p.detail.liquidation ??
    roughLiquidation(
      p.detail.entry,
      p.leverage,
      long: p.side == TradeSide.long,
    );

/// How far [mark] has gone from [p]'s entry toward its liquidation price,
/// in percent: 0 at entry or in profit, 100 at liquidation. One number
/// means the same at 2x and at 20x. Truncated to two places, so it reads
/// 100 only once the mark is there.
Decimal toLiquidation(PortfolioPosition p, Decimal mark) {
  final entry = p.detail.entry;
  final pct = divide(
    (mark - entry) * Decimal.fromInt(100),
    liquidationOf(p) - entry,
    scale: 2,
    truncate: true,
  );
  return pct == null || pct < Decimal.zero ? Decimal.zero : pct;
}

/// The exit [mark] reaches on [p], if any: liquidation first (a stop past
/// it never gets the chance), then its stop-loss, then its take-profit.
PositionEvent? exitAt(PortfolioPosition p, Decimal mark) {
  final d = p.detail;
  final long = p.side == TradeSide.long;
  if (toLiquidation(p, mark) >= Decimal.fromInt(100)) {
    return PositionEvent.liquidated;
  }
  if (d.stopLossSet && (long ? mark <= d.stopLoss : mark >= d.stopLoss)) {
    return PositionEvent.stopLoss;
  }
  if (d.takeProfitSet && (long ? mark >= d.takeProfit : mark <= d.takeProfit)) {
    return PositionEvent.takeProfit;
  }
  return null;
}

/// Watches the demo's open positions against their markets' prices: a
/// stop-loss, take-profit or liquidation closes the position (as Close
/// does) and leaves a Positions note; getting close to liquidation leaves
/// a warning, once, at the share Settings asks for
/// ([SettingsState.liquidationWarning]). Liquidated is always noted; the
/// rest only with the Positions switch on.
///
/// Demo only: a real portfolio's exits happen on the venue and its notes
/// come from the Gateway. Simulated, nothing is sent.
abstract final class PositionWatch {
  /// Positions warned about, until they move back under the warning less
  /// [rearmGap] points.
  static final _warned = <String>{};
  static const rearmGap = 15;

  static final _listening = <String, VoidCallback>{};

  static void start() {
    Scenario.positions.addListener(_follow);
    _follow();
  }

  /// One price listener per market with an open position.
  static void _follow() {
    final symbols = {for (final p in Scenario.positions.value) p.detail.symbol};
    for (final s in [..._listening.keys]) {
      if (!symbols.contains(s)) {
        MarketPrices.of(s).removeListener(_listening.remove(s)!);
      }
    }
    for (final s in symbols) {
      if (_listening.containsKey(s)) continue;
      void listener() => check(s);
      _listening[s] = listener;
      MarketPrices.of(s).addListener(listener);
    }
  }

  /// Checks every open position on [symbol] at [mark] (its live price
  /// unless given).
  static void check(String symbol, {Decimal? mark}) {
    final price = mark ?? MarketPrices.now(symbol);
    for (final p in [...Scenario.positions.value]) {
      if (p.detail.symbol == symbol) _check(p, price);
    }
  }

  static void _check(PortfolioPosition p, Decimal mark) {
    if (exitAt(p, mark) case final exit?) {
      _close(p, mark, exit);
      return;
    }
    final warnAt = SettingsState.liquidationWarning.value;
    if (warnAt == null) return;
    final progress = toLiquidation(p, mark);
    if (progress >= Decimal.fromInt(warnAt)) {
      if (_warned.add(p.id)) {
        _note(p, PositionEvent.nearLiquidation, mark, warnAt: warnAt);
      }
    } else if (progress < Decimal.fromInt(warnAt - rearmGap)) {
      _warned.remove(p.id);
    }
  }

  /// Closes [p] at its exit: it leaves Portfolio for History with the P/L
  /// the exit realises.
  static void _close(PortfolioPosition p, Decimal mark, PositionEvent exit) {
    final d = p.detail;
    final at = switch (exit) {
      PositionEvent.liquidated => liquidationOf(p),
      PositionEvent.stopLoss => d.stopLoss,
      _ => d.takeProfit,
    };
    final pnl = exit == PositionEvent.liquidated
        ? -p.marginCents
        : pnlCents(p, at);
    PositionsState.remove(p);
    _warned.remove(p.id);
    TradeHistory.add(
      ClosedTrade(
        title: p.title,
        symbol: d.symbol,
        side: p.side,
        leverage: p.leverage,
        entry: d.entry,
        exit: at,
        pnl: _signed(pnl),
        pnlPercent: _percent(pnl, p.marginCents),
        closed: 'now',
        coinAsset: p.coinAsset,
        initial: p.initial,
      ),
    );
    _note(p, exit, at, pnl: pnl);
  }

  /// What [p] makes or loses closing at [exit], in int cents: exact, then
  /// rounded once, half away from zero.
  static int pnlCents(PortfolioPosition p, Decimal exit) {
    final entry = p.detail.entry;
    final cents = divide(
      Decimal.fromInt(p.notionalCents) * (exit - entry),
      entry,
      scale: 0,
    );
    if (cents == null) return 0;
    final sign = p.side == TradeSide.long ? 1 : -1;
    return cents.toBigInt().toInt() * sign;
  }

  static String _signed(int cents) =>
      '${cents < 0 ? '−' : '+'}${formatCents(cents.abs())}';

  static String _percent(int cents, int marginCents) {
    final pct = divide(
      Decimal.fromInt(cents * 100),
      Decimal.fromInt(marginCents),
      scale: 1,
    );
    if (pct == null) return '0.0%';
    return signedPctOf(pct);
  }

  static void _note(
    PortfolioPosition p,
    PositionEvent event,
    Decimal price, {
    int? pnl,
    int? warnAt,
  }) {
    final positionsOn = SettingsState.notify.value['positions'] ?? true;
    if (!positionsOn && event != PositionEvent.liquidated) return;
    final d = p.detail;
    final name = '${d.symbol} ${p.leverage}x ${p.side.label.toLowerCase()}';
    final at = MarketPrices.formatDecimal(price);
    Notifications.add(switch (event) {
      PositionEvent.nearLiquidation => Note(
        kind: NoteKind.positions,
        lead: 'Your $name is $warnAt% of the way to liquidation',
        rest: '',
        detail:
            'mark $at   liquidation '
            '${MarketPrices.formatDecimal(liquidationOf(p))}',
        detailColor: VistaColors.short,
        age: 'now',
        open: null,
        show: (context) {
          // Still open: its sheet. Closed since: Wallet.
          if (Scenario.positions.value.contains(p)) {
            showPositionSheet(context, p);
          } else {
            _toWallet(context);
          }
        },
      ),
      _ => Note(
        kind: NoteKind.positions,
        lead: switch (event) {
          PositionEvent.liquidated => 'Your $name was liquidated',
          PositionEvent.stopLoss => 'Stop loss closed your $name',
          _ => 'Take-profit closed your $name',
        },
        rest: '   at $at',
        detail: _signed(pnl ?? 0),
        detailColor: (pnl ?? 0) < 0 ? VistaColors.short : VistaColors.long,
        age: 'now',
        open: null,
        show: _toWallet,
      ),
    });
  }

  /// Wallet, where History lists the closed position.
  static void _toWallet(BuildContext context) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    AppShell.tab.value = AppShell.portfolio;
  }

  @visibleForTesting
  static void reset() {
    Scenario.positions.removeListener(_follow);
    for (final MapEntry(key: s, value: l) in _listening.entries) {
      MarketPrices.of(s).removeListener(l);
    }
    _listening.clear();
    _warned.clear();
  }
}
