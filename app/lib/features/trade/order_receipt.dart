import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../live/live_feed.dart';
import '../live/market_prices.dart';
import '../portfolio/orders_state.dart';
import '../portfolio/portfolio_mock.dart';
import 'order_ticket.dart';

/// What happened to an order, as the receipt's band says it (Figma done
/// row 03: 376:4086, 371:4031, 96:2250, 371:4231).
enum OrderReceiptKind {
  submitted('SUBMITTED', 'Order submitted', VistaColors.paper),
  partial('PARTIAL', 'Order partially filled', VistaColors.amber),
  filled('FILLED', 'Order filled', VistaColors.highlighter),
  failed('FAILED', 'Order failed', VistaColors.ember),

  /// A position you closed. Its band takes the outcome's colour
  /// ([OrderReceiptSheet.bandColor]: long green for a gain, short pink for
  /// a loss), so the result reads before a figure is; Paper only when
  /// none is given.
  closed('CLOSED', 'Position closed', VistaColors.paper),

  /// A call you posted (Figma done 395:4103, "confirmed posted call").
  posted('POSTED', 'Call posted', VistaColors.paper),

  /// An order not yet placed: the review, the receipt before it prints.
  /// Its band carries what you pay ([OrderReceiptSheet.band]), on light
  /// grey rather than Paper: not printed yet, so it does not read as a
  /// receipt that has (Figma 1014:6640). Ink on it is 8.7:1.
  review('REVIEW', 'Order review', VistaColors.textTertiary);

  const OrderReceiptKind(this.word, this.spoken, this.band);
  final String word;
  final String spoken;

  /// The band's colour; its ink is always the page's.
  final Color band;
}

/// One line on the receipt: label, dotted leader, value.
class OrderReceiptLine {
  const OrderReceiptLine(this.label, this.value, {this.labelColor});

  final String label;
  final String value;
  final Color? labelColor;
}

/// A sheet button: the quiet one on the raised surface, the main one in
/// Paper, or in [color] (a review's Confirm takes its side's colour).
class OrderReceiptAction {
  const OrderReceiptAction(
    this.label,
    this.onPressed, {
    this.main = false,
    this.color,
    this.buttonKey,
  });

  final String label;

  /// Null while it can't be pressed (a confirm in flight).
  final VoidCallback? onPressed;
  final bool main;
  final Color? color;
  final Key? buttonKey;
}

/// The order receipt sheet (Figma done "Order filled", "Order submitted",
/// "Order partially filled", "Order failed"): a printed receipt whose band
/// carries the outcome in the dot matrix over a tape line, then the order
/// and its figures on dotted leaders, a perforated foot, an optional link,
/// and two buttons.
class OrderReceiptSheet extends StatelessWidget {
  const OrderReceiptSheet({
    super.key,
    required this.kind,
    required this.side,
    required this.title,
    this.orderType,
    this.tape,
    required this.lines,
    required this.actions,
    this.link,
    this.scrolls = true,
    this.bandLabel = 'ORDER RECEIPT',
    this.question,
    this.band,
    this.footer,
    this.handle = true,
    this.bandColor,
    this.hero,
  });

  /// Under the title, before the leaders: the one figure the receipt is
  /// about, large (a close's realised P/L).
  final Widget? hero;

  /// The band's colour where it isn't [kind]'s: a review's band
  /// printing from grey to Paper as its order fills.
  final Color? bandColor;

  /// In the band's place of its label, word and tape: a review's "You
  /// pay".
  final Widget? band;

  /// Between the receipt and the buttons, where [link] would go: a
  /// review's risk line and disclosures.
  final Widget? footer;

  /// The grabber; off on a full page (the keypad ticket's review).
  final bool handle;

  /// The band's small label: "ORDER RECEIPT", or "Call" on a posted call.
  final String bandLabel;

  /// A posted call's question, under the title in 15 Medium.
  final String? question;

  /// False inside a sheet that already scrolls (a ticket's failed order).
  final bool scrolls;

  final OrderReceiptKind kind;
  final TradeSide side;

  /// "ETH 5x" after the side.
  final String title;

  /// "market order", "limit order / good till cancelled"; none on a call.
  final String? orderType;

  /// The band's tape line, repeated until it runs off ("ETH 2902.70 LONG
  /// 5x"); none on a call.
  final String? tape;
  final List<OrderReceiptLine> lines;

