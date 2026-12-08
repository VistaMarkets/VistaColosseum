import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../moderation/moderation.dart';
import '../moderation/moderation_menu.dart';
import '../../app_shell.dart';
import '../../charting/charting.dart';
import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../account/account_state.dart';
import '../make_market/make_market_flow.dart';
import '../calls/call_card.dart';
import '../calls/calls_store.dart';
import '../calls/take_post.dart';
import '../calls/take.dart';
import '../live/market_prices.dart';
import '../market/market_mock.dart';
import '../market/receipt_screens.dart';
import '../market/trader_market_mock.dart';
import '../market/trader_market_screen.dart';
import '../markets/markets_mock.dart';
import '../people/follow_list_screen.dart';
import '../people/follow_mock.dart';
import '../people/trader_avatar.dart';
import '../people/follow_state.dart';
import '../people/people_mock.dart';
import '../trade/caller_thread.dart';
import '../trade/trade_mock.dart' show TradeMock;
import '../portfolio/portfolio_mock.dart';
import 'edit_profile_screen.dart';
import 'play_sheet.dart';
import 'profile_mock.dart';
import '../share/share_actions.dart';
import '../notifications/push.dart';
import '../settings/settings_state.dart';
import 'trader_profile.dart';

/// [author]'s settled calls as dots, oldest to newest, the last 10 at
/// most, each in its receipt's colour (right long, wrong short). Order is
/// the store's, which lists each profile trader's calls oldest first.
/// Settled is as [Scenario.record] counts it at the clock, so the strip's
/// count is the header's Settled. With nothing settled it shows nothing.
class VerdictStrip extends StatelessWidget {
  const VerdictStrip({super.key, required this.author});

  final String author;

  @override
  Widget build(BuildContext context) {
    final at = Scenario.clock.value;
    final settled = [
      for (final c in Scenario.callReceipts.value)
        if (c.author == author &&
            switch (Scenario.outcomeAt(c, at)) {
              CallOutcome.right || CallOutcome.wrong => true,
              _ => false,
            })
          c,
    ];
    if (settled.isEmpty) return const SizedBox.shrink();
    final last = settled.length > 10
        ? settled.sublist(settled.length - 10)
        : settled;
    return Padding(
      padding: const EdgeInsets.only(bottom: VistaSpace.xl),
      child: Semantics(
        container: true,
        label: 'Last ${last.length} verdicts',
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, c) in last.indexed) ...[
              if (i > 0) const SizedBox(width: VistaSpace.xs),
              SizedBox.square(
                dimension: 10,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: c.color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Someone's profile (Figma 303:102, "Profile — maya.eth"). Shows [handle] with their own figures and market, and the
/// record and calls the store holds for them.
/// A profile's tabs, in order.
enum ProfileTab { overview, record, calls, portfolio }

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.handle,
    this.tab = ProfileTab.overview,
  });

  /// Opens [handle]'s profile on [tab]. Accounts without a market (the
  /// private ones, and anyone who only makes calls) get the same page with
  /// Calls and Record only, and their positions kept private. Slides in as
  /// a plain page: their picture doesn't fly in from the list that opened
  /// it.
  static Route<void> route(
    String handle, {
    ProfileTab tab = ProfileTab.overview,
  }) => MaterialPageRoute(
    builder: (_) => ProfileScreen(handle: handle, tab: tab),
  );

  /// Every account is private or has a market (owner, 2026-12-01): one
  /// kept private, or anyone, you included, who hasn't made a market. A
  /// private page shows calls only, never holdings.
  static bool isPrivate(String handle) =>
      privateProfiles.containsKey(handle) ||
      TraderProfile.of(handle).market == null;

  final String handle;

  /// The tab it opens on: a link about their record opens Performance.
  final ProfileTab tab;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  /// No market and positions kept private (Figma 258:407): the same page,
  /// with Calls and Record only.
  /// Read each build: making your market turns your page public.
  bool get _private => ProfileScreen.isPrivate(widget.handle);

  /// Record only for someone who has made a market (owner, 2026-11-30):
  /// without one there is no market record to show.
  bool get _hasMarket => _p.market != null;

  List<(String, Widget Function())> get _pages => _private
      ? [('Calls', _calls), if (_hasMarket) ('Record', _privateRecord)]
      : [
          ('Trades', _trades),
          ('Calls', _calls),
          if (_hasMarket) ('Record', _record),
        ];

  /// The tab asked for, found by name (a profile without a market has no
  /// Record); the first tab when it isn't there.
  late int _tab = () {
    // A private page always opens on Calls, even from a Record link.
    if (_private) return 0;
    final name = switch (widget.tab) {
      ProfileTab.overview => 'Trades',
      ProfileTab.calls => 'Calls',
      ProfileTab.record => 'Record',
      // No Portfolio tab (owner, 2026-12-01): what they hold is the
      // Holding now section above the tabs, on every tab.
      ProfileTab.portfolio => 'Trades',
    };
    final i = _pages.indexWhere((t) => t.$1 == name);
    return i < 0 ? 0 : i;
  }();
  int _tradeFilter = 0;
  int _callFilter = 0;
  int _marketSpan = 2;

  /// Scrolls the page; once the banner has gone under the buttons, a solid
  /// bar with the handle fades in behind them so they never sit on the
  /// content (they used to float over the cards below the banner).
  final _scroll = ScrollController();
  final _barShown = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  void _onScroll() {
    final top = MediaQuery.paddingOf(context).top;
    _barShown.value = _scroll.offset > _ProfileHero.height - top - _barHeight;
  }

  @override
  void dispose() {
    _scroll.dispose();
    _barShown.dispose();
    super.dispose();
  }

  /// The button row's height under the status bar.
  static const double _barHeight = VistaSpace.md * 2 + VistaSize.tapTarget;

  /// Your own profile (shows your edits).
  bool get _mine => widget.handle == PortfolioMock.handle;

  /// This trader's own figures (yours are the designed ones).
  TraderProfile get _p => TraderProfile.of(widget.handle);

  /// The same trader on the People tab, whose figures win where both have
  /// one, so the two pages agree.
  PeopleTrader? get _person => PeopleMock.byHandle(widget.handle);

  /// Their Followers (0) or Following (1), in the list Portfolio opens for
  /// yours; yours when this is your profile.
  void _openFollows(int tab, List<String> counts) => Navigator.of(context).push(
    _mine
        ? FollowListScreen.route(initialTab: tab)
        : FollowListScreen.route(
            initialTab: tab,
            handle: widget.handle,
            counts: counts,
          ),
  );

  void _openMarket() =>
      Navigator.of(context).push(TraderMarketScreen.route(widget.handle));

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    // Blocking or unblocking from the ••• menu redraws the page.
    valueListenable: Moderation.blocked,
    builder: (context, _, _) => ValueListenableBuilder(
      // So does making your market.
      valueListenable: AccountState.hasMarket,
      builder: (context, _, _) => _page(context),
    ),
  );

