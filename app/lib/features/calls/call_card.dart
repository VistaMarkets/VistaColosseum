import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../moderation/moderation_menu.dart';
import '../../design_system/design_system.dart';
import '../live/live_feed.dart';
import '../live/market_prices.dart';
import '../markets/markets_mock.dart';
import '../markets/trader_standing.dart';
import '../people/follow_state.dart';
import '../trade/trade_mock.dart';
import 'take.dart';

/// An initial in a filled circle (a person until avatars come from the
/// backend).
class PersonInitial extends StatelessWidget {
  const PersonInitial(this.handle, {super.key, this.size = 22, this.ring});

  final String handle;
  final double size;
  final Color? ring;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: VistaColors.surfaceRaised,
      shape: BoxShape.circle,
      border: Border.all(
        color: ring ?? VistaColors.background,
        width: size > 30 ? 2.5 : 2,
      ),
    ),
    child: Text(
      handle.isEmpty ? '' : handle[0].toUpperCase(),
      style: VistaType.labelStrong.copyWith(
        fontSize: size * 0.4,
        color: VistaColors.textPrimary,
        height: 1,
      ),
    ),
  );
}

/// A call (Figma call · @maya.eth): the caller and record, their market,
/// the position, the call, its live position, like and Join. No replies
/// yet.
class CallCard extends StatelessWidget {
  const CallCard({
    super.key,
    required this.take,
    required this.onCaller,
    required this.onMarket,
    required this.onPosition,
    required this.onJoin,
  });

  final Take take;
  final VoidCallback onCaller;
  final VoidCallback onMarket;
  final VoidCallback onPosition;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final t = take;
    final c = t.call;
    return CallCardFrame(
      handle: t.handle,
      ring: t.side.color,
      age: t.age,
      onCaller: onCaller,
      onMarket: onMarket,
      children: [
        // The side as coloured text, no box.
        Text(
          '${t.side.label.toUpperCase()} ${t.ticker}'
          '${c == null ? '' : ' ${c.leverage}x'}',
          style: VistaType.labelStrong.copyWith(color: t.side.color),
        ),
        const SizedBox(height: VistaSpace.sm),
        CallCardFrame.body(t.body),
        const SizedBox(height: VistaSpace.sm),
        if (c != null)
          BackedPositionCard(post: c, ticker: t.ticker, onTap: onPosition),
        SizedBox(
          height: VistaSize.tapTarget,
          child: Row(
            children: [
              TakeAgreeButton(take: t),
              const SizedBox(width: VistaSpace.md),
              const Spacer(),
              // An exited call has nothing left to join.
              if (!(c?.exited ?? false))
                VistaJoinPill(side: t.side, onTap: onJoin),
            ],
          ),
        ),
      ],
    );
  }
}

/// A call card's frame, shared by posts in a calls feed: the trader ringed in their side's
/// colour, their handle and [age], Follow, their market's line, then
/// [children]; flush, a hairline under it.
class CallCardFrame extends StatelessWidget {
  const CallCardFrame({
    super.key,
    required this.handle,
    required this.ring,
    required this.age,
    required this.onCaller,
    required this.onMarket,
    required this.children,
  });

  final String handle;
  final Color ring;

  /// Time since the call was posted, such as "4d".
  final String age;
  final VoidCallback onCaller;
  final VoidCallback onMarket;
  final List<Widget> children;

  /// What the call says, in the feed's body style.
  static Widget body(String text) => Text(
    text,
    style: VistaType.subheadMuted.copyWith(
      fontWeight: FontWeight.w400,
      color: VistaColors.textPrimary,
      height: 21 / 15,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final muted = VistaType.bodyMedium.copyWith(color: VistaColors.textMuted);
    final market = MarketsMock.traders.where((m) => m.id == handle);
    // How good they are: their market's cap; blank without a market.
    final standing = TraderStanding.of(handle);
    return Container(
      padding: const EdgeInsets.fromLTRB(
        VistaSpace.gutter + VistaSpace.xs,
        VistaSpace.gutter,
        VistaSpace.gutter + VistaSpace.xs,
        VistaSpace.lg,
      ),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: VistaColors.hairline)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            label: "$handle's profile",
            excludeSemantics: true,
            child: VistaPressable(
              onTap: onCaller,
              child: PersonInitial(handle, size: 40, ring: ring),
            ),
          ),
          const SizedBox(width: VistaSpace.xl),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: VistaPressable(
                        onTap: onCaller,
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: handle),
                              TextSpan(text: '   $age', style: muted),
                            ],
                          ),
                          style: VistaType.row,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: VistaSpace.sm),
                    FollowChip(handle: handle),
                    ModerationMoreButton(
                      handle: handle,
                      what: 'call',
                      compact: true,
                    ),
                  ],
                ),
                if (standing != null && market.isNotEmpty)
                  VistaPressable(
                    onTap: onMarket,
                    child: Padding(
                      padding: const EdgeInsets.only(top: VistaSpace.xs),
                      child: ValueListenableBuilder(
                        valueListenable: MarketPrices.of(handle),
                        builder: (context, price, _) {
                          final ch = market.first.changePct;
                          return Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '${standing.symbol} ',
                                  style: muted,
                                ),
                                TextSpan(text: '${standing.cap} cap'),
                                TextSpan(
                                  text:
                                      '   ${MarketPrices.formatDecimal(price, compact: true)} ',
                                  style: muted,
                                ),
                                TextSpan(
                                  text:
                                      '${ch >= 0 ? '▲' : '▼'}${ch.abs().toStringAsFixed(1)}% ›',
                                  style: TextStyle(color: vistaChangeColor(ch)),
                                ),
                              ],
                            ),
                            style: VistaType.figures(VistaType.body),
                          );
                        },
                      ),
                    ),
                  ),
                const SizedBox(height: VistaSpace.sm),
                ...children,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Takes the viewer agreed with, by take id. In memory only.
