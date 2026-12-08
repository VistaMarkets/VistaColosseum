import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../calls/calls_store.dart';
import '../calls/take.dart';
import '../home/home_feed.dart';
import '../home/mock_trade_idea.dart';
import '../home/replay_script.dart';
import '../home/signal_replay_chart.dart';
import '../live/live_feed.dart';
import '../share/share_actions.dart';
import '../home/trade_idea_card.dart';
import '../live/market_prices.dart';
import '../market/trader_market_screen.dart';
import '../markets/markets_mock.dart';
import '../people/trader_roster.dart';
import '../portfolio/portfolio_mock.dart';
import 'asset_trade_screen.dart';
import '../profile/profile_screen.dart';
import 'order_ticket.dart';
import 'trade_mock.dart';

/// A caller's play, opened from their post in the trade page's Callers
/// thread: the same trade card as the Home feed, for this one call, under a
/// back bar. The replay runs from their entry to the market's live price.
class CallerPlayScreen extends StatelessWidget {
  const CallerPlayScreen({
    super.key,
    required this.idea,
    this.fromMarket = false,
  });

  /// A call still open plays on the feed card; a closed one opens its
  /// settled page (Figma 658:5296). [fromMarket] when opened from the
  /// call's own market page, so Details goes back to it rather than
  /// stacking a second copy.
  static Route<void> route(
    CallerPost post,
    String ticker, {
    bool fromMarket = false,
  }) => MaterialPageRoute(
    builder: (_) => post.exited
        ? SettledCallScreen(post: post, ticker: ticker)
        : CallerPlayScreen(
            idea: callerPlayIdea(post, ticker),
            fromMarket: fromMarket,
          ),
  );

  /// Any call, from wherever it is shown: one with an order opens as
  /// [route] does, and a feed call (no order behind it) opens its own card
  /// here, never its market's page. The one way a call card opens, so the
  /// card on Explore, a profile and People can't each pick a different
  /// place (owner, 2026-12-07: a feed call's card opened the trade page).
  static Route<void> takeRoute(Take take) => take.call != null
      ? route(CallsStore.postOf(take), take.ticker)
      : MaterialPageRoute(
          builder: (_) => CallerPlayScreen(idea: HomeFeed.ideaOf(take)),
        );

  final TradeIdea idea;

  /// Opened from the call's market page: Details goes back there. Opened
  /// anywhere else (Explore, a profile, People, a notification, a link),
  /// Details opens the market (owner, 2026-12-07: it went back to Explore).
  final bool fromMarket;

  /// Details: back to the market this came from, or onto it.
  void _details(BuildContext context) {
    final navigator = Navigator.of(context);
    if (fromMarket) {
      navigator.maybePop();
      return;
    }
    navigator.push(marketRoute(idea.ticker));
  }