  Widget _page(BuildContext context) {
    final market = _p.market;
    final bottom = MediaQuery.paddingOf(context).bottom;
    // Public means a market (owner, 2026-12-01), so there is always one to
    // go to; your own private page offers to make one instead.
    final showGo = !_private;
    final offerMarket = _mine && _private;
    final symbol = market?.symbol ?? widget.handle;
    final blocked = Moderation.isBlocked(widget.handle);
    return Scaffold(
      // Their market, from anywhere on the page (owner, 2026-12-01): the
      // one action pinned under it, as "Make a call" is on your market.
      bottomNavigationBar: (showGo || offerMarket) && !blocked
          ? Padding(
              padding: EdgeInsets.fromLTRB(
                VistaSpace.gutter,
                VistaSpace.lg,
                VistaSpace.gutter,
                bottom > 0 ? bottom : VistaSpace.gutter,
              ),
              child: offerMarket
                  ? VistaPillButton(
                      label: 'Make a market',
                      variant: VistaPillVariant.accent,
                      onPressed: () =>
                          Navigator.of(context).push(MakeMarketFlow.route()),
                    )
                  : VistaPillButton(
                      label: 'Go to \$$symbol',
                      variant: VistaPillVariant.accent,
                      onPressed: _openMarket,
                    ),
            )
          : null,
      body: Stack(
        children: [
          ListView(
            controller: _scroll,
            // The pinned button takes the home indicator's room itself.
            padding: EdgeInsets.only(
              bottom: ((showGo || offerMarket) && !blocked ? 0 : bottom) + 24,
            ),
            children: [
              // Yours shows the banner you picked in Edit profile.
              ValueListenableBuilder(
                valueListenable: ProfileEdits.banner,
                builder: (context, picked, _) => _ProfileHero(
                  mine: _mine,
                  handle: widget.handle,
                  avatar: _person?.avatar,
                  banner: widget.handle == 'kaito.eth'
                      ? VistaAssets.profileKaitoBanner
                      : PeopleMock.banners[widget.handle],
                  bannerFile: _mine ? picked : null,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: VistaSpace.gutter + 1,
                ),
                child: _header(),
              ),
              const SizedBox(height: VistaSpace.section),
              // Blocked: none of their content, and the way back.
              if (Moderation.isBlocked(widget.handle))
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: VistaSpace.gutter,
                  ),
                  child: VistaEmptyState(
                    message: "You've blocked ${widget.handle}",
                    detail:
                        'Their calls and notifications are hidden '
                        "for you, and they can't interact with you.",
                    actionLabel: 'Unblock',
                    onAction: () => Moderation.unblock(widget.handle),
                  ),
                )
              else ...[
                if (_private)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: VistaSpace.gutter,
                    ),
                    child: _PrivateNotice(handle: widget.handle, mine: _mine),
                  )
                // Above the tabs, so on every tab: a profile opened on its
                // Calls still shows the market (it used to only on the
                // first).
                else if (showGo &&
                    MarketPrices.base(widget.handle) > Decimal.zero)
                  _marketCard(),
                const SizedBox(height: VistaSpace.section),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: VistaSpace.gutter,
                  ),
                  child: _network(),
                ),
                if (!_private && _p.holdings.isNotEmpty) ...[
                  const SizedBox(height: VistaSpace.lg),
                  _holdingPreview(),
                ],
                const SizedBox(height: VistaSpace.lg),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: VistaSpace.gutter,
                  ),
                  child: VistaTitleTabs(
                    labels: [for (final (label, _) in _pages) label],
                    selectedIndex: _tab,
                    onChanged: (i) => setState(() {
                      _tab = i;
                      _callFilter = 0;
                    }),
                  ),
                ),
                // Cross-fades with a small shift the way the tabs moved.
                VistaTabContent(index: _tab, child: _pages[_tab].$2()),
              ],
            ],
          ),
          // Past the banner, a solid bar with the handle behind the buttons.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: MediaQuery.paddingOf(context).top + _barHeight,
            child: ValueListenableBuilder(
              valueListenable: _barShown,
              builder: (context, shown, _) => IgnorePointer(
                child: AnimatedOpacity(
                  opacity: shown ? 1 : 0,
                  duration: VistaMotion.state,
                  curve: VistaMotion.enter,
                  child: ColoredBox(
                    color: VistaColors.background,
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: MediaQuery.paddingOf(context).top,
                      ),
                      child: Center(
                        child: Text(
                          widget.handle,
                          style: VistaType.headline.copyWith(
                            color: VistaColors.textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Back and more stay over the banner while the page scrolls.
          Positioned(
            left: VistaSpace.gutter,
            right: VistaSpace.gutter,
            top: MediaQuery.paddingOf(context).top + VistaSpace.md,
            child: Row(
              children: [
                _RoundButton(
                  label: 'Back',
                  onTap: () => Navigator.of(context).maybePop(),
                  child: const VistaIcon(
                    VistaAssets.back,
                    size: 21,
                    color: VistaColors.textPrimary,
                  ),
                ),
                const Spacer(),
                _RoundButton(
                  label: 'Share',
                  onTap: () => shareProfile(context, widget.handle),
                  child: Text(
                    '↗',
                    style: VistaType.headline.copyWith(
                      fontSize: 18,
                      color: VistaColors.textPrimary,
                    ),
                  ),
                ),
                // Someone else's: report or block them (Terms §9). Yours
                // has Share and Edit profile already, so no •••.
                if (!_mine)
                  Builder(
                    builder: (anchor) => _RoundButton(
                      label: 'More',
                      onTap: () => showModerationMenu(
                        context,
                        handle: widget.handle,
                        what: 'profile',
                        anchor: anchor,
                        onShare: () => shareProfile(context, widget.handle),
                        copyLink: 'https://${profileUrl(widget.handle)}',
                      ),
                      child: Text(
                        '•••',
                        style: VistaType.label.copyWith(
                          color: VistaColors.textPrimary,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Name and Follow, the handle, what they trade, the bio, then their
  /// numbers.
  Widget _header() {
    final private = privateProfiles[widget.handle];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: _mine
                  ? ValueListenableBuilder(
                      valueListenable: ProfileEdits.name,
                      builder: (context, name, _) =>
                          _name(name.isEmpty ? widget.handle : name),
                    )
                  : _name(widget.handle),
            ),
            const SizedBox(width: VistaSpace.md),
            if (_mine)
              _ProfilePill(
                label: 'Edit profile',
                filled: false,
                onTap: () =>
                    Navigator.of(context).push(EditProfileScreen.route()),
              )
            else
              ListenableBuilder(
                listenable: Listenable.merge([
                  FollowState.following,
                  SettingsState.notifyFrom,
                ]),
                builder: (context, _) {
                  final on = FollowState.isFollowing(widget.handle);
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Once you follow: a bell for their calls.
                      if (on) ...[
                        _CallsBell(handle: widget.handle),
                        const SizedBox(width: VistaSpace.sm),
                      ],
                      _ProfilePill(
                        label: on ? 'Following' : 'Follow',
                        filled: !on,
                        toggled: on,
                        onTap: () {
                          // Unfollowing quiets them too.
                          if (on) {
                            SettingsState.setNotifyFrom(widget.handle, false);
                          }
                          FollowState.toggle(widget.handle);
                        },
                      ),
                    ],
                  );
                },
              ),
          ],
        ),
        Text('@${widget.handle.toLowerCase()}', style: VistaType.subheadMuted),
        if (_private) ...[
          const SizedBox(height: VistaSpace.sm),
          const _PrivateChip(),
        ],
        const SizedBox(height: VistaSpace.md),
        ValueListenableBuilder(
          valueListenable: ProfileEdits.bio,
          builder: (context, bio, _) => Text(
            _mine ? bio : private?.bio ?? _p.bio,
            style: VistaType.subheadMuted.copyWith(
              fontWeight: FontWeight.w400,
              color: VistaColors.textPrimary,
              height: 22 / 15,
            ),
          ),
        ),
      ],
    );
  }

  Widget _name(String name) => Text(
    name,
    style: VistaType.titleCalm,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );

  Widget _network() => ListenableBuilder(
    listenable: Listenable.merge([
      FollowState.following,
      Scenario.callReceipts,
    ]),
    builder: (context, _) {
      final person = _person;
      final followers = person == null
          ? privateProfiles[widget.handle]?.followers ?? _p.followers
          : _compact(person.followers);
      final following =
          '${_mine ? FollowState.following.value.length : _p.following}';
      final counts = [followers, following];
      final mutuals = _mine
          ? const <String>[]
          : [
              for (final f in FollowMock.listsOf(widget.handle, 0))
                if (FollowState.isFollowing(f.handle) &&
                    !Moderation.isBlocked(f.handle))
                  f.handle,
            ];
      final record = Scenario.record(widget.handle);
      return Container(
        padding: const EdgeInsets.all(VistaSpace.gutter),
        decoration: BoxDecoration(
          color: VistaColors.surface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
            Expanded(
              child: _Stat(
                value: followers,
                label: 'Followers',
                onTap: () => _openFollows(0, counts),
              ),
            ),
            Expanded(
              child: _Stat(
                value: following,
                label: 'Following',
                onTap: () => _openFollows(1, counts),
              ),
            ),
            if (mutuals.isNotEmpty && !_private)
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 2,
                      children: [
                        for (final handle in mutuals.take(3))
                          TraderAvatar(handle: handle, size: 20),
                      ],
                    ),
                    const SizedBox(height: VistaSpace.xs),
                    Text(
                      '${mutuals.length} mutual${mutuals.length == 1 ? '' : 's'}',
                      style: VistaType.secondary,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              )
            else if (_private)
              Expanded(
                // A hit rate only once it means something; before that
                // the figure is how many were right, never a word where a
                // number goes, and the label says of how many. With
                // nothing settled it says so in a figure, "0 Calls
                // settled", not a dash that reads as missing data.
                child: _Stat(
                  value: record.shownHitRatePct != null
                      ? '${record.shownHitRatePct}%'
                      : record.settled == 0
                      ? '0'
                      : '${record.right}',
                  label: record.settled == 0
                      ? 'Calls settled'
                      : 'Right of ${record.settled}',
                ),
              ),
          ],
        ),
      );
    },
  );

  /// Market hero for visited profiles. Its quote and history are the same
  /// as the full trader market page.
  Widget _marketCard() {
    const spans = ['1H', '4H', '1D', '1W', '1M', 'ALL'];
    const durations = [
      Duration(hours: 1),
      Duration(hours: 4),
      Duration(days: 1),
      Duration(days: 7),
      Duration(days: 30),
      Duration(days: 90),
    ];
    final handle = widget.handle;
    final base = MarketPrices.base(handle);
    final fresh =
        handle == TraderMarketMock.own && !TraderMarketMock.ownHasHistory;
    final basePixels = toPixels(base);
    final sampled = fresh || base <= Decimal.zero
        ? null
        : TradeMock.pathOf(
            handle,
            last: basePixels,
            anchors: CallsStore.entriesOn(handle),
          ).candles(
            period: durations[_marketSpan] ~/ 48,
            end: TradeMock.chartEnd,
            count: 48,
          );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The way to the market is the button pinned under the page
          // (owner, 2026-12-01), not a link beside this label.
          Text('Market cap', style: VistaType.secondary),
          ValueListenableBuilder(
            valueListenable: MarketPrices.of(handle),
            builder: (context, price, _) =>
                Text(TraderMarketMock.capFor(price), style: VistaType.heroCalm),
          ),
          Text(
            '${TraderMarketMock.capChangeOf(handle)} (${TraderMarketMock.change24hOf(handle)}) past 24 hours',
            style: VistaType.secondary.copyWith(
              color: TraderMarketMock.change24hOf(handle).startsWith('−')
                  ? VistaColors.short
                  : VistaColors.long,
            ),
          ),
          const SizedBox(height: VistaSpace.md),
          VistaBrandChart(
            values: sampled == null
                ? List.filled(48, basePixels)
                : [for (final candle in sampled) candle.close],
            entry: sampled?.first.open ?? basePixels,
            height: 120,
            // A new span reshapes the line, as on Portfolio and the trade
            // page.
            morphKey: _marketSpan,
          ),
          VistaSpanSelector(
            labels: spans,
            selectedIndex: _marketSpan,
            onChanged: (i) => setState(() => _marketSpan = i),
          ),
        ],
      ),
    );
  }

  /// What they hold now, shared live: every position and then their cash,
  /// above the tabs so it stays put on every one (owner, 2026-12-01; it
  /// replaced a three-row preview and the Portfolio tab's table).
  Widget _holdingPreview() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VistaSectionHead(
          title: 'Holding now  ${_p.holdings.length}',
          note: 'Shared live',
        ),
        for (final h in _p.holdings) _holdingRow(h),
        _cashRow(),
      ],
    ),
  );

  /// Their cash, as a share of the portfolio, in a holding row's shape.
  Widget _cashRow() => Semantics(
    container: true,
    label: 'Cash, ${_p.cashPct} of the portfolio',
    excludeSemantics: true,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 32,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const VistaIcon(VistaAssets.coinCashBackground, size: 32),
                Text(
                  r'$',
                  style: VistaType.bodyStrong.copyWith(
                    color: VistaColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: VistaSpace.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Cash', style: VistaType.bodyDense),
                Text('Not in a position', style: VistaType.secondary),
              ],
            ),
          ),
          Text(_p.cashPct, style: VistaType.bodyDense),
        ],
      ),
    ),
  );

  Widget _holdingRow(Holding h) => VistaPressable(
    onTap: () =>
        Navigator.of(context)
            .push(CallReceiptScreen.forHolding(widget.handle, h)),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Row(
        children: [
          VistaIcon(
            MarketsMock.assets
                    .where((m) => m.id == h.ticker)
                    .firstOrNull
                    ?.rowIcon ??
                VistaAssets.coinPlaceholder,
            size: 32,
          ),
          const SizedBox(width: VistaSpace.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  TradeMock.quotes[h.ticker]?.name ?? h.ticker,
                  style: VistaType.bodyDense,
                ),
                Text(
                  '${h.side.label.toUpperCase()} ${h.leverage}x',
                  style: VistaType.secondary.copyWith(color: h.side.color),
                ),
              ],
            ),
          ),
          Text(
            h.pnl,
            style: VistaType.bodyDense.copyWith(
              color: h.inProfit ? VistaColors.long : VistaColors.short,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _trades() {
    final side = switch (_tradeFilter) {
      1 => TradeSide.long,
      2 => TradeSide.short,
      _ => null,
    };
    final plays = _p.plays.where((p) => side == null || p.side == side);
    final holdings = _p.holdings.where((h) => side == null || h.side == side);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _filters(
            const ['All', 'Long', 'Short'],
            _tradeFilter,
            (index) => setState(() => _tradeFilter = index),
          ),
          for (final h in holdings) _holdingRow(h),
          for (final p in plays) _playRow(p),
          if (holdings.isEmpty && plays.isEmpty)
            const VistaEmptyState(message: 'No trades to show'),
        ],
      ),
    );
  }

  Widget _filters(
    List<String> labels,
    int selected,
    ValueChanged<int> choose,
  ) => Wrap(
    spacing: VistaSpace.xs,
    children: [
      for (final (index, label) in labels.indexed)
        VistaFilterChip(
          label: label,
          selected: index == selected,
          compactTab: true,
          horizontalPadding: VistaSpace.lg,
          onPressed: () => choose(index),
        ),
    ],
  );

  /// Their finished plays, each with its P/L (open positions are on
  /// Portfolio); under them, their
  /// call record: how long it runs, the last ten verdicts, Settled and
  /// Right as the store counts them, and the record panel.
  Widget _record() {
    final plays = _p.plays;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              VistaSectionHead(title: 'PLAYS', note: '${plays.length}'),
              if (plays.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: VistaSpace.xl),
                  child: Text(
                    'Plays show up here with what they made.',
                    textAlign: TextAlign.center,
                    style: VistaType.bodyRegular.copyWith(
                      color: VistaColors.textMuted,
                    ),
                  ),
                ),
              for (final play in plays) _playRow(play),
            ],
          ),
        ),
        const SizedBox(height: VistaSpace.sectionLg),
        _verdicts(),
      ],
    );
  }

  /// A private account's record: the verdicts, then every graded call
  /// (their plays' P/L stays private).
  Widget _privateRecord() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _verdicts(finePrint: false),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
        child: CallRecordList(author: widget.handle),
      ),
      const VistaFinePrint.pastResults(),
    ],
  );

  /// Their call record: how long it runs, the last ten verdicts, Settled
  /// and Right as the store counts them, and the record panel. A private
  /// account's Record tab is just this.
  Widget _verdicts({bool finePrint = true}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder(
          valueListenable: Scenario.callReceipts,
          builder: (context, calls, _) {
            // No calls in the store, no record to show.
            if (!calls.any((c) => c.author == widget.handle)) {
              return const SizedBox.shrink();
            }
            // Dated from the trader's first call (the store lists each
            // profile trader's oldest first); with none, no line.
            final since = calls
                .where((c) => c.author == widget.handle)
                .firstOrNull
                ?.entryAt;
            return Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: VistaSpace.gutter,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  VistaSectionHead(
                    title: 'VERDICTS',
                    note: since == null ? null : 'Since $since',
                  ),
                  const SizedBox(height: VistaSpace.xl),
                  VerdictStrip(author: widget.handle),
                  _stats(Scenario.record(widget.handle)),
                  const SizedBox(height: VistaSpace.lg),
                  TraderRecordPanel(handle: widget.handle),
                ],
              ),
            );
          },
        ),
        if (finePrint) const VistaFinePrint.pastResults(),
      ],
    );
  }

  /// One play as a flush row on a hairline: the coin,
  /// ticker, side and leverage; entry → exit and when; and its P/L. Opens
  /// its detail sheet.
  Widget _playRow(ProfilePlay play) {
    final icon = MarketsMock.assets
        .where((m) => m.id == play.ticker)
        .firstOrNull
        ?.rowIcon;
    final tag = '${play.side.label.toUpperCase()} ${play.leverage}x';
    return Semantics(
      button: true,
      label: '${play.ticker}, $tag, ${play.when}, ${play.pnl}',
      excludeSemantics: true,
      child: VistaPressable(
        scale: 0.98,
        onTap: () => showPlaySheet(context, play),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: VistaColors.hairline)),
          ),
          child: Row(
            children: [
              if (icon != null)
                VistaIcon(icon, size: 34, height: 34)
              else
                VistaListRow.initial(play.ticker[0]),
              const SizedBox(width: VistaSpace.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: play.ticker),
                          TextSpan(
                            text: '  $tag',
                            style: VistaType.labelStrong.copyWith(
                              color: play.side.color,
                            ),
                          ),
                        ],
                      ),
                      style: VistaType.subhead,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${play.entry} → ${play.exit}   ${play.when}',
                      style: VistaType.label.copyWith(
                        color: VistaColors.textMuted,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: VistaSpace.lg),
              Text(
                play.pnl,
                style: VistaType.figures(VistaType.headline).copyWith(
                  color: play.inProfit ? VistaColors.long : VistaColors.short,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Settled and Right as the store counts them ([m]); followers and the
  /// market's cap are the trader's own.
  Widget _stats(RecordMetrics m) {
    final market = _p.market;
    final followers = privateProfiles[widget.handle]?.followers ?? _p.followers;
    return Row(
      children: [
        Expanded(
          child: VistaCountStat(value: '${m.settled}', label: 'Settled'),
        ),
        Expanded(
          child: VistaCountStat(value: '${m.right}', label: 'Right'),
        ),
        Expanded(
          child: VistaCountStat(
            value: followers,
            label: 'Followers',
            onPressed: () => _openFollows(0, [followers, '${_p.following}']),
          ),
        ),
        // Their market's cap; a private account's open calls instead.
        if (_private)
          Expanded(
            child: VistaCountStat(value: '${m.open}', label: 'Open calls'),
          )
        else
          Expanded(
            child: VistaCountStat(
              value: market?.cap ?? '—',
              label: 'Market',
              valueColor: market == null
                  ? VistaColors.textMuted
                  : VistaColors.accent,
              onPressed: market == null ? null : _openMarket,
            ),
          ),
      ],
    );
  }

  /// Their face on each post in their Calls thread; yours is your photo.
  Widget get _threadAvatar {
    final a = _person?.avatar;
    const size = ThreadPost.avatarSize;
    final Widget face = a == null || a.isEmpty
        ? PersonInitial(widget.handle, size: size)
        : ClipOval(
            child: Image.asset(a, width: size, height: size, fit: BoxFit.cover),
          );
    return _mine ? OwnAvatar(size: size, fallback: face) : face;
  }

  /// A call of theirs as a post in their Calls thread ([TakePost], the
  /// same call card Explore shows).
  Widget _takePost(Take t, {required bool threaded}) => TakePost(
    take: t,
    avatar: _threadAvatar,
    threaded: threaded,
    // Already on their profile.
    onCaller: () {},
  );

  /// The trader’s calls and a link to their receipts.
  Widget _calls() {
    return ListenableBuilder(
      listenable: Listenable.merge([CallsStore.all, Scenario.callReceipts]),
      builder: (context, _) {
        final takes = [
          for (final t in CallsStore.all.value)
            if (t.handle == widget.handle &&
                switch (_callFilter) {
                  1 => t.call?.exited == false,
                  2 => t.call?.exited == true,
                  _ => true,
                })
              t,
        ];
        final hasReceipts = Scenario.callReceipts.value.any(
          (c) => c.author == widget.handle,
        );
        if (takes.isEmpty && !hasReceipts && _callFilter == 0) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
            child: VistaEmptyState(
              message: 'No calls from ${widget.handle} yet',
              actionLabel: 'Explore markets',
              onAction: () => AppShell.showExplore(context),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: VistaSpace.gutter,
              ),
              child: _filters(
                const ['All', 'Open', 'Closed'],
                _callFilter,
                (index) => setState(() => _callFilter = index),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: VistaSpace.gutter,
              ),
              child: VistaSectionHead(
                title: 'CALLS',
                linkLabel: hasReceipts ? 'All receipts' : null,
                linkSize: 13,
                onLink: hasReceipts
                    ? () =>
                          Navigator.of(context)
                              .push(ReceiptsScreen.route(widget.handle))
                    : null,
              ),
            ),
            if (takes.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  VistaSpace.gutter,
                  VistaSpace.xl,
                  VistaSpace.gutter,
                  0,
                ),
                child: Text(
                  'No calls in the feed yet.',
                  style: VistaType.bodyRegular.copyWith(
                    color: VistaColors.textMuted,
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  VistaSpace.gutter,
                  VistaSpace.lg,
                  VistaSpace.gutter,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, take) in takes.indexed)
                      _takePost(take, threaded: i < takes.length - 1),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Your illustrative index chart on your own Profile, edge to edge (static
/// Figma vectors on a 402×180 box; x stretches with the screen). Other
/// traders' profiles plot their market's line instead.
class ProfileIndexChart extends StatelessWidget {
  const ProfileIndexChart({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 180,
      child: LayoutBuilder(
        builder: (context, c) {
          final sx = c.maxWidth / 402;
          Widget layer(String asset, Rect r) => Positioned(
            left: r.left * sx,
            top: r.top,
            width: r.width * sx,
            height: r.height,
            child: SvgPicture.asset(asset, fit: BoxFit.fill),
          );
          return ClipRect(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                layer(
                  VistaAssets.profileDotLattice,
                  const Rect.fromLTWH(0, 0, 402, 180),
                ),
                layer(
                  VistaAssets.profileBaseline,
                  const Rect.fromLTWH(0, 129.39, 402, 1),
                ),
                layer(
                  VistaAssets.profileClipAbove,
                  const Rect.fromLTWH(-5, -6, 412, 136.385),
                ),
                layer(
                  VistaAssets.profileClipBelow,
                  const Rect.fromLTWH(-5, 130.39, 412, 55.615),
                ),
                Positioned(
                  right: VistaSpace.gutter,
                  top: 134.39,
                  child: Text(
                    ProfileMock.openPrice,
                    style: VistaType.micro.copyWith(
                      fontWeight: FontWeight.w600,
                      color: VistaColors.textSecondary,
                    ),
                  ),
                ),
                // Live dot at the latest point (centre 8 in from the right).
                Positioned(
                  right: 1,
                  top: 5.26,
                  child: const VistaIcon(VistaAssets.markerLiveHalo, size: 14),
                ),
                Positioned(
                  right: 4.5,
                  top: 8.76,
                  child: const VistaIcon(VistaAssets.markerLive, size: 7),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// 112000 → "112K".
String _compact(int n) {
  if (n < 1000) return '$n';
  final (div, unit) = n >= 1000000 ? (1e6, 'M') : (1e3, 'K');
  final v = n / div;
  final s = v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
  return '${s.replaceAll(RegExp(r'\.0$'), '')}$unit';
}

/// The top of a profile: their banner fading into the page, and their
/// picture over its bottom edge. Without a banner of their own, one of the
/// app's wallpapers, picked steadily by handle.
class _ProfileHero extends StatelessWidget {
  const _ProfileHero({
    required this.handle,
    this.mine = false,
    this.avatar,
    this.banner,
    this.bannerFile,
  });

  final String handle;
  final String? avatar;
  final String? banner;

  /// Your own profile: your picked photo, live, over [avatar].
  final bool mine;

  /// A banner photo on the device (yours, from Edit profile), over [banner].
  final String? bannerFile;

  static const double height = 250;
  static const double _avatar = 78;

  @override
  Widget build(BuildContext context) {
    final art = banner ?? ProfileEdits.wallpaperFor(handle);
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          bannerImage(file: bannerFile, asset: art),
          // Into the page at the bottom, and a little shade at the top for
          // the status bar and buttons.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.27, 0.45, 1],
                colors: [
                  Color(0x9916171A),
                  Color(0x0016171A),
                  Color(0x0016171A),
                  VistaColors.background,
                ],
              ),
            ),
          ),
          Positioned(
            left: 14,
            bottom: 8,
            child: Container(
              width: _avatar,
              height: _avatar,
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(
                color: VistaColors.background,
                shape: BoxShape.circle,
              ),
              child: Builder(
                builder: (context) {
                  final face = ClipOval(
                    child: avatar == null
                        ? ColoredBox(
                            color: VistaColors.surface,
                            child: Center(
                              child: Text(
                                handle.isEmpty
                                    ? '?'
                                    : handle.characters.first.toUpperCase(),
                                style: VistaType.displayMedium.copyWith(
                                  color: VistaColors.textSecondary,
                                ),
                              ),
                            ),
                          )
                        // The art carries a baked-in rim; crop to the face.
                        : Transform.scale(
                            scale: 1.14,
                            child: Image.asset(avatar!, fit: BoxFit.cover),
                          ),
                  );
                  return mine
                      ? OwnAvatar(size: _avatar - 6, fallback: face)
                      : face;
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Under the handle of an account without a market.
class _PrivateChip extends StatelessWidget {
  const _PrivateChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 3, 10, 3),
      decoration: BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.circular(VistaRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const VistaIcon(VistaAssets.lockSmall, size: 9.6, height: 11.2),
          const SizedBox(width: 5),
          Text(
            'Private account',
            style: VistaType.chip.copyWith(color: VistaColors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Where a trader's market and holdings would be: why they aren't.
class _PrivateNotice extends StatelessWidget {
  const _PrivateNotice({required this.handle, this.mine = false});

  final String handle;

  /// Your own page, before you've made a market: said to you.
  final bool mine;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              VistaAssets.profilePrivateAscii,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: VistaColors.surfaceRaised,
                    shape: BoxShape.circle,
                  ),
                  child: const VistaIcon(
                    VistaAssets.lockNotice,
                    size: 13.2,
                    height: 15.4,
                  ),
                ),
                const SizedBox(width: VistaSpace.xl),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Positions are private', style: VistaType.subhead),
                      const SizedBox(height: 3),
                      Text(
                        mine
                            ? 'Make a market to share your portfolio. Your '
                                  'calls are public, and every one is graded.'
                            : "$handle hasn't listed a market or shared a "
                                  'portfolio. Their calls are public, and '
                                  'every one is graded.',
                        style: VistaType.chip.copyWith(
                          fontWeight: FontWeight.w500,
                          color: VistaColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A round control over the banner: dimmed so it reads on any art.
class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.label,
    required this.onTap,
    required this.child,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: VistaPressable(
        onTap: onTap,
        child: SizedBox.square(
          dimension: VistaSize.tapTarget,
          child: Center(
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Color(0x8C16171A),
                shape: BoxShape.circle,
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Beside Following: their calls notify you, or not. Round and grey like
/// the pill; the bell rings once it's on.
class _CallsBell extends StatelessWidget {
  const _CallsBell({required this.handle});

  final String handle;

  @override
  Widget build(BuildContext context) {
    final on = SettingsState.notifiesFrom(handle);
    void toggle() {
      SettingsState.setNotifyFrom(handle, !on);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              on
                  ? "You won't be notified of $handle's calls"
                  : "You'll be notified when $handle makes a call",
            ),
          ),
        );
      if (!on) {
        Push.askFor(context, "Get a note when $handle makes a call.");
      }
    }

    return Semantics(
      container: true,
      button: true,
      toggled: on,
      label: 'Notifications from $handle',
      onTap: toggle,
      excludeSemantics: true,
      child: VistaPressable(
        feel: VistaFeel.action,
        onTap: toggle,
        child: SizedBox.square(
          dimension: VistaSize.tapTarget,
          child: Center(
            child: AnimatedContainer(
              duration: VistaMotion.state,
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: VistaColors.surfaceRaised,
                shape: BoxShape.circle,
              ),
              child: Icon(
                on
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_none_rounded,
                size: 20,
                color: on ? VistaColors.textPrimary : VistaColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Follow (the off-white main action) or a grey pill (Following, Edit
/// profile) beside the name.
class _ProfilePill extends StatelessWidget {
  const _ProfilePill({
    required this.label,
    required this.filled,
    required this.onTap,
    this.toggled,
  });

  final String label;
  final bool filled;
  final VoidCallback onTap;
  final bool? toggled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      toggled: toggled,
      onTap: onTap,
      label: label,
      excludeSemantics: true,
      child: VistaPressable(
        feel: VistaFeel.action,
        heavy: true,
        onTap: onTap,
        child: SizedBox(
          height: VistaSize.tapTarget,
          child: Center(
            child: AnimatedContainer(
              duration: VistaMotion.state,
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 22),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: filled ? VistaColors.action : VistaColors.surfaceRaised,
                borderRadius: BorderRadius.circular(VistaRadius.pill),
              ),
              // Morphs Follow ⇄ Following, the pill easing to its width.
              child: VistaMorphLabel(
                label,
                style: VistaType.headline.copyWith(
                  color: filled
                      ? VistaColors.onAction
                      : VistaColors.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A figure over its label, left-aligned: the profile's numbers.
class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.onTap});

  final String value;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: VistaType.figures(VistaType.titleCalm),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          label,
          style: VistaType.bodyMedium.copyWith(
            color: VistaColors.textSecondary,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
    if (onTap == null) return body;
    return Semantics(
      button: true,
      label: '$value $label',
      excludeSemantics: true,
      child: VistaPressable(onTap: onTap, child: body),
    );
  }
}
