import 'dart:async';
import 'dart:math' as math;

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/repositories.dart';
import '../../charting/charting.dart';
import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../assets/assets_repository.dart';
import '../assets/live_assets.dart';
import '../home/mock_trade_idea.dart';
import '../live/live_feed.dart';
import '../live/market_prices.dart';
import '../live/venues.dart';
import '../markets/markets_mock.dart';
import '../portfolio/portfolio_session.dart';
import '../../scenario/scenario.dart';
import '../portfolio/orders_state.dart';
import '../portfolio/portfolio_mock.dart';
import '../calls/calls_store.dart';
import 'caller_thread.dart' show CallerFace;
import 'order_filled_sheet.dart';
import 'order_receipt.dart';
import 'trade_mock.dart';

part 'keypad_order_chart.dart';
part 'keypad_order_controls.dart';
part 'keypad_order_ticket.dart';
part 'risk_warning.dart';

/// The market facts a ticket needs: its name, icon, leverage cap and what
/// its size is counted in.
class _Market {
  const _Market(this.name, this.icon, this.maxLeverage, this.unit);

  final String name;
  final String icon;
  final int maxLeverage;
  final String unit;

  static _Market of(String symbol) {
    final quote = TradeMock.quotes[symbol];
    if (quote != null) {
      final row = MarketsMock.assets.where((m) => m.id == symbol);
      return _Market(
        quote.name,
        row.isEmpty ? VistaAssets.coinPlaceholder : row.first.rowIcon,
        int.tryParse(quote.leverage.replaceAll('x', '')) ?? 10,
        symbol,
      );
    }
    // A trader market: units of the trader's market, long or short at 1x.
    return _Market(symbol, VistaAssets.traderAvatarRow, 1, 'units');
  }
}

int _actions = 0;

/// A new action id, minted once when a ticket opens and reused on every
/// confirm of it, so a repeated confirm is a no-op (VC-ORD-002).
String _newActionId() => 'act-${_actions++}';

/// A ticket field's figure exactly as typed (#4); zero when it isn't one.
Decimal _figure(String text) =>
    Decimal.tryParse(text.replaceAll(',', '').replaceAll(r'$', '')) ??
    Decimal.zero;

void _restingReceipt(NavigatorState nav, OpenOrder order, OrderIntent intent) {
  nav.pop();
  showOrderSubmitted(nav.context, order: order, intent: intent);
}

/// Review, then the result, of a market order, inside the ticket's sheet.
/// Confirm calls [Scenario.placeOrder] once per action; a fill shows its
/// receipt's stored cents, a failure its reason (and Retry, for a stale
/// price). Cancel and Done
/// close the ticket and touch nothing.
class _ReviewPanel extends StatefulWidget {
  const _ReviewPanel({
    required this.intent,
    required this.requote,
    this.keypad = false,
    this.replacing,
    this.validate,
    this.onCancel,
    this.onCommit,
  });

  final OrderIntent intent;

  /// The same action at the live price, for Retry.
  final OrderIntent Function() requote;
  final bool keypad;

  /// A resting order this one edits (its receipt's Edit price): when the
  /// new one rests, the old one goes.
  final OpenOrder? replacing;
  final String? Function()? validate;

  /// Cancel's action where it isn't closing the sheet: the keypad's
  /// review has no back chevron, so Cancel returns to the keypad.
  final VoidCallback? onCancel;

  /// Told when an order has filled and the receipt is printing, so the
  /// ticket holds still (no back, no swipe) until it closes.
  final VoidCallback? onCommit;

  @override
  State<_ReviewPanel> createState() => _ReviewPanelState();
}

