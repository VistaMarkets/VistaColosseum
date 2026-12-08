import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../moderation/moderation_menu.dart';
import '../../design_system/design_system.dart';
import '../live/live_feed.dart';
import '../live/market_prices.dart';
import '../../charting/charting.dart';
import '../../core/numeric/decimal_ops.dart';
import '../calls/calls_store.dart';
import '../people/people_mock.dart';
import '../home/mock_trade_idea.dart';
import 'trade_mock.dart';

/// Callers on an asset as a post thread: each caller's reasoning in their
/// own words over their order (side, leverage, entry, size, exits and live
/// P&L), posts joined by a line through the avatars, with Join long / Join
/// short (no like, repost or share here). Tapping a caller opens
/// their profile.
class CallerThread extends StatelessWidget {
  const CallerThread({
    super.key,
    required this.ticker,
    required this.posts,
    required this.onCaller,
    this.onPlay,
    this.onJoin,
  });

  /// Joins a caller's side: opens the order ticket on it.
  final ValueChanged<CallerPost>? onJoin;

  final String ticker;
  final List<CallerPost> posts;
  final ValueChanged<String> onCaller;

  /// Opens a caller's play (their order card was tapped).
  final ValueChanged<CallerPost>? onPlay;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: MarketPrices.of(ticker),
      builder: (context, price, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < posts.length; i++)
            _Post(
              post: posts[i],
              base: MarketPrices.shown(MarketPrices.base(ticker)),
              price: MarketPrices.shown(price),
              threaded: i < posts.length - 1,
              onCaller: onCaller,
              onPlay: onPlay,
              onJoin: onJoin,
            ),
        ],
      ),
    );
  }
}

class _Post extends StatelessWidget {
  const _Post({
    required this.post,
    required this.base,
    required this.price,
    required this.threaded,
    required this.onCaller,
    this.onPlay,
    this.onJoin,
  });

  final CallerPost post;
  final ValueChanged<CallerPost>? onPlay;
  final ValueChanged<CallerPost>? onJoin;

  /// The market's session price the order levels are set from, and its
  /// live price for P&L.
  final Decimal base;
  final Decimal price;

  /// Draws the thread line down to the next post.
  final bool threaded;
  final ValueChanged<String> onCaller;

  @override
  Widget build(BuildContext context) {
    final p = post;
    return ThreadPost(
      handle: p.handle,
      age: p.age,
      avatar: CallerFace(
        handle: p.handle,
        side: p.side,
        size: ThreadPost.avatarSize,
      ),
      threaded: threaded,
      onCaller: () => onCaller(p.handle),
      message: p.message,
      children: [
        // The order, embedded like a quoted post; tap for the play.
        CallOrderCard(
          post: p,
          base: base,
          price: price,
          onTap: onPlay == null ? null : () => onPlay!(p),
        ),
        // An exited call has nothing left to join.
        if (onJoin != null && !p.exited)
          Align(
            alignment: Alignment.centerRight,
            child: VistaJoinPill(side: p.side, onTap: () => onJoin!(p)),
          ),
      ],
    );
  }
}

/// A caller's face: their picture where they have one, otherwise the
/// caller mark for their side. [ring] circles it in their side's colour,
/// as on the chart's Callers pins.
class CallerFace extends StatelessWidget {
  const CallerFace({
    super.key,
    required this.handle,
    required this.side,
    required this.size,
    this.ring = false,
    this.ringColor,
  });

  final String handle;
  final TradeSide side;
  final double size;
  final bool ring;

  /// The ring's colour, when it isn't the side's: a chart marking an entry
  /// green and an exit red, as the Home replay does.
  final Color? ringColor;

  @override
  Widget build(BuildContext context) {
    final picture = PeopleMock.byHandle(handle)?.avatar;
    final inner = ring ? size - 6 : size;
    final Widget face = picture != null && picture.isNotEmpty
        ? ClipOval(
            child: Image.asset(
              picture,
              width: inner,
              height: inner,
              fit: BoxFit.cover,
            ),
          )
        : ring
        // The caller marks carry their own side ring, so inside this one
        // a plain initial stands in: one ring, not two.
        ? Container(
            width: inner,
            height: inner,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: VistaColors.surfaceRaised,
              shape: BoxShape.circle,
            ),
            child: Text(
              handle.isEmpty ? '' : handle[0].toUpperCase(),
              style: VistaType.labelStrong.copyWith(
                fontSize: inner * 0.42,
                height: 1,
                color: VistaColors.textPrimary,
              ),
            ),
          )
        : VistaIcon(
            side == TradeSide.long
                ? VistaAssets.traderAvatar
                : VistaAssets.callerAvatarShort,
            size: inner,
          );
    if (!ring) return face;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: VistaColors.background,
        border: Border.all(color: ringColor ?? side.color, width: 2),
      ),
      child: face,
    );
  }
}