  /// A call's market: a trader's market for a trader's symbol, else the
  /// asset's trade page (the rule price alerts use).
  static Route<void> marketRoute(String ticker) =>
      ticker == PortfolioMock.handle || TraderRoster.of(ticker) != null
      ? TraderMarketScreen.route(ticker)
      : AssetTradeScreen.route(ticker);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            VistaTitleBar(
              title: "${idea.callerHandle}'s call",
              onBack: () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(height: VistaSpace.md),
            Expanded(
              child: TradeIdeaCard(
                idea: idea,
                onDetails: () => _details(context),
                onCaller: () =>
                    Navigator.of(context)
                        .push(ProfileScreen.route(idea.callerHandle)),
                onTrade: () => showCallOrderTicket(
                  context,
                  idea: idea,
                  onDetails: () => _details(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A Home-style trade idea for a caller's post on [ticker]: their side and
/// entry as the call, a question from their exits ("Does BTC reach $69,436
/// before $65,910?"), and a replay generated from their entry to now.
TradeIdea callerPlayIdea(CallerPost p, String ticker) {
  final entry = callerEntry(p, ticker);
  String level(Decimal ratio) =>
      MarketPrices.formatDecimal(entry * ratio, compact: true);
  final long = p.side == TradeSide.long;
  final quote = TradeMock.quotes[ticker];
  final row = MarketsMock.assets.where((m) => m.id == ticker);
  // Small, steady social counts per caller (the same every time).
  final seed = p.handle.codeUnits.fold<int>(0, (h, c) => h * 31 + c) & 0xffff;
  String count(int base) {
    final n = base + seed % base;
    return n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}k' : '$n';
  }

  return TradeIdea(
    // A closed call's replay ends at its exit, not at today's price.
    script: p.exited
        ? ReplayScript.generate(
            seed: ticker,
            callPrice: toPixels(entry),
            nowPrice: toPixels(entry * p.exitRatio!),
            side: p.side,
            age: p.age,
            whale: _whale(toPixels(p.size) * 1000),
          )
        : null,
    callerHandle: p.handle,
    exitPrice: p.exited ? entry * p.exitRatio! : null,
    exitTime: switch (p.exitAge) {
      final age? when p.exited => CallsStore.entryTime(age),
      _ => null,
    },
    age: p.age,
    side: p.side,
    ticker: ticker,
    assetName: quote?.name ?? ticker,
    coinAsset: row.isEmpty ? VistaAssets.coinPlaceholder : row.first.rowIcon,
    callPrice: entry,
    question: long
        ? 'Does $ticker reach ${level(p.takeProfit)} before '
              '${level(p.stopLoss)}?'
        : 'Does $ticker fall to ${level(p.takeProfit)} before '
              '${level(p.stopLoss)}?',
    likes: count(400),
    traders: count(120),
    whale: _whale(toPixels(p.size) * 1000),
    fills: const [
      LiveFill(VistaAssets.fillAvatar1, '2 people joined'),
      LiveFill(
        VistaAssets.fillAvatar2,
        'kaito.eth went long',
        amount: r'$300',
        side: TradeSide.long,
      ),
      LiveFill(
        VistaAssets.fillAvatar3,
        'nara shorted',
        amount: r'$150',
        side: TradeSide.short,
      ),
    ],
  );
}

/// The caller's entry on [ticker], exactly.
Decimal callerEntry(CallerPost p, String ticker) =>
    MarketPrices.shown(MarketPrices.base(ticker)) * p.entryRatio;

/// "$2.4M" or "$400k".
String _whale(double v) =>
    v >= 1e6 ? '\$${(v / 1e6).toStringAsFixed(1)}M' : '\$${(v / 1e3).round()}k';

/// A closed call, settled (Figma "users calls once clicked · settled",
/// 658:5296): the caller strip ("Entry … / Closed"), the call's words, the
/// market from entry to exit with the move as the hero, the replay ending at
/// the exit, the result, the receipt lines and Share.
///
/// The result follows the owner's rule (2026-11-19): RIGHT when the call
/// closed in profit, WRONG at a loss, DRAW at exactly its entry. Figma's
/// deadline lines ("Settled at", "ETH was $3,050 at the deadline, above
/// $3,000") are left out: a call here has no deadline or target to settle
/// on, and its footnote says the rule that does apply.
class SettledCallScreen extends StatelessWidget {
  const SettledCallScreen({
    super.key,
    required this.post,
    required this.ticker,
  });

  final CallerPost post;
  final String ticker;

  @override
  Widget build(BuildContext context) {
    final idea = callerPlayIdea(post, ticker);
    final entry = callerEntry(post, ticker);
    final exit = entry * post.exitRatio!;
    final places = MarketPrices.decimalsOf(entry);
    String usd(Decimal v) => formatUsdDecimal(v, decimals: places);
    final move = idea.movePct(exit);
    final position = post.pnlPct(entry, exit);
    final verdict = switch (move.compareTo(Decimal.zero)) {
      > 0 => ('Right', VistaColors.long),
      < 0 => ('Wrong', VistaColors.short),
      _ => ('Draw', VistaColors.textSecondary),
    };
    String signed(Decimal v, int dp) =>
        '${v >= Decimal.zero ? '+' : '−'}${v.abs().toStringAsFixed(dp)}%';

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            VistaTitleBar(
              title: "${idea.callerHandle}'s call",
              onBack: () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: VistaSpace.section),
                children: [
                  const SizedBox(height: VistaSpace.md),
                  CallerStrip(
                    idea: idea,
                    status: 'Closed',
                    onCaller: () =>
                        Navigator.of(context)
                            .push(ProfileScreen.route(idea.callerHandle)),
                  ),
                  const SizedBox(height: VistaSpace.xl),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: VistaSpace.gutter,
                    ),
                    child: Text(
                      idea.question,
                      style: VistaType.headline.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(height: VistaSpace.lg),
                  // The market, entry to exit.
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: VistaSpace.gutter,
                    ),
                    child: Row(
                      children: [
                        VistaIcon(idea.coinAsset, size: VistaSize.avatar),
                        const SizedBox(width: VistaSpace.lg),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(idea.ticker, style: VistaType.headline),
                              const SizedBox(height: VistaSpace.xxs),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  'Entry ${usd(entry)} / Exit ${usd(exit)}',
                                  style: VistaType.figures(VistaType.secondary),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: VistaSpace.md),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              signed(move, 2),
                              style: VistaType.heroDense.copyWith(
                                color: verdict.$2,
                              ),
                            ),
                            Text(
                              'entry to exit',
                              style: VistaType.secondarySmall,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: VistaSpace.md),
                  // The replay, ending at the exit. No live price: a settled
                  // call holds its last frame.
                  SizedBox(
                    height: _chartHeight,
                    child: RepaintBoundary(
                      child: SignalReplayChart(
                        script: idea.script,
                        closedLabel: 'Closed ${usd(exit)}',
                        caller: idea.callerHandle,
                      ),
                    ),
                  ),
                  const SizedBox(height: VistaSpace.xl),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: VistaSpace.gutter,
                    ),
                    child: _ResultCard(
                      word: verdict.$1,
                      colour: verdict.$2,
                      position: '${signed(position, 1)} on the position',
                      line:
                          'Closed at ${usd(exit)}, '
                          '${switch (move.compareTo(Decimal.zero)) {
                            > 0 => 'your way from',
                            < 0 => 'against the call from',
                            _ => 'level with',
                          }} the ${usd(entry)} entry',
                    ),
                  ),
                  const SizedBox(height: VistaSpace.lg),
                  _Line('Side', '${post.side.label} ${post.leverage}x'),
                  _Line('Called at', '${usd(entry)} / ${post.age} ago'),
                  _Line('Closed at', usd(exit)),
                  const SizedBox(height: VistaSpace.xl),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: VistaSpace.gutter,
                    ),
                    child: Text(
                      'A call is right when it closes in profit, and only '
                      'counts when made from a position.',
                      style: VistaType.secondary,
                    ),
                  ),
                  const SizedBox(height: VistaSpace.section),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: VistaSpace.gutter,
                    ),
                    child: VistaPillButton(
                      label: 'Share',
                      onPressed: () => shareCall(context, idea),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Figma's chart block on the settled page is about 300 tall.
  static const _chartHeight = 300.0;
}

