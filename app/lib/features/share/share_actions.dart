import 'package:decimal/decimal.dart';
import 'package:flutter/widgets.dart';

import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../home/mock_trade_idea.dart';
import '../home/home_feed.dart';
import '../calls/calls_store.dart';
import '../profile/trader_profile.dart';
import '../live/market_prices.dart';
import '../market/market_mock.dart';
import '../portfolio/portfolio_mock.dart';
import 'copy_card.dart';
import 'share_call_card.dart';
import 'share_link_card.dart';
import 'share_market_card.dart';
import 'share_profile_card.dart';
import 'system_share.dart';

/// What each Share in the app sends to the phone's share sheet: a card
/// drawn as a picture, and a line of text ending in the link.

/// A call: its card (Figma "Share card / Call") and its story ("Story /
/// Call"), and how it has moved.
Future<void> shareCall(BuildContext context, TradeIdea idea) {
  final url = callUrl(idea);
  return SystemShare.share(
    context,
    text:
        '${callTitle(idea, idea.exitPrice ?? MarketPrices.of(idea.ticker).value)}'
        '\nhttps://$url',
    card: ShareCallCard(idea: idea, link: url),
    story: ShareCallStory(idea: idea, link: url),
  );
}

/// A call's link: a short, stable code per caller and market.
String callUrl(TradeIdea idea) {
  final h = '${idea.callerHandle}/${idea.ticker}'.codeUnits.fold<int>(
    11,
    (a, c) => (a * 33 + c) & 0x3fffffff,
  );
  return 'vistamarkets.xyz/c/'
      '${h.toRadixString(36).padLeft(6, '0').substring(0, 6)}';
}

/// "kaito.eth's BTC long is up 2.10% since the call".
String callTitle(TradeIdea idea, Decimal price) {
  final pct = idea.movePct(price);
  final move = pct >= Decimal.zero
      ? 'is up ${pct.toStringAsFixed(2)}%'
      : 'is down ${pct.abs().toStringAsFixed(2)}%';
  return "${idea.callerHandle}'s ${idea.ticker} "
      '${idea.side.label.toLowerCase()} $move since the call';
}

/// A trader market, [symbol] without its \$: yours, from Make a market or
/// Your market.
Future<void> shareMarket(
  BuildContext context, {
  required String symbol,
  required int? capCents,
  String? dayChange,
  String? holders,
  List<double>? series,
}) {
  final url = 'vistamarkets.xyz/m/${symbol.toLowerCase()}';
  return SystemShare.share(
    context,
    text: 'Trade my market, \$$symbol\nhttps://$url',
    card: ShareMarketCard(
      title: '\$$symbol',
      owner: PortfolioMock.handle,
      unitPrice: capCents == null
          ? null
          : formatUnitPrice(capCents, YourMarketMock.supplyUnits),
      marketCap: capCents == null ? null : formatCap(capCents),
      change: dayChange,
      holders: holders,
      series: series,
      url: url,
    ),
  );
}

/// Someone's profile: their graded record. A live (Gateway) profile has
/// no demo record to quote, so [demoRecord] false leaves it out.
Future<void> shareProfile(
  BuildContext context,
  String handle, {
  bool demoRecord = true,
  String? bio,
  int? followers,
}) {
  final m = demoRecord ? Scenario.record(handle) : null;
  final mock = demoRecord ? TraderProfile.of(handle) : null;
  final url = profileUrl(handle);
  final take = demoRecord
      ? CallsStore.all.value
            .where((t) => t.handle == handle && t.backed)
            .firstOrNull
      : null;
  final idea = take == null ? null : HomeFeed.ideaOf(take);
  final move = idea?.movePct(idea.exitPrice ?? MarketPrices.now(idea.ticker));
  final up = move == null || move >= Decimal.zero;
  Widget art({bool story = false}) => ShareProfileCard(
    handle: handle,
    link: url,
    bio: bio ?? mock?.bio,
    record: m == null || m.settled == 0 ? null : '${m.right} of ${m.settled}',
    followers: followers == null ? mock?.followers : '$followers',
    call: take?.body,
    callMove: move == null ? null : signedPctOf(move, dp: 2),
    callUp: up,
    demoAvatar: demoRecord,
    story: story,
  );
  return SystemShare.share(
    context,
    text: m == null || m.settled == 0
        ? '$handle on Vista\nhttps://$url'
        : '$handle on Vista, ${m.right} of ${m.settled} calls right\nhttps://$url',
    card: art(),
    story: art(story: true),
  );
}

/// The same route for Copy link and Share profile.
String profileUrl(String handle) =>
    'vistamarkets.xyz/u/${Uri.encodeComponent(handle)}';

/// A copy you made: its card, and its lines as the text.
Future<void> shareCopyCard(
  BuildContext context, {
  required String copier,
  required String author,
  required String symbol,
  required int feeCents,
}) {
  return SystemShare.share(
    context,
    text:
        '${CopyCard.headline(author, symbol)}\n'
        '${CopyCard.feeLine(feeCents)}\n'
        '${CopyCard.byLine(copier)}',
    card: CopyCard(
      copier: copier,
      author: author,
      symbol: symbol,
      feeCents: feeCents,
    ),
  );
}

/// Your invite link: join Vista through you.
Future<void> shareInvite(BuildContext context, {required String link}) {
  final url = link.toLowerCase();
  final handle = Scenario.activePersona.value.handle;
  return SystemShare.share(
    context,
    text: 'Join me on Vista\nhttps://$url',
    card: ShareLinkCard(
      tag: 'INVITE',
      title: handle,
      line: 'invites you to trade on Vista',
      url: url,
    ),
  );
}