class _ReviewPanelState extends State<_ReviewPanel>
    with SingleTickerProviderStateMixin {
  /// The liquidation the review shows, read as it opens and on a re-quote
  /// only: adding, the fill changes the position's entry, and the printing
  /// receipt must keep the figure that was confirmed.
  late Decimal _liquidation = Scenario.liquidationAfter(_intent);

  /// A fill prints the receipt before the ticket closes: the band goes
  /// from the review's grey to Paper over [VistaMotion.state], then holds
  /// for [VistaMotion.confirmHold] (DESIGN_LANGUAGE §2b: the review is
  /// the receipt before it prints).
  late final AnimationController _print = AnimationController(
    vsync: this,
    duration: VistaMotion.state + VistaMotion.confirmHold,
  );
  late final Animation<Color?> _band =
      ColorTween(
        begin: OrderReceiptKind.review.band,
        end: VistaColors.paper,
      ).animate(
        CurvedAnimation(
          parent: _print,
          curve: Interval(
            0,
            VistaMotion.state.inMilliseconds /
                (VistaMotion.state + VistaMotion.confirmHold).inMilliseconds,
            curve: VistaMotion.enter,
          ),
        ),
      );

  /// What closes the ticket and announces the fill, once printed.
  VoidCallback? _afterPrint;

  void _finishPrint() {
    final finish = _afterPrint;
    _afterPrint = null;
    finish?.call();
  }

  late OrderIntent _intent = widget.intent;
  OrderResult? _result;

  /// Shut while a submission runs, and for good once it fills.
  bool _busy = false;

  /// The keypad's Confirm sits where its Open button was (Figma
  /// 1014:6640), so a quick second tap on Open would land on Confirm and
  /// place the order. Confirm waits out a tap's length before it listens.
  static const _arming = Duration(milliseconds: 400);
  late bool _armed = !widget.keypad;
  Timer? _arm;

  @override
  void initState() {
    super.initState();
    _print.addListener(() => setState(() {}));
    if (!_armed) {
      _arm = Timer(_arming, () {
        if (mounted) setState(() => _armed = true);
      });
    }
  }

  @override
  void dispose() {
    _arm?.cancel();
    // Gone mid-print (a sheet dragged away): the order still filled, so it
    // is still announced, after this frame.
    if (_afterPrint case final finish?) {
      _afterPrint = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => finish());
    }
    _print.dispose();
    super.dispose();
  }

  void _confirm() {
    if (_busy || !_armed) return;
    _busy = true;
    final problem = widget.validate?.call();
    final result = problem == null
        ? Scenario.placeOrder(_intent)
        : OrderFailed(problem);
    if (result is OrderResting) {
      // An edit: the new order stands, so the old one goes.
      if (widget.replacing case final old?) OrdersState.remove(old);
      _restingReceipt(Navigator.of(context), result.order, _intent);
      return;
    }
    // A fill leaves the review as it was while it closes (the popup says
    // what filled); anything else shows here.
    if (result is! OrderFilled) {
      // Bad news arrives with its haptic (MOBILE_INTERACTIONS §5).
      if (result is OrderFailed) HapticFeedback.heavyImpact();
      setState(() {
        _result = result;
        _busy = false;
      });
      return;
    }
    // Filled: the receipt prints, then the ticket closes and the burst
    // popup says so (Figma 1372:9189), with what filled and Post a call.
    final r = result.receipt;
    // Adding, the fill grew the position it names rather than opening one.
    final into = _intent.addTo;
    final position = Scenario.positions.value
        .where((p) => p.id == r.id || p.id == into)
        .firstOrNull;
    final nav = Navigator.of(context);
    final route = ModalRoute.of(context);
    _afterPrint = () {
      if (!nav.mounted) return;
      // Close the ticket only if it is still the top page.
      if (route?.isCurrent ?? true) nav.pop();
      if (position == null) return;
      showOrderFilled(
        nav.context,
        position: position,
        paid: Decimal.fromInt(r.marginCents).shift(-2),
        // Adding: the whole position's, at its averaged entry.
        liquidation: roughLiquidation(
          into == null ? r.price : position.detail.entry,
          r.leverage,
          long: r.side == TradeSide.long,
        ),
        receipt: r,
      );
    };
    // From a failed receipt (Try again) there is no review band to print.
    if (_result != null) return _finishPrint();
    widget.onCommit?.call();
    setState(() {});
    _print.forward().whenComplete(_finishPrint);
  }

  /// Refreshes the price context and re-quotes the same action at the live
  /// price, never the one that expired. Only the order as reviewed fills at
  /// once; at a moved price the new figures go back to review first.
  void _retry() {
    if (_result is! OrderFailed) return;
    Scenario.refreshPrice(_intent.symbol);
    final next = widget.requote();
    final reviewed = next.price == _intent.price && next.units == _intent.units;
    _intent = next;
    _liquidation = Scenario.liquidationAfter(next);
    if (reviewed) return _confirm();
    setState(() => _result = null);
  }

  /// Review and failed receipt ease into each other: a cross-fade over
  /// [VistaMotion.state] while the height settles, anchored to the bottom
  /// where the buttons are. Under Reduce Motion the height jumps and the
  /// fade takes [VistaMotion.reduced].
  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final fade = AnimatedSwitcher(
      duration: reduce ? VistaMotion.reduced : VistaMotion.state,
      switchInCurve: VistaMotion.enter,
      switchOutCurve: VistaMotion.exit,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.bottomCenter,
        children: [...previous, ?current],
      ),
      child: _page(context),
    );
    // AnimatedSize can't run at zero: under Reduce Motion it isn't there.
    if (reduce) return fade;
    return AnimatedSize(
      duration: VistaMotion.state,
      curve: VistaMotion.enter,
      alignment: Alignment.bottomCenter,
      child: fade,
    );
  }

  Widget _page(BuildContext context) {
    final i = _intent;
    final result = _result;
    final close = Navigator.of(context).pop;
    // A trader market trades units at 1x: no position size, no liquidation.
    final traderMarket = !Scenario.tradable(i.symbol);
    final market = traderMarket ? i.name : i.symbol;
    // Refused: Figma's failed receipt (done 371:4231) in the ticket's
    // place. Nothing was taken; Try again only where trying again can work.
    if (result is OrderFailed) {
      final canRetry = result.reason == priceExpired;
      final now = MarketPrices.formatDecimal(MarketPrices.now(i.symbol));
      return OrderReceiptSheet(
        key: const ValueKey('Order failed'),
        scrolls: false,
        kind: OrderReceiptKind.failed,
        side: i.side,
        title: '$market ${i.leverage}x',
        orderType: '${i.kind.name} order',
        tape: '${result.reason.toUpperCase()} / NOT FILLED / NO FUNDS TAKEN',
        lines: [
          if (i.kind != OrderKind.market)
            OrderReceiptLine(
              i.kind == OrderKind.stop ? 'Stop' : 'Limit',
              MarketPrices.formatDecimal(i.price),
            ),
          OrderReceiptLine('Market', now),
          const OrderReceiptLine('Charged', r'$0.00'),
        ],
        actions: [
          OrderReceiptAction('Done', close, main: !canRetry),
          if (canRetry) OrderReceiptAction('Try again', _retry, main: true),
        ],
      );
    }
    final copyFee = Scenario.copyFeeCents(i);
    final pay = i.marginCents + i.feeCents + copyFee;
    final units = groupDigits(
      toPixels(i.units, scale: i.unitDecimals),
      i.unitDecimals,
    );
    final liquidation = traderMarket
        ? null
        // Adding: the whole position's, at its averaged entry.
        : _liquidation;
    final ink = VistaColors.background;
    final confirm = i.kind == OrderKind.limit
        ? 'Confirm limit'
        : 'Confirm ${i.side.label.toLowerCase()}';
    final size = groupDigits((i.notionalCents / 100).roundToDouble(), 0);
    // The review is the receipt before it prints (DESIGN_LANGUAGE §2b): the
    // same card as SUBMITTED, FILLED and POSTED, its Paper band carrying the
    // one number the user is deciding against (§1.5), what they pay; the
    // order on Geist Mono rows; the risk in plain words under it.
    return Column(
      key: const ValueKey('Review order'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OrderReceiptSheet(
          scrolls: false,
          handle: !widget.keypad,
          kind: OrderReceiptKind.review,
          // Under Reduce Motion the band prints at once; the hold stays,
          // since it is time to read, not movement.
          bandColor: MediaQuery.disableAnimationsOf(context) && _print.value > 0
              ? VistaColors.paper
              : _band.value,
          side: i.side,
          title: '$market ${i.leverage}x',
          orderType: '${i.kind.name} order',
          band: Semantics(
            container: true,
            label: 'You pay ${formatCents(pay)}',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Text(
                    'YOU PAY',
                    style: VistaType.monoLabel.copyWith(
                      fontWeight: FontWeight.w600,
                      letterSpacing: VistaType.minSize * .12,
                      color: ink,
                    ),
                  ),
                ),
                const SizedBox(height: 10.9),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatCents(pay),
                    key: const ValueKey('You pay'),
                    style: VistaType.figures(VistaType.heroCalm)
                        .copyWith(letterSpacing: 40 * -.01, color: ink),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  traderMarket
                      ? 'for $units units of ${i.name}'
                      // Whole dollars: the size, not the charge (above).
                      : 'for a \$$size position / $units ${i.symbol}',
                  style: VistaType.bodyDense.copyWith(
                    fontWeight: FontWeight.w500,
                    color: ink.withValues(alpha: .7),
                  ),
                ),
              ],
            ),
          ),
          lines: [
            OrderReceiptLine(
              i.kind == OrderKind.limit ? 'Limit price' : 'Price',
              MarketPrices.formatDecimal(i.price),
            ),
            OrderReceiptLine('Fee', formatCents(i.feeCents)),
            // Every fee named, the copy fee with who it goes to (Terms §8,
            // §10).
            if (copyFee > 0)
              OrderReceiptLine(
                'Copy fee',
                '${formatCents(copyFee)} to @${i.sourceAuthorHandle}',
              ),
            if (liquidation != null)
              OrderReceiptLine(
                'Liquidation',
                MarketPrices.formatDecimal(liquidation, compact: true),
              ),
            if (i.stopLoss case final stop? when widget.keypad)
              OrderReceiptLine(
                'Stop loss',
                MarketPrices.formatDecimal(stop),
                labelColor: VistaColors.short,
              ),
            if (i.takeProfit case final target? when widget.keypad)
              OrderReceiptLine(
                'Take profit',
                MarketPrices.formatDecimal(target),
                labelColor: VistaColors.long,
              ),
          ],
          // Figma 1014:6640 has the receipt and the buttons, nothing between.
          // A copy of someone else's call adds the copy disclosure here,
          // right above Confirm (Terms §10; owner, 2026-11-30): it's your
          // own trade and their record predicts nothing. Its fee is the
          // receipt's Copy fee row, so the note doesn't repeat it.
          footer: switch ((
            CopyDisclosure.applies(i.sourceAuthorHandle),
            PortfolioSession.live,
          )) {
            (false, false) => null,
            (final copy, final live) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (copy)
                  CopyDisclosure(author: i.sourceAuthorHandle!, fee: false),
                if (copy && live) const SizedBox(height: VistaSpace.md),
                // A real order fills on the venue, at its prices.
                if (live)
                  Text(
                    'Final price, fills and liquidation are set by the venue.',
                    style: VistaType.meta.copyWith(
                      color: VistaColors.textMuted,
                    ),
                  ),
              ],
            ),
          },
          actions: [
            // Quiet while an order submits or its receipt prints.
            OrderReceiptAction(
              'Cancel',
              _busy ? null : widget.onCancel ?? () => close(),
            ),
            OrderReceiptAction(
              confirm,
              // Dimmed until it listens (see [_arming]) and while it
              // submits.
              _busy || !_armed ? null : _confirm,
              color: i.side.color,
              buttonKey: widget.keypad ? KeypadOrderTicket.placeKey : null,
            ),
          ],
        ),
      ],
    );
  }
}
