import 'dart:async';

import 'package:flutter/material.dart';

import '../calls/make_call.dart';

import '../../app_shell.dart';
import '../../core/tab_reselect.dart';
import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../account/account_top_bar.dart';
import '../calls/take.dart';
import '../profile/profile_screen.dart';
import '../market/trader_market_mock.dart';
import '../market/trader_market_screen.dart';
import '../trade/asset_trade_screen.dart';
import '../trade/order_ticket.dart';
import '../calls/calls_session.dart';
import '../calls/calls_store.dart';
import '../people/traders_session.dart';
import '../profile/real_profile_screen.dart';
import 'home_feed.dart';
import 'trade_idea_card.dart';

/// Home's For You pages: every call, ranked ([HomeFeed.forYou]). Home is
/// users' calls only; Maker suggestions are not shown here.
List<Take> get homeFeed => _forYou(CallsStore.all.value);

List<Take> _forYou(List<Take> calls) => HomeFeed.forYou(_listed(calls));

/// Calls on the user's own market (made days ago) drop out while that
/// market is a fresh listing (VC-MKT-001).
List<Take> _listed(List<Take> calls) => [
  for (final t in calls)
    if (!(t.ticker == TraderMarketMock.own && !TraderMarketMock.ownHasHistory))
      t,
];

