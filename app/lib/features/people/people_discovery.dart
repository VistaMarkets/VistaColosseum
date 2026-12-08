import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../calls/call_records.dart';
import '../calls/calls_store.dart';
import '../calls/take.dart';
import '../home/home_feed.dart';
import '../live/market_prices.dart';
import '../moderation/moderation.dart';
import '../profile/profile_screen.dart';
import '../profile/trader_profile.dart';
import '../market/trader_market_screen.dart';
import '../trade/asset_trade_screen.dart';
import '../trade/caller_play_screen.dart';
import 'follow_list_screen.dart';
import 'follow_state.dart';
import 'people_mock.dart';
import 'trader_avatar.dart';

/// People discovery (Figma 566:12924). The demo uses the same calls, records
/// and follows as Home and profiles.
class PeopleDiscovery extends StatelessWidget {
  const PeopleDiscovery({super.key, required this.onBoard});

  final VoidCallback onBoard;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      CallsStore.all,
      Scenario.callReceipts,
      Scenario.clock,
      Scenario.activePersona,
      FollowState.following,
      Moderation.blocked,
    ]),
    builder: (context, _) {
      final me = Scenario.activePersona.value.handle;
      final followed = FollowState.following.value
          .where((handle) => !Moderation.isBlocked(handle))
          .toSet();
      final takes = CallsStore.all.value;
      final circleCalls = _openCircleCalls(takes, followed).toList();
      final now = Scenario.clock.value;
      final weekly = rankCallers(now, const Duration(days: 7), except: me);
      final all = weekly.isEmpty ? rankCallers(now, null, except: me) : weekly;
      final featured = !Moderation.isBlocked(PeopleMock.spotlight)
          ? PeopleMock.spotlight
          : all.firstOrNull?.handle;
      // Their call record once established, else their trading record
      // with its count; a record too short to mean anything reads as new.
      final featureRate = featured == null
          ? null
          : Scenario.record(featured).shownHitRatePct != null
          ? Scenario.record(featured).rightLabel
          : rightLabelOf(
                  TraderProfile.of(featured).settled,
                  PeopleMock.byHandle(featured)?.mostRight,
                ) ??
                Scenario.record(featured).rightLabel;
      final recommendations = all
          .where((r) => !followed.contains(r.handle))
          .take(6)
          .toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (featured != null) ...[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: VistaSpace.gutter,
              ),
              child: _CallerOfWeek(handle: featured, rate: featureRate),
            ),
            const SizedBox(height: VistaSpace.xl),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
            child: _DiscoveryHead(
              title: 'Live in your circle',
              action: circleCalls.isEmpty ? 'Following' : 'See all',
              onTap: () => circleCalls.isEmpty
                  ? Navigator.of(context)
                        .push(FollowListScreen.route(initialTab: 1))
                  : Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const _CircleCalls(),
                      ),
                    ),
            ),
          ),
          if (circleCalls.isEmpty)
            const VistaEmptyState(
              message: 'No open calls in your circle',
              detail: 'Calls from people you follow will show here.',
            )
          else
            for (final take in circleCalls.take(3)) _CircleCallRow(take: take),
          const SizedBox(height: VistaSpace.section),
          // Two cards on one row (owner, 2026-12-02): your place in your
          // circle, and where its open calls stand, per market.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
            // As tall as the taller card's content, no more (owner,
            // 2026-12-02: squares read too tall).
            child: VistaWidgetCardPair(
              left: (_) => _CircleCard(me: me, followed: followed, now: now),
              right: (w) => CircleStandingCard(
                standing: circleStanding(circleCalls),
                circle: followed.length,
                width: w,
              ),
            ),
          ),
          if (recommendations.isNotEmpty) ...[
            const SizedBox(height: VistaSpace.section),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
              child: _DiscoveryHead(title: 'People to know'),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: VistaSpace.gutter,
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, trader) in recommendations.indexed) ...[
                      if (i > 0) const SizedBox(width: VistaSpace.md),
                      _Recommendation(
                        trader: trader,
                        call: takes
                            .where((t) => t.handle == trader.handle)
                            .firstOrNull,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: VistaSpace.section),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
            child: _DiscoveryHead(
              title: weekly.isEmpty ? 'Top callers' : 'Top callers this week',
              action: 'Full board',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => _CallerBoard(
                    records: all,
                    weekly: weekly.isNotEmpty,
                    onRankings: onBoard,
                  ),
                ),
              ),
            ),
          ),
          for (final (index, trader) in all.take(3).indexed)
            _RankRow(rank: index, trader: trader),
          const SizedBox(height: VistaSpace.lg),
        ],
      );
    },
  );
}