/// One post in a thread (the trade page's Callers, a trader's Calls): the
/// avatar with the thread line running on to the next post, the handle and
/// age, what they said, then [children] (an order card or the Join
/// pill at the lower right).
class ThreadPost extends StatelessWidget {
  const ThreadPost({
    super.key,
    required this.handle,
    required this.age,
    required this.avatar,
    required this.threaded,
    required this.onCaller,
    required this.message,
    this.children = const [],
    this.what = 'call',
  });

  final String handle;
  final String age;

  /// What the post is, for its ••• menu.
  final String what;

  /// [avatarSize] across.
  final Widget avatar;

  /// Draws the thread line down to the next post.
  final bool threaded;
  final VoidCallback onCaller;
  final String message;
  final List<Widget> children;

  static const double avatarSize = 36;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Avatar, with the thread line running on to the next post.
          SizedBox(
            width: avatarSize,
            child: Column(
              children: [
                Semantics(
                  button: true,
                  label: '$handle profile',
                  excludeSemantics: true,
                  child: VistaPressable(onTap: onCaller, child: avatar),
                ),
                if (threaded)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Container(
                        width: 2,
                        decoration: BoxDecoration(
                          color: VistaColors.surfaceRaised,
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: VistaSpace.lg),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: threaded ? VistaSpace.xl : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: VistaPressable(
                          onTap: onCaller,
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  handle,
                                  style: VistaType.subhead,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: VistaSpace.sm),
                              Text(age, style: VistaType.meta),
                            ],
                          ),
                        ),
                      ),
                      // Beside the handle, not inside its tap: its own
                      // button to a screen reader.
                      ModerationMoreButton(
                        handle: handle,
                        what: what,
                        compact: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: VistaSpace.xs),
                  Text(
                    message,
                    style: VistaType.rowRegular.copyWith(
                      height: 1.35,
                      color: VistaColors.textPrimary,
                    ),
                  ),
                  if (children.isNotEmpty) ...[
                    const SizedBox(height: VistaSpace.md),
                    ...children,
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A caller's order as a card, like a quoted post under their words: side
/// and leverage, entry and live P&L, then size and exits, on the trade
/// page's Callers thread. [base] is the market's
/// session price the levels are set from; [price] its live price.
class CallOrderCard extends StatelessWidget {
  const CallOrderCard({
    super.key,
    required CallerPost this.post,
    required Decimal this.base,
    required this.price,
    this.onTap,
    this.ticker,
  }) : idea = null;

  /// A call from the feed (a question with a side and a call price, no
  /// order of its own) in the same box, so a trader's Calls read as one
  /// list (owner, 2026-11-30). It shows what the call has: the side, the
  /// entry, the move since the call (or its exit); never a size or
  /// leverage it doesn't carry.
  const CallOrderCard.idea({
    super.key,
    required TradeIdea this.idea,
    required this.price,
    this.onTap,
    this.ticker,
  }) : post = null,
       base = null;

  /// Named in the side label ("LONG ETH 10x") where the market isn't
  /// already the page's, as on a trader's Calls.
  final String? ticker;

  final CallerPost? post;
  final TradeIdea? idea;
  final Decimal? base;
  final Decimal price;

  /// Opens the caller's play.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) =>
      idea == null ? _order(context) : _idea(context, idea!);

  /// A feed call: its price move since the call, unleveraged (it has no
  /// leverage), said so on the line under it.
  Widget _idea(BuildContext context, TradeIdea i) {
    final at = i.exitPrice ?? price;
    final sign = i.side == TradeSide.long ? 1 : -1;
    final pnl =
        divide(
          (at - i.callPrice) * Decimal.fromInt(100 * sign),
          i.callPrice,
          scale: 1,
        ) ??
        Decimal.zero;
    final exited = i.exitPrice != null;
    final entry = MarketPrices.formatDecimal(i.callPrice, compact: true);
    return _box(
      label: "Open ${i.callerHandle}'s call",
      value: '${i.side.label}, entry $entry',
      side: i.side,
      head: '${i.side.label.toUpperCase()}${ticker == null ? '' : ' $ticker'}',
      entry: entry,
      pnl: pnl,
      exited: exited,
      foot: exited
          ? 'Exit ${MarketPrices.formatDecimal(i.exitPrice!, compact: true)}'
          : 'Price since the call',
    );
  }

  Widget _order(BuildContext context) {
    final p = post!;
    final entry = base! * p.entryRatio;
    final pnl = p.pnlPct(entry, price);
    String level(Decimal ratio) =>
        MarketPrices.formatDecimal(entry * ratio, compact: true);
    return _box(
      label: "Open ${p.handle}'s play",
      value: '${p.side.label} ${p.leverage}x, entry ${level(Decimal.one)}',
      side: p.side,
      head:
          '${p.side.label.toUpperCase()}'
          '${ticker == null ? '' : ' $ticker'} ${p.leverage}x',
      entry: level(Decimal.one),
      pnl: pnl,
      exited: p.exited,
      foot:
          'Size ${formatUsdDecimal(p.size)}'
          '${p.exited ? '   Exit ${level(p.exitRatio!)}' : ''}',
    );
  }

  /// The box both kinds share.
  Widget _box({
    required String label,
    required String value,
    required TradeSide side,
    required String head,
    required String entry,
    required Decimal pnl,
    required bool exited,
    required String foot,
  }) => CallOrderBox(
    label: label,
    value: value,
    headColor: side.color,
    head: head,
    entry: entry,
    result: '${exited ? 'Exited ' : ''}${signedPctOf(pnl)}',
    resultColor: pnl >= Decimal.zero ? VistaColors.long : VistaColors.short,
    foot: foot,
    onTap: onTap,
  );
}

/// The call box every call list draws (the trade page's Callers, a
/// profile's Calls, a trader's record): the side, the entry, where it
/// stands on the right, and a line under it. [CallOrderCard] fills it from
/// an order or a feed call; the record fills it from a receipt (owner,
/// 2026-11-30: one card throughout).
class CallOrderBox extends StatelessWidget {
  const CallOrderBox({
    super.key,
    required this.label,
    required this.value,
    required this.head,
    required this.headColor,
    required this.entry,
    required this.result,
    required this.resultColor,
    required this.foot,
    this.onTap,
  });

  /// What VoiceOver reads.
  final String label;
  final String value;

  /// "LONG ETH 5x", in the side's colour.
  final String head;
  final Color headColor;

  /// The entry price, already formatted.
  final String entry;

  /// Where it stands ("+3.8%", "Right at 31%", "2d left").
  final String result;
  final Color resultColor;

  /// The line under it ("Size $2,400", "Price since the call").
  final String foot;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      label: label,
      value: value,
      excludeSemantics: true,
      child: VistaPressable(
        scale: 0.98,
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(VistaSpace.lg),
          // The same grey backing as the position on a call card.
          decoration: BoxDecoration(
            color: VistaColors.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  // Side and entry wrap onto a second line on a narrow
                  // phone at large text, rather than cutting the entry or
                  // overflowing past the result.
                  Expanded(
                    child: Wrap(
                      spacing: VistaSpace.sm,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      children: [
                        Text(
                          head,
                          style: VistaType.labelStrong.copyWith(
                            color: headColor,
                          ),
                        ),
                        Text(
                          'Entry $entry',
                          style: VistaType.figures(VistaType.body),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: VistaSpace.sm),
                  Text(
                    result,
                    style: VistaType.figures(VistaType.bodyStrong)
                        .copyWith(color: resultColor),
                  ),
                ],
              ),
              const SizedBox(height: VistaSpace.xs),
              Text(
                foot,
                style: VistaType.figures(VistaType.caption)
                    .copyWith(color: VistaColors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Each of [posts]' faces pinned on [ticker]'s chart at their entry, ringed
/// in their side's colour, oldest first so the newest sits on top; tapping
/// one opens [onTap] (their play). Shared by the asset and trader market
/// pages' Calls.
List<ChartPin> callerPins({
  required String ticker,
  required Iterable<CallerPost> posts,
  required void Function(CallerPost post) onTap,
}) {
  final base = MarketPrices.shown(MarketPrices.base(ticker));
  return [
    for (final p in posts.toList().reversed)
      ChartPin(
        price: toPixels(base * p.entryRatio),
        time: CallsStore.entryTime(p.age),
        size: 28,
        child: Semantics(
          button: true,
          label: "${p.handle}'s ${p.side.label.toLowerCase()} entry",
          excludeSemantics: true,
          child: VistaPressable(
            onTap: () => onTap(p),
            child: _PopIn(
              child: CallerFace(
                handle: p.handle,
                side: p.side,
                size: 28,
                ring: true,
              ),
            ),
          ),
        ),
      ),
  ];
}

/// A pin popping onto the chart: from small and clear to full size, with
/// the app's pop curve; straight in under reduced motion.
class _PopIn extends StatelessWidget {
  const _PopIn({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: VistaMotion.popIn,
      curve: VistaMotion.pop,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.scale(scale: 0.6 + 0.4 * t, child: child),
      ),
      child: child,
    );
  }
}
