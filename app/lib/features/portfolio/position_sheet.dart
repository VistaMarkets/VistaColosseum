import 'portfolio_session.dart';

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../live/live_feed.dart';
import '../live/market_prices.dart';
import '../notifications/position_watch.dart';
import '../../scenario/scenario.dart';
import '../market/trader_market_screen.dart';
import '../trade/asset_trade_screen.dart';
import '../trade/order_receipt.dart';
import '../trade/order_ticket.dart' show showKeypadOrderTicket;
import '../trade/trade_mock.dart';
import 'portfolio_mock.dart';
import 'positions_state.dart';
import 'trade_history.dart';

/// Slides the position sheet up from the bottom (Figma done 248:3362).
/// [fromMarket] when it opens on that market's own page (the Activity
/// card, Manage position): the header then doesn't link back to it.
Future<void> showPositionSheet(
  BuildContext context,
  PortfolioPosition p, {
  bool fromMarket = false,
}) {
  return showVistaSheet<void>(
    context,
    color: VistaColors.background,
    builder: (_) => PositionSheet(position: p, fromMarket: fromMarket),
  );
}

/// One open position: header, P/L and return, its figures on a receipt,
/// the exits it has with − / +, how much to close, and Close, which asks
/// first (Figma done 662:5525). An exit it doesn't have has no cell.
class PositionSheet extends StatefulWidget {
  const PositionSheet({
    super.key,
    required this.position,
    this.fromMarket = false,
  });

  final PortfolioPosition position;

  /// Opened on this market's own page, so the header isn't a link to it.
  final bool fromMarket;

  @override
  State<PositionSheet> createState() => _PositionSheetState();
}

class _PositionSheetState extends State<PositionSheet> {
  /// The position as the store has it now, so an add made from this sheet
  /// shows here on the way back; the one it opened with once it's gone.
  PortfolioPosition get _position {
    for (final p in Scenario.positions.value) {
      if (p.id == widget.position.id) return p;
    }
    return widget.position;
  }

  void _changed() => setState(() {});

  @override
  void initState() {
    super.initState();
    Scenario.positions.addListener(_changed);
  }

  @override
  void dispose() {
    Scenario.positions.removeListener(_changed);
    super.dispose();
  }

  Decimal get _tp => _position.detail.takeProfit;
  Decimal get _sl => _position.detail.stopLoss;

  /// Whether each exit is set: a position can have neither.
  bool get _tpOn => _d.takeProfitSet;
  bool get _slOn => _d.stopLossSet;

  PositionDetail get _d => _position.detail;
  bool get _long => _position.side == TradeSide.long;

  /// A real position (live portfolio): no Close. Its exits and
  /// close happen on the venue, not in the demo.
  bool get _readOnly => PortfolioSession.live;

  /// The venue's liquidation price for a real position; otherwise the rough
  /// one the order tickets show.
  Decimal get _liquidation => liquidationOf(_position);

  String _usd(Decimal v) => formatUsdDecimal(v, decimals: _d.decimals);

  /// A price on the figures block: cents at least, more where the market
  /// prices finer ([PositionDetail.decimals] is the exits' rounding, 0 for
  /// ETH's "$2,990", 4 for a $0.38 trader market).
  String _price(Decimal v) =>
      formatUsdDecimal(v, decimals: _d.decimals < 2 ? 2 : _d.decimals);

  /// The share to close: Figma's 25% / 50% / 75% / All, All to start.
  double _closeShare = 1;
  static const _shares = [0.25, 0.5, 0.75, 1.0];

  /// The position's size in units, at entry.
  Decimal get _units =>
      divide(
        Decimal.fromInt(_position.notionalCents).shift(-2),
        _d.entry,
        scale: 8,
      ) ??
      Decimal.zero;

  /// The P/L the sheet shows, as a figure: the header's, so the button and
  /// the confirm never disagree with it.
  Decimal get _pnlNow {
    final t = _d.pnl;
    final v =
        Decimal.tryParse(t.replaceAll(RegExp(r'[^0-9.]'), '')) ?? Decimal.zero;
    return t.startsWith('−') || t.startsWith('-') ? -v : v;
  }

