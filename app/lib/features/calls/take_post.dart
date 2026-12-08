import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../home/home_feed.dart';
import '../live/market_prices.dart';
import '../trade/caller_play_screen.dart';
import '../trade/caller_thread.dart';
import '../trade/order_ticket.dart';
import 'calls_store.dart';
import 'take.dart';

/// A call as a post: the caller's words over the call card (its order, or
/// a feed call with what it carries), Join at the lower right. The one
/// call card the app shows outside the trade page's Callers: a trader's
/// Calls on their profile, and "Calls from people you follow" on Explore
/// (owner, 2026-12-02: it was a plain row there). Lifted from the profile
/// so the two stay one widget.
class TakePost extends StatelessWidget {
  const TakePost({
    super.key,
    required this.take,
    required this.avatar,
    required this.threaded,
    required this.onCaller,
  });

  final Take take;

  /// [ThreadPost.avatarSize] across.
  final Widget avatar;

  /// Draws the thread line down to the next post.
  final bool threaded;

  /// Tapping the caller's name or face.
  final VoidCallback onCaller;

  @override
  Widget build(BuildContext context) {
    final t = take;
    final post = t.call == null ? null : CallsStore.postOf(t);
    return ThreadPost(
      handle: t.handle,
      age: t.age,
      avatar: avatar,
      threaded: threaded,
      onCaller: onCaller,
      message: t.body,
      children: [
        // Every call in the same box: an order's, or a feed call's with
        // what it carries (owner, 2026-11-30: it used to have none).
        ValueListenableBuilder(
          valueListenable: MarketPrices.of(t.ticker),
          builder: (context, price, _) => post != null
              ? CallOrderCard(
                  post: post,
                  ticker: t.ticker,
                  base: MarketPrices.shown(MarketPrices.base(t.ticker)),
                  price: MarketPrices.shown(price),
                  onTap: () =>
                      Navigator.of(context)
                          .push(CallerPlayScreen.route(post, t.ticker)),
                )
              : CallOrderCard.idea(
                  idea: HomeFeed.ideaOf(t),
                  ticker: t.ticker,
                  price: MarketPrices.shown(price),
                  onTap: () =>
                      Navigator.of(context).push(CallerPlayScreen.takeRoute(t)),
                ),
        ),
        // Simulated only: joining places nothing real. An exited call has
        // nothing left to join.
        if (!(post?.exited ?? false))
          Align(
            alignment: Alignment.centerRight,
            child: VistaJoinPill(
              side: t.side,
              onTap: () => showCallOrderTicket(
                context,
                idea: HomeFeed.ideaOf(t),
                sourceCallId: t.callId,
                hasCallEntry: t.backed || t.idea != null,
              ),
            ),
          ),
      ],
    );
  }
}