/// RESULT: the verdict word big in its colour, the position's P/L beside
/// it, and one line on how it closed (Figma's result card).
class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.word,
    required this.colour,
    required this.position,
    required this.line,
  });

  final String word;
  final Color colour;
  final String position;
  final String line;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(VistaSpace.gutter),
      decoration: BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.circular(VistaRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('RESULT', style: VistaType.capsLabel),
          const SizedBox(height: VistaSpace.sm),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: VistaSpace.md,
            children: [
              Text(word, style: VistaType.heroDense.copyWith(color: colour)),
              Padding(
                padding: const EdgeInsets.only(bottom: VistaSpace.xs),
                child: Text(
                  position,
                  style: VistaType.figures(VistaType.bodyDense)
                      .copyWith(color: colour),
                ),
              ),
            ],
          ),
          const SizedBox(height: VistaSpace.xs),
          Text(line, style: VistaType.figures(VistaType.secondary)),
        ],
      ),
    );
  }
}

/// One receipt line: label left, value right, a hairline under it (Figma:
/// 15 Medium secondary over 15 Semibold).
class _Line extends StatelessWidget {
  const _Line(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: VistaSpace.gutter,
        vertical: VistaSpace.xl,
      ),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: VistaColors.hairline, width: 1),
        ),
      ),
      child: Row(
        children: [
          Text(
            label,
            style: VistaType.bodyDense.copyWith(
              fontWeight: FontWeight.w500,
              color: VistaColors.textSecondary,
            ),
          ),
          const SizedBox(width: VistaSpace.md),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: VistaType.figures(VistaType.bodyDense),
            ),
          ),
        ],
      ),
    );
  }
}