  /// What closing [share] of it realises, rounded once to the cent.
  Decimal _pnl(double share, Decimal mark) => share == 1
      ? _pnlNow
      : (_pnlNow * quantize(share, scale: 2)).round(scale: 2);

  /// "+$90.00" / "−$12.40".
  static String _signed(Decimal v) =>
      '${v >= Decimal.zero ? '+' : '−'}${formatUsdDecimal(v.abs(), decimals: 2)}';

  /// Asset and side. Away from the market's page it is a link there, a
  /// Raised card with a chevron at its end so it reads as the way to the
  /// market, since the sheet only manages what you hold: adding to it,
  /// the other side, the book and the callers are on the market's page.
  Widget _header(PortfolioPosition p) {
    final row = Row(
      children: [
        _d.avatar != null
            ? VistaIcon(_d.avatar!, size: 36)
            : SizedBox.square(
                dimension: 36,
                child: FittedBox(child: VistaListRow.initial(p.initial ?? '?')),
              ),
        const SizedBox(width: VistaSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.title, style: VistaType.headline),
              Text(
                '${p.side.label} ${p.leverage}x    opened ${_d.opened}',
                style: VistaType.bodyDense.copyWith(
                  fontWeight: FontWeight.w500,
                  color: VistaColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        if (!widget.fromMarket) ...[
          const SizedBox(width: VistaSpace.md),
          Text(
            '›',
            style: VistaType.headline.copyWith(color: VistaColors.textPrimary),
          ),
        ],
      ],
    );
    if (widget.fromMarket) return row;
    return Semantics(
      button: true,
      label: 'Open ${p.title} market',
      excludeSemantics: true,
      child: VistaPressable(
        onTap: () => _openMarket(p),
        child: Container(
          constraints: const BoxConstraints(minHeight: VistaSize.tapTarget),
          padding: const EdgeInsets.fromLTRB(
            VistaSpace.xl,
            VistaSpace.lg,
            VistaSpace.gutter,
            VistaSpace.lg,
          ),
          decoration: BoxDecoration(
            color: VistaColors.surfaceRaised,
            borderRadius: BorderRadius.circular(VistaRadius.card),
          ),
          child: row,
        ),
      ),
    );
  }

  /// Closes the sheet and opens the market: the asset's trade page, or a
  /// trader's market (demo positions only; a live position is an asset).
  void _openMarket(PortfolioPosition p) {
    final navigator = Navigator.of(context);
    final symbol = _d.symbol;
    navigator.pop();
    navigator.push(
      PortfolioSession.live || Scenario.tradable(symbol)
          ? AssetTradeScreen.route(symbol)
          : TraderMarketScreen.route(symbol),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _position;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final maxH = MediaQuery.sizeOf(context).height * 0.92;
    final unitsText = '${_units.toStringAsFixed(4)} ${_d.symbol}';
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          VistaSpace.gutter,
          10,
          VistaSpace.gutter,
          bottomInset > 0 ? bottomInset : 34,
        ),
        // Figma done 248:3362 "Position sheet".
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Center(child: VistaDragHandle(color: VistaColors.line)),
            const SizedBox(height: VistaSpace.xxl),
            _header(p),
            const SizedBox(height: 14),
            // The P/L, and the return beside it.
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: VistaSpace.md,
              children: [
                Text(
                  _d.pnl,
                  style: VistaType.figures(VistaType.heroDense)
                      .copyWith(color: p.pnlColor),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: p.pnlPercent,
                          style: TextStyle(color: p.pnlColor),
                        ),
                        const TextSpan(
                          text: ' since entry',
                          style: TextStyle(color: VistaColors.textSecondary),
                        ),
                      ],
                    ),
                    style: VistaType.figures(VistaType.bodyDense),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            // The figures in the app's own type: a grey label, the value
            // in the number face, a hairline between rows (owner,
            // 2026-11-29; Figma 248:3362 drew them on mono receipt
            // leaders, which read as a different app inside this sheet).
            // On the sheet itself, no card behind them (owner, 2026-11-29).
            ValueListenableBuilder(
              valueListenable: MarketPrices.of(_d.symbol),
              builder: (context, mark, _) {
                const rule = ColoredBox(
                  color: VistaColors.leader,
                  child: SizedBox(height: 1),
                );
                final exits = [
                  // A 1x long, paid in full, can't be liquidated: no cell
                  // rather than an estimate a hair above zero that read
                  // "$0.00" (only the venue's own figure is kept).
                  if (p.detail.liquidation != null ||
                      !(p.leverage <= 1 && _long))
                    _FactCell('Liquidation price', _price(_liquidation)),
                  // Both exits in one cell, each figure under its name.
                  if (_tpOn || _slOn)
                    _FactCell(
                      [
                        if (_tpOn) 'Take profit',
                        if (_slOn) 'Stop loss',
                      ].join(' / '),
                      [if (_tpOn) _usd(_tp), if (_slOn) _usd(_sl)].join(' / '),
                    ),
                ];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Two by two, label over figure, to save the sheet's
                    // height (owner, 2026-12-06).
                    _FactCells([
                      _FactCell(
                        'Size',
                        '${formatCents(p.notionalCents).replaceAll('.00', '')} / $unitsText',
                      ),
                      _FactCell('Margin', formatCents(p.marginCents)),
                    ]),
                    rule,
                    // Prices at the market's own decimals: a $0.38 trader
                    // market read "$0.38" for both mark and entry at 2.
                    _FactCells([
                      _FactCell('Mark price', _price(mark)),
                      _FactCell('Entry price', _price(_d.entry)),
                    ]),
                    // The last row: Liquidation, then the exits it has
                    // beside it as one figure, 'Take profit / Stop loss'
                    // (owner, 2026-12-06: no EXITS section, no steppers).
                    if (exits.isNotEmpty) ...[rule, _FactCells(exits)],
                  ],
                );
              },
            ),
            const SizedBox(height: VistaSpace.lg),
            const VistaHairline(),
            if (_readOnly) ...[
              const SizedBox(height: VistaSpace.section),
              Text(
                'A real position: view only in the demo',
                textAlign: TextAlign.center,
                style: VistaType.bodyRegular.copyWith(
                  color: VistaColors.textMuted,
                ),
              ),
            ] else ...[
              const SizedBox(height: VistaSpace.gutter),
              // CLOSE, and across from it the way to more of the same
              // position: a compact pill, so the sheet's one big button is
              // Close (owner, 2026-12-06). The order ticket at its market,
              // side and leverage, merged into it on a fill.
              Row(
                children: [
                  Expanded(child: Text('CLOSE', style: VistaType.capsLabel)),
                  VistaPillButton(
                    label: '+ Add to position',
                    compact: true,
                    onPressed: () => showKeypadOrderTicket(
                      context,
                      symbol: _d.symbol,
                      side: _position.side,
                      addingTo: _position,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: VistaSpace.md),
              Row(
                children: [
                  for (final (i, f) in _shares.indexed) ...[
                    if (i > 0) const SizedBox(width: 9),
                    Expanded(child: _shareChip(f)),
                  ],
                ],
              ),
              const SizedBox(height: 20),
              ValueListenableBuilder(
                valueListenable: MarketPrices.of(_d.symbol),
                builder: (context, mark, _) {
                  final what = _closeShare == 1
                      ? 'Close all'
                      : 'Close ${(_closeShare * 100).round()}%';
                  final label = '$what / ${_signed(_pnl(_closeShare, mark))}';
                  return Semantics(
                    button: true,
                    label: 'Close position',
                    excludeSemantics: true,
                    child: VistaPressable(
                      heavy: true,
                      onTap: _confirmClose,
                      child: AnimatedContainer(
                        duration: VistaMotion.state,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: VistaColors.short,
                          borderRadius: BorderRadius.circular(VistaRadius.pill),
                        ),
                        child: AnimatedSwitcher(
                          duration: VistaMotion.state,
                          child: Text(
                            label,
                            key: ValueKey(label),
                            // The page's ink on a saturated fill, as on
                            // every other one (DESIGN_LANGUAGE: onAccent).
                            style: VistaType.headline.copyWith(
                              color: VistaColors.onAccent,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// One of 25% / 50% / 75% / All: 44 tall, Paper when picked.
  Widget _shareChip(double f) {
    final on = f == _closeShare;
    final label = f == 1 ? 'All' : '${(f * 100).round()}%';
    return Semantics(
      button: true,
      selected: on,
      label: 'Close $label',
      excludeSemantics: true,
      child: VistaPressable(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _closeShare = f);
        },
        child: AnimatedContainer(
          duration: VistaMotion.state,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? VistaColors.textPrimary : VistaColors.surface,
            borderRadius: BorderRadius.circular(VistaRadius.pill),
          ),
          child: Text(
            label,
            style: VistaType.headline.copyWith(
              color: on ? VistaColors.ink : VistaColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }

  /// Figma done 662:5525: the close, what it realises and returns, before
  /// anything happens.
  Future<void> _confirmClose() async {
    final share = _closeShare;
    final mark = MarketPrices.now(_d.symbol);
    final p = _position;
    final units = _units * quantize(share, scale: 2);
    final notionalCents = (p.notionalCents * share).round();
    final fee = Decimal.fromInt(
      centsOf(units * mark) * TradeMock.takerFeeBps ~/ 10000,
    ).shift(-2);
    final margin = Decimal.fromInt((p.marginCents * share).round()).shift(-2);
    final pnl = _pnl(share, mark);
    final closing =
        '${share == 1 ? 'All' : '${(share * 100).round()}%'} / '
        '${formatCents(notionalCents).replaceAll('.00', '')} / '
        '${units.toStringAsFixed(4)} ${_d.symbol}';
    final back = formatUsdDecimal(margin + pnl - fee, decimals: 2);
    final ok = await showVistaSheet<bool>(
      context,
      color: VistaColors.surface,
      builder: (sheet) => _CloseConfirm(
        title: '${p.title} / ${p.side.label} ${p.leverage}x',
        closing: closing,
        exit: '~${formatUsdDecimal(mark, decimals: 2)} market',
        pnl: _signed(pnl),
        pnlColor: pnl >= Decimal.zero ? VistaColors.long : VistaColors.short,
        fee: formatUsdDecimal(fee, decimals: 2),
        back: back,
      ),
    );
    if (!mounted) return;
    // Cancel backs out of the close altogether: the position sheet goes
    // with it (owner, 2026-12-03). A swipe or a tap outside only puts the
    // confirm away, back to the sheet.
    if (ok == false) {
      Navigator.of(context).pop();
      return;
    }
    if (ok != true) return;
    final receipt = _ClosedReceipt(
      share: share,
      mark: mark,
      closing: closing,
      pnl: pnl,
      fee: formatUsdDecimal(fee, decimals: 2),
      back: back,
    );
    if (share == 1) return _close(receipt);
    _closePart(units, mark, receipt);
  }

  /// Closes [units] of the position at [mark]: a reduce-only market order
  /// the other way, which shrinks it in the store. Simulated.
  void _closePart(Decimal units, Decimal mark, _ClosedReceipt receipt) {
    final p = _position;
    final messenger = ScaffoldMessenger.of(context);
    HapticFeedback.mediumImpact();
    final result = Scenario.placeOrder(
      OrderIntent(
        actionId: 'close-${p.id}-${DateTime.now().microsecondsSinceEpoch}',
        symbol: _d.symbol,
        name: p.title,
        side: _long ? TradeSide.short : TradeSide.long,
        units: units,
        price: mark,
        leverage: p.leverage,
        reduceOnly: true,
        // The share of the position as it stands, not re-priced at the
        // mark, so 25% closes a quarter of it.
        notionalCents: (p.notionalCents * _closeShare).round(),
      ),
    );
    final nav = Navigator.of(context);
    nav.pop();
    // Closed: its receipt, as an order's is. A close that didn't go
    // through says why, where the receipt would have been.
    if (result is OrderReduced) {
      _showClosed(nav.context, receipt);
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(result is OrderFailed ? result.reason : 'Not closed'),
        ),
      );
  }

  /// Closes the position: it leaves Portfolio and its P/L is realised.
  /// Simulated: nothing is sent, and nothing takes it back.
  void _close(_ClosedReceipt receipt) {
    final p = _position;
    HapticFeedback.mediumImpact();
    final nav = Navigator.of(context);
    nav.pop();
    PositionsState.remove(p);
    // It goes to History with its exit and realised P/L.
    TradeHistory.add(ClosedTrade.from(p));
    _showClosed(nav.context, receipt);
  }

  /// The close's receipt (the frame of Figma done 376:4086, "Order
  /// submitted"): CLOSED in the Paper band over its tape, then what
  /// closed, where, what it realised, the fee and what came back, on the
  /// receipt's dotted leaders, and Done. No undo: a trade, once made,
  /// can't be taken back (owner, 2026-12-03). Simulated, nothing is sent.
  void _showClosed(BuildContext context, _ClosedReceipt r) {
    final p = _position;
    final symbol = _d.symbol;
    final mark = formatUsdDecimal(r.mark, decimals: 2);
    final plain = mark.replaceAll(r'$', '').replaceAll(',', '');
    final share = r.share == 1 ? 'ALL' : '${(r.share * 100).round()}%';
    final gain = r.pnl >= Decimal.zero;
    final outcome = gain ? VistaColors.long : VistaColors.short;
    showVistaSheet<void>(
      context,
      color: VistaColors.background,
      builder: (sheet) {
        final nav = Navigator.of(sheet);
        return OrderReceiptSheet(
          kind: OrderReceiptKind.closed,
          // The band in the outcome's colour, not Paper (owner,
          // 2026-12-03): green for a gain, pink for a loss.
          bandColor: outcome,
          side: p.side,
          title: '$symbol ${p.leverage}x',
          orderType: r.share == 1 ? 'market close' : 'market close / $share',
          tape:
              '$symbol $plain CLOSED / ${p.side.label.toUpperCase()} '
              '${p.leverage}x / $share',
          // The result first and large, in its colour (owner, 2026-12-03).
          hero: Semantics(
            label: 'Realised ${_signed(r.pnl)}',
            excludeSemantics: true,
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: VistaSpace.sm,
              children: [
                Text(
                  _signed(r.pnl),
                  style: VistaType.heroCalm.copyWith(color: outcome),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    'realised',
                    style: VistaType.bodyDense.copyWith(
                      fontWeight: FontWeight.w500,
                      color: VistaColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          lines: [
            OrderReceiptLine('Closed', r.closing),
            OrderReceiptLine('Exit price', mark),
            OrderReceiptLine('Fee', r.fee),
            OrderReceiptLine('You got back', r.back),
          ],
          actions: [OrderReceiptAction('Done', () => nav.pop(), main: true)],
        );
      },
    );
  }
}

/// Figma done 662:5525 "close position · confirm": the close on a receipt's
/// leaders, the note that a market order can land a little off, then
/// Cancel or Close position.
/// What a close realised, carried from its confirm to its receipt.
class _ClosedReceipt {
  const _ClosedReceipt({
    required this.share,
    required this.mark,
    required this.closing,
    required this.pnl,
    required this.fee,
    required this.back,
  });

  final double share;
  final Decimal mark;
  final String closing;
  final Decimal pnl;
  final String fee;
  final String back;
}

class _CloseConfirm extends StatelessWidget {
  const _CloseConfirm({
    required this.title,
    required this.closing,
    required this.exit,
    required this.pnl,
    required this.pnlColor,
    required this.fee,
    required this.back,
  });

  final String title;
  final String closing;
  final String exit;
  final String pnl;
  final Color pnlColor;
  final String fee;
  final String back;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        10,
        VistaSpace.gutter,
        bottom > 0 ? bottom : VistaSpace.gutter,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: VistaDragHandle(color: VistaColors.leader)),
          const SizedBox(height: VistaSheetSpace.handleToTitle),
          Text('Close position?', style: VistaType.sectionCalm),
          const SizedBox(height: VistaSheetSpace.titleToNote),
          Text(
            title,
            style: VistaType.secondary.copyWith(
              color: VistaColors.textSecondary,
            ),
          ),
          const SizedBox(height: VistaSheetSpace.noteToBody),
          // What the close should realise is what the decision is about,
          // so it leads, large and in its colour (owner, 2026-12-03); the
          // rows below carry how it gets there.
          Semantics(
            label: 'Expected P/L $pnl',
            excludeSemantics: true,
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: VistaSpace.sm,
              children: [
                Text(pnl, style: VistaType.heroCalm.copyWith(color: pnlColor)),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    'expected P/L',
                    style: VistaType.bodyDense.copyWith(
                      fontWeight: FontWeight.w500,
                      color: VistaColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: VistaSheetSpace.noteToBody),
          // The same rows as the position sheet behind it: a grey label,
          // the value in the number face, a hairline between (owner,
          // 2026-11-30; Figma 662:5525 drew mono receipt leaders, which
          // read as a different app over that sheet).
          for (final (i, (label, value, color)) in <(String, String, Color?)>[
            ('Closing', closing, null),
            ('Exit price', exit, null),
            ('Fee', fee, null),
            ('You get back', back, null),
          ].indexed) ...[
            if (i > 0)
              const ColoredBox(
                color: VistaColors.leader,
                child: SizedBox(height: 1),
              ),
            _FactRow(label: label, value: value, valueColor: color),
          ],
          const SizedBox(height: 22),
          Text(
            'Market order. The final price can differ a little from this '
            'estimate.',
            style: VistaType.secondary.copyWith(color: VistaColors.textMuted),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: _ConfirmButton(
                  'Cancel',
                  VistaColors.surfaceRaised,
                  VistaColors.textPrimary,
                  () => Navigator.of(context).pop(false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ConfirmButton(
                  'Close position',
                  VistaColors.short,
                  VistaColors.onAction,
                  () => Navigator.of(context).pop(true),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ConfirmButton extends StatelessWidget {
  const _ConfirmButton(this.label, this.fill, this.ink, this.onTap);

  final String label;
  final Color fill;
  final Color ink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    child: VistaPressable(
      onTap: onTap,
      child: Container(
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(VistaRadius.pill),
        ),
        child: Text(label, style: VistaType.headline.copyWith(color: ink)),
      ),
    ),
  );
}

/// One fact on the position sheet: the label in grey on the left, the value
/// in the number face against the right edge, 44 tall so the block keeps
/// an even rhythm. The label keeps its line; a long value wraps.
/// One figure of the position sheet's grid: a grey label over its value.
class _FactCell extends StatelessWidget {
  const _FactCell(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: '$label, $value',
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: VistaType.meta.copyWith(color: VistaColors.textSecondary),
        ),
        const SizedBox(height: VistaSpace.xs),
        Text(value, style: VistaType.figures(VistaType.rowMedium)),
      ],
    ),
  );
}

/// A row of the position sheet's grid: Size and Margin, Mark and Entry
/// price; then Liquidation with the exits beside it. Two columns, so each
/// row lines up with the others. Half the height of [_FactRow]s.
class _FactCells extends StatelessWidget {
  const _FactCells(this.cells);

  final List<_FactCell> cells;

  @override
  Widget build(BuildContext context) {
    const columns = 2;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: VistaSpace.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < columns; i++) ...[
            if (i > 0) const SizedBox(width: VistaSpace.xl),
            Expanded(
              child: i < cells.length ? cells[i] : const SizedBox.shrink(),
            ),
          ],
        ],
      ),
    );
  }
}

class _FactRow extends StatelessWidget {
  const _FactRow({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;

  /// A figure with a sign of its own (the close's P/L); else the text colour.
  final Color? valueColor;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: '$label, $value',
    excludeSemantics: true,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: VistaSize.tapTarget),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: VistaSpace.lg),
        child: Row(
          children: [
            Text(
              label,
              style: VistaType.rowRegular.copyWith(
                color: VistaColors.textSecondary,
              ),
            ),
            const SizedBox(width: VistaSpace.xl),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: VistaType.figures(VistaType.rowMedium)
                    .copyWith(color: valueColor),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