Iterable<Take> _openCircleCalls(Iterable<Take> takes, Set<String> followed) =>
    takes.where(
      (take) =>
          followed.contains(take.handle) &&
          take.call?.exited == false &&
          !Moderation.isBlocked(take.handle),
    );

/// One market in "Where your circle stands": how many of the people you
/// follow have an open long call on it, how many a short, and who.
typedef CircleStanding = ({
  String ticker,
  List<String> longs,
  List<String> shorts,
});

/// [calls] (open calls from people you follow) added up per market: each
/// caller counts once a side, however many calls they have open there.
/// Busiest market first, then by ticker. Nothing is estimated: a market
/// shows only when someone you follow has called it.
@visibleForTesting
List<CircleStanding> circleStanding(Iterable<Take> calls) {
  final longs = <String, Set<String>>{}, shorts = <String, Set<String>>{};
  for (final t in calls) {
    final side = t.side == TradeSide.long ? longs : shorts;
    (side[t.ticker] ??= <String>{}).add(t.handle);
  }
  final tickers = {...longs.keys, ...shorts.keys};
  return [
    for (final ticker in tickers)
      (
        ticker: ticker,
        longs: [...?longs[ticker]]..sort(),
        shorts: [...?shorts[ticker]]..sort(),
      ),
  ]..sort((a, b) {
    final n = (b.longs.length + b.shorts.length).compareTo(
      a.longs.length + a.shorts.length,
    );
    return n != 0 ? n : a.ticker.compareTo(b.ticker);
  });
}

void _openProfile(BuildContext context, String handle) =>
    Navigator.of(context).push(ProfileScreen.route(handle));

class _DiscoveryHead extends StatelessWidget {
  const _DiscoveryHead({required this.title, this.action, this.onTap});

  final String title;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(title.toUpperCase(), style: VistaType.capsLabel)),
      if (action case final label?)
        VistaPressable(
          onTap: onTap,
          child: SizedBox(
            height: VistaSize.tapTarget,
            child: Center(child: Text('$label ›', style: VistaType.secondary)),
          ),
        )
      else
        const SizedBox(height: 26),
    ],
  );
}

class _CallerOfWeek extends StatelessWidget {
  const _CallerOfWeek({required this.handle, required this.rate});

  final String handle;