abstract final class TakeLikes {
  static final liked = ValueNotifier<Set<String>>(const {});

  static void toggle(String id) {
    final on = !liked.value.contains(id);
    liked.value = on
        ? Set.unmodifiable({...liked.value, id})
        : Set.unmodifiable(liked.value.where((h) => h != id));
  }

  static void reset() => liked.value = const {};
}

/// Agree with a take: the Home card's heart button and its count.
class TakeAgreeButton extends StatelessWidget {
  const TakeAgreeButton({super.key, required this.take});

  final Take take;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: TakeLikes.liked,
      builder: (context, liked, _) {
        final on = liked.contains(take.id);
        final count = take.likes + (on ? 1 : 0);
        return Semantics(
          button: true,
          toggled: on,
          label: 'Agree, $count',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.lightImpact();
              TakeLikes.toggle(take.id);
            },
            child: SizedBox(
              height: VistaSize.tapTarget,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // The Home card's Like, smaller: outline until agreed,
                  // then the red heart with a small overshoot.
                  TweenAnimationBuilder<double>(
                    key: ValueKey(on),
                    tween: Tween(begin: on ? 0.7 : 1, end: 1),
                    duration: VistaMotion.popIn,
                    curve: Curves.easeOutBack,
                    builder: (context, scale, child) =>
                        Transform.scale(scale: scale, child: child),
                    child: VistaIcon(
                      on ? VistaAssets.like : VistaAssets.likeOutline,
                      size: 40,
                    ),
                  ),
                  const SizedBox(width: VistaSpace.xxs),
                  // Rolls up (or down) as you agree or take it back.
                  VistaRollingNumber(compactCount(count), style: _actionCount),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 4400 → "4.4k", 48 → "48", for counts in a call's action row.
String compactCount(int n) =>
    n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';

final _actionCount = VistaType.bodyMedium.copyWith(
  color: VistaColors.textMuted,
);

/// The position behind a backed take: side and leverage, P/L since entry
/// (live, or fixed at the exit once they've closed), then entry and size,
/// and the exit if there is one. No planned TP/SL.
class BackedPositionCard extends StatelessWidget {
  const BackedPositionCard({
    super.key,
    required this.post,
    required this.ticker,
    this.onTap,
  });

  final CallerPost post;
  final String ticker;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = post;
    final entry = MarketPrices.shown(MarketPrices.base(ticker)) * p.entryRatio;
    String level(Decimal ratio) =>
        MarketPrices.formatDecimal(entry * ratio, compact: true);
    return Semantics(
      button: true,
      label: "Open ${p.handle}'s position",
      value: '${p.side.label} ${p.leverage}x, entry ${level(Decimal.one)}',
      excludeSemantics: true,
      child: VistaPressable(
        scale: 0.98,
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: VistaSpace.xl,
            vertical: VistaSpace.lg,
          ),
          decoration: BoxDecoration(
            color: VistaColors.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '${p.side.label.toUpperCase()} ${p.leverage}x',
                    style: VistaType.bodyStrong.copyWith(color: p.side.color),
                  ),
                  const Spacer(),
                  ValueListenableBuilder(
                    valueListenable: MarketPrices.of(ticker),
                    builder: (context, price, _) {
                      final pnl = p.pnlPct(entry, MarketPrices.shown(price));
                      final up = pnl >= Decimal.zero;
                      return Text(
                        '${p.exited ? 'Exited ' : ''}'
                        '${up ? '+' : '−'}'
                        '${pnl.abs().toStringAsFixed(1)}%',
                        style: VistaType.figures(VistaType.subhead).copyWith(
                          color: up ? VistaColors.long : VistaColors.short,
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: VistaSpace.xs),
              Text(
                'Entry ${level(Decimal.one)}   ${formatUsdDecimal(p.size)}'
                '${p.exited ? '   Exit ${level(p.exitRatio!)}' : ''}',
                style: VistaType.figures(VistaType.chip).copyWith(
                  fontWeight: FontWeight.w500,
                  color: VistaColors.textMuted,
                ),
                maxLines: 2,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
