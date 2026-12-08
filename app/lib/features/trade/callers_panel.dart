import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../calls/calls_store.dart';
import '../calls/make_call.dart';
import '../live/market_prices.dart';
import '../people/trader_avatar.dart';
import '../profile/profile_screen.dart';
import 'caller_play_screen.dart';
import 'caller_thread.dart';
import 'order_ticket.dart';
import 'trade_mock.dart';

/// The calls on [ticker] the Callers panel lists: everyone's, or only the
/// people you follow, newest first. The chart pins the same list.
List<CallerPost> shownCallers(String ticker, {required bool followingOnly}) {
  final followed = Scenario.followed.value;
  return [
    for (final p in CallsStore.callersOn(ticker))
      if (!followingOnly || followed.contains(p.handle)) p,
  ];
}

/// The calls on a market as call cards. Asset pages switch Following /
/// Everyone; trader markets switch Following / Top callers, the latter
/// ordered by settled call records. The page passes [followingOnly] so its
/// chart pins the same callers.
class CallersPanel extends StatelessWidget {
  const CallersPanel({
    super.key,
    required this.ticker,
    required this.label,
    required this.followingOnly,
    required this.onFollowingOnly,
    this.note,
    this.onJoin,
    this.traderMarket = false,
  });

  /// What the calls are on: an asset's ticker or a trader's handle.
  final String ticker;

  /// How the title names it.
  final String label;
  final bool followingOnly;
  final ValueChanged<bool> onFollowingOnly;

  /// Trader markets switch Following / Top callers instead of Following /
  /// Everyone.
  final bool traderMarket;

  /// A line under the title, e.g. that the calls are the demo's.
  final String? note;

  /// Join a caller's side; null opens the ticket at the demo's price.
  final ValueChanged<CallerPost>? onJoin;

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: VistaSpace.xl);
    Widget toggle(String text, bool on) => VistaPressable(
      onTap: () => onFollowingOnly(text == 'Following'),
      child: Text(
        text,
        style: VistaType.body.copyWith(
          color: on ? VistaColors.textPrimary : VistaColors.textMuted,
        ),
      ),
    );
    return ListenableBuilder(
      listenable: Listenable.merge([
        CallsStore.all,
        Scenario.followed,
        if (traderMarket) ...[Scenario.callReceipts, Scenario.clock],
      ]),
      builder: (context, _) {
        final total = CallsStore.callersOn(ticker).length;
        final posts = shownCallers(ticker, followingOnly: followingOnly);
        final records = {
          if (traderMarket && !followingOnly)
            for (final post in posts) post.handle: Scenario.record(post.handle),
        };
        if (records.isNotEmpty) {
          posts.sort((a, b) {
            final left = records[a.handle]!;
            final right = records[b.handle]!;
            final rate = (right.hitRatePct ?? -1).compareTo(
              left.hitRatePct ?? -1,
            );
            return rate != 0 ? rate : right.settled.compareTo(left.settled);
          });
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // No title under the tab: just Following / Everyone, on the
            // right.
            if (traderMarket)
              VistaTitleTabs(
                labels: const ['Following', 'Top callers'],
                selectedIndex: followingOnly ? 0 : 1,
                onChanged: (i) => onFollowingOnly(i == 0),
              )
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  toggle('Following', followingOnly),
                  const SizedBox(width: VistaSpace.xl),
                  toggle('Everyone', !followingOnly),
                ],
              ),
            if (note != null) ...[
              const SizedBox(height: VistaSpace.xs),
              Text(
                note!,
                style: VistaType.caption.copyWith(color: VistaColors.textMuted),
              ),
            ],
            gap,
            if (posts.isEmpty)
              // A designed empty state that points somewhere: to everyone's
              // calls when the people you follow have none, otherwise to
              // making the first one.
              followingOnly && total > 0
                  ? VistaEmptyState(
                      message: 'No one you follow has called $label yet',
                      detail: traderMarket
                          ? 'The best records on it are under Top callers.'
                          : 'Everyone else’s calls on it are one tap away.',
                      actionLabel: traderMarket
                          ? 'See top callers'
                          : 'See everyone',
                      onAction: () => onFollowingOnly(false),
                    )
                  : VistaEmptyState(
                      // On a trader's market the calls listed are other
                      // people's calls on it, not the trader's own (the
                      // header's "1 open call"), so it says whose.
                      message: traderMarket
                          ? 'No calls on the $label market yet'
                          : 'No calls on $label yet',
                      detail:
                          'Back a position with a call and it shows '
                          'here, graded when it settles.',
                      actionLabel: 'Make a call',
                      onAction: () => makeCall(context),
                    )
            else
              // The same call cards as an asset's page, on a trader market
              // too (owner, 2026-11-28); Top callers keeps its record order.
              CallerThread(
                ticker: ticker,
                posts: posts,
                onCaller: (handle) =>
                    Navigator.of(context).push(ProfileScreen.route(handle)),
                onPlay: (post) => Navigator.of(
                  context,
                ).push(CallerPlayScreen.route(post, ticker, fromMarket: true)),
                // Join their side: a copy of their call (simulated).
                onJoin:
                    onJoin ??
                    (post) => showCallOrderTicket(
                      context,
                      idea: callerPlayIdea(post, ticker),
                    ),
              ),
          ],
        );
      },
    );
  }
}

/// A backed call on a trader market as a compact row, opening the same play
/// as its chart pin. Your market's calls list uses it; the Callers panel
/// draws call cards instead.
class TraderMarketCallRow extends StatelessWidget {
  const TraderMarketCallRow({
    super.key,
    required this.ticker,
    required this.post,
    this.rank,
  });

  final String ticker;
  final CallerPost post;
  final int? rank;

  @override
  Widget build(BuildContext context) {
    final entry = MarketPrices.base(ticker) * post.entryRatio;
    final side = post.side.label.toUpperCase();
    final record = rank == null ? null : Scenario.record(post.handle);
    final detail = record != null
        ? record.rightLabel ?? 'No settled calls yet'
        : '$side at ${MarketPrices.formatDecimal(entry)} / ${post.age}';
    return VistaPressable(
      onTap: () =>
          Navigator.of(context)
              .push(CallerPlayScreen.route(post, ticker, fromMarket: true)),
      child: Container(
        constraints: const BoxConstraints(minHeight: 58),
        padding: const EdgeInsets.symmetric(vertical: VistaSpace.md),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: VistaColors.surfaceRaised)),
        ),
        child: Row(
          children: [
            if (rank case final place?) ...[
              SizedBox(
                width: 16,
                child: Text('$place', style: VistaType.monoLabel),
              ),
              const SizedBox(width: VistaSpace.sm),
            ],
            TraderAvatar(handle: post.handle, size: 38),
            const SizedBox(width: VistaSpace.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(post.handle, style: VistaType.subhead),
                  Text(detail.toUpperCase(), style: VistaType.monoLabel),
                ],
              ),
            ),
            const SizedBox(width: VistaSpace.sm),
            ValueListenableBuilder(
              valueListenable: MarketPrices.of(ticker),
              builder: (context, mark, _) {
                final pnl = post.pnlPct(entry, mark);
                final up = pnl >= Decimal.zero;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      signedPctOf(pnl),
                      style: VistaType.subhead.copyWith(
                        color: up ? VistaColors.long : VistaColors.short,
                      ),
                    ),
                    Text(
                      side,
                      style: VistaType.monoTag.copyWith(color: post.side.color),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