  /// "71% right · 84 calls" or "New · 3 settled" ([rightLabelOf]).
  final String? rate;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: VistaColors.surface,
      borderRadius: BorderRadius.circular(24),
    ),
    constraints: const BoxConstraints(minHeight: 100),
    child: Stack(
      children: [
        Positioned(
          right: 0,
          top: 4,
          child: VistaSceneFade(
            child: Image.asset(
              VistaAssets.peopleCallerWeekAscii,
              width: 222,
              height: 96,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(VistaSpace.gutter),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('CALLER OF THE WEEK', style: VistaType.capsLabel),
              const SizedBox(height: VistaSpace.sm),
              Row(
                children: [
                  Expanded(
                    child: VistaPressable(
                      onTap: () => _openProfile(context, handle),
                      child: _CallerIdentity(
                        handle: handle,
                        rate: rate,
                        size: 44,
                      ),
                    ),
                  ),
                  const SizedBox(width: VistaSpace.md),
                  _Follow(handle: handle, named: true),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _CallerIdentity extends StatelessWidget {
  const _CallerIdentity({required this.handle, this.rate, this.size = 40});

  final String handle;

  /// The record line under the name ([rightLabelOf]); none without one.
  final String? rate;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      TraderAvatar(handle: handle, size: size),
      const SizedBox(width: VistaSpace.lg),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              handle,
              style: VistaType.bodyDense,
              overflow: TextOverflow.ellipsis,
            ),
            if (rate case final v?) Text(v, style: VistaType.secondary),
          ],
        ),
      ),
    ],
  );
}

class _Follow extends StatelessWidget {
  const _Follow({
    required this.handle,
    this.named = false,
    this.expand = false,
  });

  final String handle;
  final bool named, expand;

  @override
  Widget build(BuildContext context) {
    final following = FollowState.isFollowing(handle);
    final button = VistaFollowButton(
      following: following,
      expand: expand,
      onPressed: () => FollowState.toggle(handle),
    );
    return named
        ? Semantics(
            label: '${following ? 'Following' : 'Follow'} $handle',
            button: true,
            toggled: following,
            onTap: () => FollowState.toggle(handle),
            excludeSemantics: true,
            child: button,
          )
        : button;
  }
}

class _CircleCalls extends StatelessWidget {
  const _CircleCalls();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          VistaTitleBar(
            title: 'Live in your circle',
            onBack: Navigator.of(context).pop,
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: Listenable.merge([
                CallsStore.all,
                FollowState.following,
                Moderation.blocked,
              ]),
              builder: (context, _) {
                final calls = _openCircleCalls(
                  CallsStore.all.value,
                  FollowState.following.value,
                ).toList();
                return ListView.builder(
                  itemCount: calls.isEmpty ? 1 : calls.length,
                  itemBuilder: (_, i) => calls.isEmpty
                      ? const VistaEmptyState(
                          message: 'No open calls in your circle',
                        )
                      : _CircleCallRow(take: calls[i]),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

/// One market in "Where your circle stands": the ticker, the split in
/// words ("4 long · 1 short"), and on the right the split bar
/// ([_SplitBar]), each half out of everyone you follow. Its
/// inset matches the "Live in your circle" rows above it. Opens the
/// market's trade page: the asset's, or a trader's market (owner,
/// 2026-12-02; it opened "Your circle on X", the calls behind it).
class CircleStandingRow extends StatelessWidget {
  const CircleStandingRow({super.key, required this.row, required this.circle});

  final CircleStanding row;

  /// How many people you follow: what each half of the bar is out of.
  final int circle;

  @override
  Widget build(BuildContext context) {
    final split = _split(row);
    return Semantics(
      button: true,
      label: '${_spoken(row)}, of $circle you follow',
      excludeSemantics: true,
      child: VistaPressable(
        onTap: () => Navigator.of(context).push(
          Scenario.tradable(row.ticker)
              ? AssetTradeScreen.route(row.ticker)
              : TraderMarketScreen.route(row.ticker),
        ),
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(row.ticker, style: VistaType.bodyDense),
                    Text(split, style: VistaType.secondary),
                  ],
                ),
              ),
              const SizedBox(width: VistaSpace.md),
              _SplitBar(row: row, circle: circle, dot: 8, gap: 3),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Where they stand", the square beside "Your circle": the busiest
/// markets among your circle's open calls, each a ticker and its split
/// bar, out of everyone you follow. Opens every market; with no open
/// calls, says so and opens who you follow. No Long/Short word: the bar
/// says it (owner, 2026-12-02).
class CircleStandingCard extends StatelessWidget {
  const CircleStandingCard({
    super.key,
    required this.standing,
    required this.circle,
    this.width,
  });

  final List<CircleStanding> standing;
  final int circle;

  /// The card's width, when known: decides whether a market fits on one
  /// line or puts its bar under the ticker.
  final double? width;

  /// Markets that fit the square.
  static const shown = 3;

  @override
  Widget build(BuildContext context) {
    const label = 'Where they stand';
    if (standing.isEmpty) {
      return VistaWidgetCard.empty(
        label: label,
        line: 'No open calls',
        action: 'Who you follow ›',
        onTap: () =>
            Navigator.of(context).push(FollowListScreen.route(initialTab: 1)),
      );
    }
    final rows = standing.take(shown).toList();
    return VistaWidgetCard(
      label: label,
      dense: true,
      semanticsLabel:
          '$label, of $circle you follow. '
          '${[for (final r in rows) _spoken(r)].join('. ')}',
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _CircleStandings(circle: circle),
        ),
      ),
      child: VistaSplitTable(
        cardWidth: width,
        rows: [
          for (final r in rows)
            (
              name: r.ticker,
              long: _shareOf(r, r.longs),
              short: _shareOf(r, r.shorts),
            ),
        ],
      ),
    );
  }

  /// A side's share of everyone you follow (never fewer than have called
  /// the market).
  double _shareOf(CircleStanding r, List<String> side) {
    final n = r.longs.length + r.shorts.length;
    final of = circle < n ? n : circle;
    return of == 0 ? 0 : side.length / of;
  }
}

/// Which way a market leans: more longs than shorts, more shorts, or even.
enum _Lean { long, short, split }

_Lean _leanOf(CircleStanding r) => r.longs.length > r.shorts.length
    ? _Lean.long
    : r.shorts.length > r.longs.length
    ? _Lean.short
    : _Lean.split;

/// "BTC leans long: 3 long · 1 short" — what VoiceOver says for a market.
String _spoken(CircleStanding r) => switch (_leanOf(r)) {
  _Lean.long => '${r.ticker} leans long: ${_split(r)}',
  _Lean.short => '${r.ticker} leans short: ${_split(r)}',
  _Lean.split => '${r.ticker} is split: ${_split(r)}',
};

/// "4 long · 1 short", a side left out when nobody is on it.
String _split(CircleStanding r) => [
  if (r.longs.isNotEmpty) '${r.longs.length} long',
  if (r.shorts.isNotEmpty) '${r.shorts.length} short',
].join(' · ');

/// Every market your circle has open calls on, from the square: each row
/// the split in words and as a bar, opening the calls behind it.
class _CircleStandings extends StatelessWidget {
  const _CircleStandings({required this.circle});

  final int circle;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          VistaTitleBar(
            title: 'Where your circle stands',
            onBack: Navigator.of(context).pop,
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: Listenable.merge([
                CallsStore.all,
                FollowState.following,
                Moderation.blocked,
              ]),
              builder: (context, _) {
                final followed = FollowState.following.value
                    .where((h) => !Moderation.isBlocked(h))
                    .toSet();
                final rows = circleStanding(
                  _openCircleCalls(CallsStore.all.value, followed),
                );
                if (rows.isEmpty) {
                  return const VistaEmptyState(
                    message: 'No open calls in your circle',
                  );
                }
                // No "Open calls of the N you follow" line under the title
                // (owner, 2026-12-02); VoiceOver still reads the count.
                return ListView(
                  children: [
                    for (final r in rows)
                      CircleStandingRow(row: r, circle: followed.length),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

/// How strongly your circle leans on a market: [VistaSplitDots], each
/// side out of everyone you follow (never fewer than have called it).
class _SplitBar extends StatelessWidget {
  const _SplitBar({
    required this.row,
    required this.circle,
    this.dot = 4,
    this.gap = 2,
  });

  final CircleStanding row;

  /// How many people you follow: what each side is out of.
  final int circle;
  final double dot;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final long = row.longs.length, short = row.shorts.length;
    final of = circle < long + short ? long + short : circle;
    return VistaSplitDots(
      long: of == 0 ? 0 : long / of,
      short: of == 0 ? 0 : short / of,
      dot: dot,
      gap: gap,
    );
  }
}

class _CircleCallRow extends StatelessWidget {
  const _CircleCallRow({required this.take});

  final Take take;

  @override
  Widget build(BuildContext context) {
    final idea = HomeFeed.ideaOf(take);
    return VistaPressable(
      onTap: () => Navigator.of(context).push(CallerPlayScreen.takeRoute(take)),
      child: Container(
        constraints: const BoxConstraints(minHeight: 58),
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 8),
        child: Row(
          children: [
            TraderAvatar(handle: take.handle, size: 36),
            const SizedBox(width: VistaSpace.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(take.handle, style: VistaType.bodyDense),
                  Wrap(
                    spacing: VistaSpace.md,
                    children: [
                      Text(
                        '${take.side.label.toUpperCase()} ${take.ticker}',
                        style: VistaType.secondary.copyWith(
                          color: take.side.color,
                        ),
                      ),
                      Text(
                        take.age == 'now' ? 'Now' : '${take.age} ago',
                        style: VistaType.secondary,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: VistaSpace.md),
            ValueListenableBuilder(
              valueListenable: MarketPrices.of(take.ticker),
              builder: (context, price, _) {
                final move = idea.movePct(price);
                final up = move >= Decimal.zero;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      signedPctOf(move),
                      style: VistaType.bodyDense.copyWith(
                        color: up ? VistaColors.long : VistaColors.short,
                      ),
                    ),
                    Text('since call', style: VistaType.secondary),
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

class _CircleCard extends StatelessWidget {
  const _CircleCard({
    required this.me,
    required this.followed,
    required this.now,
  });

  final String me;
  final Set<String> followed;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final circle = rankCallers(
      now,
      const Duration(days: 30),
    ).where((r) => r.handle == me || followed.contains(r.handle)).toList();
    final place = circle.indexWhere((r) => r.handle == me);
    // Compact, as is the card beside it (owner, 2026-12-02: shorter).
    return VistaWidgetCard(
      label: 'Your circle',
      dense: true,
      child: VistaWidgetFigure(
        dense: true,
        value: place < 0 ? '${followed.length}' : '#${place + 1}',
        unit: place < 0 ? 'following' : 'of ${circle.length}',
        detail: place < 0 ? 'See who you follow ›' : '30-day call record',
      ),
      onTap: () =>
          Navigator.of(context).push(FollowListScreen.route(initialTab: 1)),
    );
  }
}

class _Recommendation extends StatelessWidget {
  const _Recommendation({required this.trader, this.call});

  final CallerRecord trader;
  final Take? call;

  @override
  Widget build(BuildContext context) => Container(
    width: 230,
    constraints: const BoxConstraints(minHeight: 194),
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
    decoration: BoxDecoration(
      color: VistaColors.surface,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VistaPressable(
          onTap: () => _openProfile(context, trader.handle),
          child: _CallerIdentity(
            handle: trader.handle,
            rate: rightLabelOf(trader.settled, rightRateOf(trader)),
            size: 36,
          ),
        ),
        if (call case final post?) ...[
          const SizedBox(height: VistaSpace.lg),
          Text(
            '“${post.body}”',
            style: VistaType.secondary.copyWith(color: VistaColors.textPrimary),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ],
        const Spacer(),
        _Follow(handle: trader.handle, expand: true),
      ],
    ),
  );
}

class _CallerBoard extends StatelessWidget {
  const _CallerBoard({
    required this.records,
    required this.weekly,
    required this.onRankings,
  });

  final List<CallerRecord> records;
  final bool weekly;
  final VoidCallback onRankings;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListenableBuilder(
        listenable: Listenable.merge([
          FollowState.following,
          Moderation.blocked,
        ]),
        builder: (context, _) {
          final visible = records.where((r) => !Moderation.isBlocked(r.handle));
          return ListView(
            children: [
              VistaTitleBar(
                title: weekly ? 'Top callers this week' : 'Top callers',
                onBack: () => Navigator.of(context).maybePop(),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: VistaSpace.gutter,
                ),
                child: _DiscoveryHead(
                  title: 'Call records',
                  action: 'Trader rankings',
                  onTap: onRankings,
                ),
              ),
              if (visible.isEmpty)
                const VistaEmptyState(message: 'No settled calls yet')
              else
                for (final (i, trader) in visible.indexed)
                  _RankRow(rank: i, trader: trader),
            ],
          );
        },
      ),
    ),
  );
}

class _RankRow extends StatelessWidget {
  const _RankRow({required this.rank, required this.trader});

  final int rank;
  final CallerRecord trader;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.centerLeft,
    children: [
      if (rank < VistaAssets.peopleRankAscii.length)
        Image.asset(
          VistaAssets.peopleRankAscii[rank],
          width: 108,
          height: 50,
          excludeFromSemantics: true,
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
        child: Row(
          children: [
            SizedBox(
              width: 46,
              child: Text('${rank + 1}', style: VistaType.bodyDense),
            ),
            Expanded(
              child: VistaPressable(
                onTap: () => _openProfile(context, trader.handle),
                child: _CallerIdentity(
                  handle: trader.handle,
                  rate: rightLabelOf(trader.settled, rightRateOf(trader)),
                ),
              ),
            ),
            const SizedBox(width: VistaSpace.md),
            _Follow(handle: trader.handle),
          ],
        ),
      ),
    ],
  );
}