  /// "View positions ›" and what it opens.
  final OrderReceiptAction? link;

  /// Two buttons, left to right.
  final List<OrderReceiptAction> actions;

  /// Figma's measurements at 402 wide.
  static const double _radius = 21.76;
  static const double _sideInset = 19.6;
  static const Color _grabber = VistaColors.lineOnScrim;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final ink = VistaColors.background;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (handle) ...[
          const Center(child: VistaDragHandle(color: _grabber)),
          const SizedBox(height: 20),
        ],
        // The receipt.
        ClipPath(
          clipper: const VistaReceiptPerforation(),
          child: Container(
            decoration: const BoxDecoration(
              color: VistaColors.surface,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(_radius),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The band.
                Container(
                  padding: const EdgeInsets.fromLTRB(
                    _sideInset,
                    17.4,
                    _sideInset,
                    17.4,
                  ),
                  decoration: BoxDecoration(
                    color: bandColor ?? kind.band,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(_radius),
                    ),
                  ),
                  child:
                      band ??
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            bandLabel,
                            style: VistaType.monoLabel.copyWith(
                              fontWeight: FontWeight.w600,
                              letterSpacing: VistaType.minSize * .12,
                              color: ink,
                            ),
                          ),
                          const SizedBox(height: 10.9),
                          VistaMatrixWord(
                            kind.word,
                            color: ink,
                            spoken: kind.spoken,
                          ),
                          if (tape case final tape?) ...[
                            const SizedBox(height: 10.9),
                            Text(
                              // Runs off the band's edge, as printed tape does.
                              List.filled(4, tape).join('  '),
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.clip,
                              style: VistaType.monoLabel.copyWith(
                                fontWeight: FontWeight.w500,
                                letterSpacing: 0,
                                color: ink,
                              ),
                            ),
                          ],
                        ],
                      ),
                ),
                // The body.
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    _sideInset,
                    17.4,
                    _sideInset,
                    26.1,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.end,
                        spacing: 6.5,
                        children: [
                          Text(
                            side.label.toUpperCase(),
                            style: VistaType.sectionCalm.copyWith(
                              color: side.color,
                            ),
                          ),
                          Text(
                            title,
                            style: VistaType.sectionCalm.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (orderType case final type?)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Text(
                                type,
                                style: VistaType.bodyDense.copyWith(
                                  fontWeight: FontWeight.w500,
                                  color: VistaColors.textSecondary,
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (question case final q?) ...[
                        const SizedBox(height: 13.06),
                        Text(
                          q,
                          style: VistaType.bodyDense.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                      if (hero case final hero?) ...[
                        const SizedBox(height: 13.06),
                        hero,
                      ],
                      for (final l in lines) ...[
                        const SizedBox(height: 13.06),
                        VistaReceiptRow(
                          label: l.label,
                          value: l.value,
                          labelColor: l.labelColor,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (footer case final footer?) ...[
          const SizedBox(height: VistaSpace.gutter),
          footer,
        ],
        // A section's break to the buttons (Figma 1014:6640: 24); a link
        // between them keeps its own 44pt row.
        if (link == null)
          const SizedBox(height: VistaSpace.section - VistaSpace.xs)
        else
          const SizedBox(height: VistaSpace.gutter),
        if (link case final action?)
          Semantics(
            button: true,
            label: action.label.replaceAll(' ›', ''),
            excludeSemantics: true,
            child: VistaPressable(
              onTap: action.onPressed,
              child: SizedBox(
                height: VistaSize.tapTarget,
                child: Center(
                  child: Text(action.label, style: VistaType.bodyDense),
                ),
              ),
            ),
          ),
        const SizedBox(height: VistaSpace.xs),
        Row(
          children: [
            for (final (i, a) in actions.indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(child: _Button(a)),
            ],
          ],
        ),
      ],
    );
    if (!scrolls) return content;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        10,
        VistaSpace.gutter,
        bottom > 0 ? bottom : VistaSpace.gutter,
      ),
      child: content,
    );
  }
}

class _Button extends StatelessWidget {
  const _Button(this.action);

  final OrderReceiptAction action;

  @override
  Widget build(BuildContext context) => Semantics(
    key: action.buttonKey,
    button: true,
    enabled: action.onPressed != null,
    label: action.label,
    excludeSemantics: true,
    child: VistaPressable(
      onTap: action.onPressed,
      // A button that isn't listening yet (the review's Confirm arming,
      // or submitting) says so: dimmed, then brought up over
      // [VistaMotion.state].
      child: AnimatedOpacity(
        opacity: action.onPressed == null ? _resting : 1,
        duration: VistaMotion.state,
        child: Container(
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color:
                action.color ??
                (action.main ? VistaColors.action : VistaColors.surfaceRaised),
            borderRadius: BorderRadius.circular(VistaRadius.pill),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              action.label,
              style: VistaType.headline.copyWith(
                // On a side colour, the page's ink (onAccent), as on every
                // saturated fill.
                color: action.color != null
                    ? VistaColors.onAccent
                    : action.main
                    ? VistaColors.onAction
                    : VistaColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  /// A disabled button's opacity.
  static const _resting = .5;
}

/// A limit or stop order resting (Figma done 376:4086): SUBMITTED in the
/// Paper band, its price against the market now, what it will take, the
/// position it opens, the exits it set and where it would liquidate. Edit
/// price reopens the ticket on it; Cancel order takes it out of Open
/// orders; Done leaves it resting.
Future<void> showOrderSubmitted(
  BuildContext context, {
  required OpenOrder order,
  required OrderIntent intent,
}) {
  return showVistaSheet<void>(
    context,
    color: VistaColors.background,
    builder: (sheet) {
      final nav = Navigator.of(sheet);
      String price(Decimal v) => MarketPrices.formatDecimal(v);
      final kind = intent.kind == OrderKind.stop ? 'Stop' : 'Limit';
      final plain = price(order.limitPrice)
          .replaceAll(r'$', '')
          .replaceAll(',', '');
      final side = intent.side;
      final units =
          '${intent.units.toStringAsFixed(intent.unitDecimals)} '
          '${intent.symbol}';
      return OrderReceiptSheet(
        kind: OrderReceiptKind.submitted,
        side: side,
        title: '${intent.symbol} ${intent.leverage}x',
        orderType: '${kind.toLowerCase()} order / good till cancelled',
        tape:
            '${intent.symbol} $plain ${kind.toUpperCase()} / '
            '${side.label.toUpperCase()} ${intent.leverage}x / WAITING',
        lines: [
          OrderReceiptLine(
            kind,
            '${price(order.limitPrice)} / now '
            '${price(MarketPrices.now(intent.symbol))}',
          ),
          OrderReceiptLine(
            "You'll pay",
            '${formatCents(intent.marginCents)} + '
                '${formatCents(intent.feeCents)} fee',
          ),
          OrderReceiptLine(
            'Position',
            '${formatUsd((intent.notionalCents / 100).roundToDouble())} '
                '/ $units',
          ),
          if (intent.takeProfit case final tp?)
            OrderReceiptLine(
              'Take profit',
              price(tp),
              labelColor: VistaColors.long,
            ),
          if (intent.stopLoss case final sl?)
            OrderReceiptLine(
              'Stop loss',
              price(sl),
              labelColor: VistaColors.short,
            ),
          if (Scenario.tradable(intent.symbol))
            OrderReceiptLine(
              'Liquidation',
              // Adding: the whole position's, at its averaged entry.
              price(
                intent.addTo != null
                    ? Scenario.liquidationAfter(intent)
                    : roughLiquidation(
                        order.limitPrice,
                        intent.leverage,
                        long: side == TradeSide.long,
                      ),
              ),
            ),
        ],
        link: OrderReceiptAction('Edit price ›', () {
          nav.pop();
          // The same keypad every order uses, on Limit at this order.
          showKeypadOrderTicket(
            nav.context,
            symbol: intent.symbol,
            side: side,
            replacing: order,
            // An add stays an add, while its position is open.
            addingTo: Scenario.positions.value
                .where((p) => p.id == order.addTo)
                .firstOrNull,
          );
        }),
        actions: [
          OrderReceiptAction('Cancel order', () {
            OrdersState.remove(order);
            nav.pop();
            ScaffoldMessenger.of(nav.context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(content: Text('$kind order cancelled (simulated)')),
              );
          }),
          OrderReceiptAction('Done', () => nav.pop(), main: true),
        ],
      );
    },
  );
}