/// Home feed (Figma 301:102, "Home · header A — caller first, aligned").
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.visible = true,
    this.onNotBuilt,
    this.onExplore,
    this.feed,
  });

  /// Whether the Home tab is showing; card animations only run while it is.
  final bool visible;

  /// Called with a feature name when a control leads somewhere not built yet.
  final ValueChanged<String>? onNotBuilt;

  /// Switches to the Explore tab (from the empty feed's Explore markets);
  /// without it, [AppShell.showExplore].
  final VoidCallback? onExplore;

  /// The calls to show; [homeFeed] unless given.
  final List<Take>? feed;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// 0 = Following, 1 = For You (where Home opens).
  int _feed = 1;

  /// Home's feed pager. The pager's key, not the controller, starts each
  /// tab at its first card.
  final _pages = PageController();

  /// The card settled on screen. Updated only when a swipe comes to rest, so
  /// the outgoing card resets off-screen and the incoming one traces in view.
  int _settledPage = 0;

  @override
  void initState() {
    super.initState();
    Scenario.followed.addListener(_onFollowedChanged);
    TabReselect.taps.addListener(_onReselect);
  }

  /// Home tapped while open: back to the first card.
  void _onReselect() {
    if (TabReselect.taps.value.$1 != AppShell.home) return;
    if (!_pages.hasClients || (_pages.page ?? 0) == 0) return;
    if (MediaQuery.disableAnimationsOf(context)) return _pages.jumpToPage(0);
    _pages.animateToPage(
      0,
      duration: VistaMotion.sheetIn,
      curve: VistaMotion.sheet,
    );
  }

  @override
  void dispose() {
    TabReselect.taps.removeListener(_onReselect);
    Scenario.followed.removeListener(_onFollowedChanged);
    _pages.dispose();
    super.dispose();
  }

  /// A follow or unfollow rebuilds Following and restarts it at its first
  /// card (the pager is keyed by the follows), so the card on screen is the
  /// one that plays, even when its cards are unchanged.
  void _onFollowedChanged() {
    if (_feed == 0) setState(() => _settledPage = 0);
  }

  /// The replay starts once the card has all but landed (within 2% of a
  /// page), not only when the scroll fully ends, so there's no dead beat
  /// after a swipe.
  bool _onScroll(ScrollNotification n) {
    final p = _pages.page;
    if (p == null) return false;
    final near = (p - p.round()).abs() < 0.02;
    if ((near || n is ScrollEndNotification) && p.round() != _settledPage) {
      setState(() => _settledPage = p.round());
    }
    return false;
  }

  /// For You: every page. Following: only the calls of traders the user
  /// follows (`Scenario.followed`, which every Follow button writes), ranked
  /// by [HomeFeed.following].
  List<Take> _feedItems(List<Take> calls) {
    final given = widget.feed;
    // Live mode: the Gateway's feeds, ranked by the server.
    if (given == null && CallsSession.live) {
      return _feed == 1
          ? CallsSession.forYou.value
          : CallsSession.following.value;
    }
    if (_feed == 1) return given ?? _forYou(calls);
    if (given == null) return HomeFeed.following(_listed(calls));
    final followed = Scenario.followed.value;
    return [
      for (final i in given)
        if (followed.contains(i.handle)) i,
    ];
  }

  /// Figma's feed tabs row: 44 tall, with Make a call at its right.
  static const _tabsRow = 44.0;

  /// A new feed starts at its top (a new pager, by its key).
  void _select(int feed) {
    if (feed == _feed) return;
    setState(() {
      _feed = feed;
      _settledPage = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    // The feed runs to the bottom of the screen, under the floating nav:
    // each card keeps its own content clear of the pill, and the next card
    // slides up through it as you swipe.
    final navSpace = MediaQuery.paddingOf(context).bottom;
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
            // Figma 424:11509: who you are and the bell, nothing else. Make a
            // call moved to the tabs row; Invite lives in Settings and
            // Portfolio.
            child: AccountTopBar(
              onNotBuilt: widget.onNotBuilt,
              showNotifications: true,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
            child: SizedBox(
              height: _tabsRow,
              child: Row(
                children: [
                  // For You first, as Figma orders them.
                  Flexible(
                    child: VistaTitleTabs(
                      labels: const ['For you', 'Following'],
                      selectedIndex: _feed == 1 ? 0 : 1,
                      onChanged: (i) => _select(i == 0 ? 1 : 0),
                    ),
                  ),
                  const SizedBox(width: VistaSpace.md),
                  const Spacer(),
                  _MakeCallPill(onTap: () => makeCall(context)),
                ],
              ),
            ),
          ),
          const SizedBox(height: VistaSpace.sm),
          Expanded(
            // Users' calls, ranked: Following or For You.
            child: ListenableBuilder(
              listenable: Listenable.merge([
                CallsStore.all,
                CallsSession.changes,
                CallsSession.problem,
                CallsSession.loaded,
              ]),
              builder: (context, _) =>
                  _feedView(_feedItems(CallsStore.all.value), navSpace),
            ),
          ),
        ],
      ),
    );
  }

  Widget _feedView(List<Take> items, double navSpace) {
    // Live, before the first read has answered: the shape of a call card
    // (Figma 500:5661), not an empty state that isn't true yet.
    if (items.isEmpty &&
        widget.feed == null &&
        CallsSession.live &&
        !CallsSession.loaded.value) {
      return const Align(
        alignment: Alignment.topCenter,
        child: VistaSkeletonCallCard(),
      );
    }
    if (items.isEmpty) {
      // Live, an empty feed after a failed read is a failure, not "nothing
      // here": say so and offer Retry, from the session's own signal.
      final failed =
          widget.feed == null &&
          CallsSession.live &&
          CallsSession.problem.value != null;
      return ListView(
        children: [
          if (failed)
            VistaEmptyState.error(
              what: 'calls',
              onRetry: () => unawaited(CallsSession.refresh()),
            )
          else if (_feed == 0)
            // Figma 506:6091, "empty / trade home feed".
            VistaEmptyState(
              message: 'You’re not following anyone',
              detail: 'Follow callers to see their calls here',
              actionLabel: 'Find people',
              onAction: () => AppShell.showPeople(context),
            )
          else
            VistaEmptyState(
              message: 'No calls to show',
              actionLabel: 'Explore markets',
              onAction: widget.onExplore ?? () => AppShell.showExplore(context),
            ),
        ],
      );
    }
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: PageView.builder(
        // A new pager per tab, and per change of follows on Following,
        // starting at its first card.
        key: ValueKey(_feed == 0 ? Scenario.followed.value : _feed),
        controller: _pages,
        scrollDirection: Axis.vertical,
        itemCount: items.length,
        itemBuilder: (context, i) {
          void goDetails(String ticker, {bool isTrader = false}) {
            Navigator.of(context).push(
              isTrader
                  ? TraderMarketScreen.route(ticker)
                  : AssetTradeScreen.route(ticker),
            );
          }

          final take = items[i];
          final idea = HomeFeed.ideaOf(take);
          // An asset opens its trade page; a trader market, the trader's
          // market page.
          void details() => goDetails(idea.ticker, isTrader: idea.traderMarket);
          return Padding(
            padding: EdgeInsets.only(bottom: navSpace),
            child: TradeIdeaCard(
              key: ValueKey(take.id),
              idea: idea,
              active: widget.visible && i == _settledPage,
              onDetails: details,
              onCaller: () => _openCaller(context, idea.callerHandle),
              // A copy carries the call it came from.
              onTrade: () => showCallOrderTicket(
                context,
                idea: idea,
                sourceCallId: take.callId,
                hasCallEntry: take.backed || take.idea != null,
                onDetails: details,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A caller's profile: a real author's when the Gateway has their profile
/// (`API_STAGED=traders`), the demo's for a demo handle. The house and a
/// real author without that switch have none to open.
void _openCaller(BuildContext context, String handle) {
  final author = CallsSession.authorOf(handle);
  if (author == null) {
    // The card shows their record, so the link opens on it.
    Navigator.of(context)
        .push(ProfileScreen.route(handle, tab: ProfileTab.record));
    return;
  }
  final ref = author.ref;
  if (ref != null && TradersSession.live) {
    Navigator.of(context).push(RealProfileScreen.route(ref));
  }
}

/// "+ Call" at the end of the tabs row (Figma "Make a call", 75 × 36, Paper
/// pill, 15 Bold ink). Drawn 36 tall inside a 44pt target. Its accessible
/// name stays "Make a call", which is what it does.
class _MakeCallPill extends StatelessWidget {
  const _MakeCallPill({required this.onTap});

  final VoidCallback onTap;

  static const _height = 36.0;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Make a call',
      excludeSemantics: true,
      child: VistaPressable(
        feel: VistaFeel.action,
        onTap: onTap,
        child: SizedBox(
          height: VistaSize.tapTarget,
          child: Center(
            child: Container(
              height: _height,
              padding: const EdgeInsets.symmetric(horizontal: VistaSpace.lg),
              decoration: BoxDecoration(
                color: VistaColors.paper,
                borderRadius: BorderRadius.circular(VistaRadius.pill),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '+',
                    style: VistaType.bodyDense.copyWith(
                      color: VistaColors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: VistaSpace.xs),
                  Text(
                    'Call',
                    style: VistaType.bodyDense.copyWith(
                      color: VistaColors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
