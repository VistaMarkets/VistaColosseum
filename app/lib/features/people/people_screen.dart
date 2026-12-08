import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/gateway_client.dart';
import '../../api/repositories.dart';
import '../../charting/charting.dart' show groupDigits;
import '../moderation/moderation.dart';
import '../../design_system/design_system.dart';
import '../account/account_top_bar.dart';
import '../market/trader_market_mock.dart';
import '../markets/market_chart_card.dart';
import '../portfolio/series_chart.dart';
import '../profile/profile_screen.dart';
import '../profile/real_profile_screen.dart';
import '../live/market_prices.dart';
import 'follow_list_screen.dart';
import 'follow_state.dart';
import 'people_discovery.dart';
import 'people_mock.dart';
import 'people_search.dart';
import 'trader_avatar.dart';
import 'traders_repository.dart';
import 'traders_session.dart';

/// People discovery from the approved handoff, with the full trader board
/// behind its link. Search remains available from either view.
class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key, this.onNotBuilt, this.board = false});

  final ValueChanged<String>? onNotBuilt;
  final bool board;

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  /// An index into [PeopleMock.sorts].
  int _sort = 0;

  /// Top Traders (0) or Following (1), the tabs under the spotlight.
  int _list = 0;

  final _search = TextEditingController();
  late final _searchFocus = FocusNode()..addListener(_searchFocusChanged);
  String _query = '';

  /// Search is open (the bar's search icon): the field, focused, and just
  /// the results under it, as on Explore.
  bool _searching = false;

  Future<List<PersonToKnow>>? _suggestions;
  TraderRef? _exactMatch;
  bool _lookingUp = false;
  bool _lookupFailed = false;
  int _lookup = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled && TradersSession.live) {
      _suggestions ??= Repositories.traders.peopleToKnow();
    }
  }

  Future<void> _findHandle(String input) async {
    final handle = input.trim().replaceFirst(RegExp(r'^@'), '');
    if (!TradersSession.live || !isGatewayHandle(handle)) return;
    final lookup = ++_lookup;
    setState(() {
      _lookingUp = true;
      _lookupFailed = false;
    });
    TraderRef? result;
    var failed = false;
    try {
      result = (await Repositories.traders.byHandle(handle)).ref;
    } on GatewayException catch (error) {
      failed = error.status != 404;
    } catch (_) {
      failed = true;
    }
    if (!mounted || lookup != _lookup || !_searching) return;
    setState(() {
      _exactMatch = result;
      _lookingUp = false;
      _lookupFailed = failed;
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _openSearch() => setState(() => _searching = true);

  /// Tapping off an empty search closes it; with something typed the
  /// keyboard goes and the results stay to tap.
  void _searchFocusChanged() {
    if (!_searchFocus.hasFocus && _searching && _query.isEmpty) {
      setState(() => _searching = false);
    }
  }

  void _cancelSearch() {
    _lookup++;
    _search.clear();
    _searchFocus.unfocus();
    setState(() {
      _query = '';
      _exactMatch = null;
      _lookingUp = false;
      _lookupFailed = false;
      _searching = false;
    });
  }

  void _openHandle(String handle) =>
      Navigator.of(context).push(ProfileScreen.route(handle));

  void _open(PeopleTrader t, [String? heroTag]) => _openProfile(context, t);

  void _push(_PeopleList list) =>
      Navigator.of(context).push(_PeopleListPage.route(list));

  @override
  Widget build(BuildContext context) {
    final star = PeopleMock.everyone.firstWhere(
      (t) => t.handle == PeopleMock.spotlight,
    );
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        // Follow buttons and People you follow follow the follow set; an
        // account you block leaves every list.
        listenable: Listenable.merge([
          FollowState.following,
          Moderation.blocked,
          TradersSession.changes,
        ]),
        builder: (context, _) {
          // Everyone you follow, as search finds them: traders with a
          // market, callers and private accounts; never anyone blocked.
          final followed = [
            for (final r in PeopleSearch.everyone())
              if (FollowState.isFollowing(r.handle)) r,
          ];
          // The account bar (and the search field under it) stays put, as
          // on every tab; the list scrolls beneath it.
          return Column(
            children: [
              // The account bar the other tabs have, with search and the
              // bell on the right.
              if (widget.board)
                VistaTitleBar(
                  title: 'Trader rankings',
                  onBack: () => Navigator.of(context).maybePop(),
                  actions: [
                    VistaIconButton(
                      asset: VistaAssets.search,
                      semanticLabel: 'Search people',
                      onPressed: _openSearch,
                    ),
                  ],
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: VistaSpace.gutter,
                  ),
                  child: AccountTopBar(
                    onNotBuilt: widget.onNotBuilt,
                    showNotifications: true,
                    onSearch: _openSearch,
                    searchLabel: 'Search people',
                  ),
                ),
              if (_searching) _searchBar(),
              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  // Scrolls under the floating nav; the end clears it.
                  padding: EdgeInsets.only(
                    bottom:
                        VistaSpace.gutter +
                        MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    if (TradersSession.live)
                      _livePeople()
                    else if (_searching)
                      ..._results()
                    else if (!widget.board) ...[
                      const SizedBox(height: VistaSpace.lg),
                      PeopleDiscovery(
                        onBoard: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PeopleScreen(
                              board: true,
                              onNotBuilt: widget.onNotBuilt,
                            ),
                          ),
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: VistaSpace.lg),
                      if (!Moderation.isBlocked(star.handle)) ...[
                        _Spotlight(trader: star, onOpen: () => _open(star)),
                        const SizedBox(height: VistaSpace.section),
                      ],
                      // Top Traders | Following: the whole ranking, or everyone
                      // you follow; no "›" to a page of its own.
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: VistaSpace.gutter,
                        ),
                        child: VistaUnderlineTabs(
                          labels: const ['Top Traders', 'Following'],
                          selectedIndex: _list,
                          onChanged: (i) => setState(() => _list = i),
                        ),
                      ),
                      const SizedBox(height: VistaSpace.md),
                      if (_list == 0) ...[
                        VistaPillChoices(
                          labels: [for (final s in PeopleMock.sorts) s.$1],
                          selectedIndex: _sort,
                          onChanged: (i) => setState(() => _sort = i),
                        ),
                        const SizedBox(height: VistaSpace.sm),
                        ..._rows(
                          PeopleMock.ranked(
                            _unblocked(PeopleMock.top),
                            PeopleMock.sorts[_sort].$2,
                          ),
                          _open,
                          section: 'people-top',
                        ),
                      ] else if (followed.isEmpty)
                        VistaEmptyState(
                          message: 'Not following anyone yet',
                          detail: 'Follow a trader and they show up here.',
                          actionLabel: 'See Top Traders',
                          onAction: () => setState(() => _list = 0),
                        )
                      else
                        for (final (i, r) in followed.indexed) ...[
                          if (i > 0)
                            const _RowDivider(indent: _RowDivider.unranked),
                          VistaStagger(
                            group: 'people-following',
                            index: i,
                            child: switch (r.trader) {
                              final t? => _TraderRow(
                                trader: t,
                                onOpen: () => _open(t),
                              ),
                              null => _PersonRow(
                                person: r,
                                onOpen: () => _openHandle(r.handle),
                              ),
                            },
                          ),
                        ],
                      const SizedBox(height: VistaSpace.section),
                      _SectionHead(
                        title: 'Rising Traders',
                        onMore: () => _push(_PeopleList.rising),
                      ),
                      const SizedBox(height: VistaSpace.md),
                      _CardRail(
                        traders: _unblocked(PeopleMock.rising),
                        onOpen: _open,
                        section: 'people-rising',
                      ),
                      const VistaFinePrint.pastResults(),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// The open search field, focused, Cancel beside it (as on Explore).
  Widget _searchBar() => Padding(
    padding: const EdgeInsets.fromLTRB(
      VistaSpace.gutter,
      VistaSpace.lg,
      VistaSpace.gutter,
      VistaSpace.md,
    ),
    child: Row(
      children: [
        Expanded(
          child: VistaSearchField(
            hint: 'Search people',
            controller: _search,
            focusNode: _searchFocus,
            autofocus: true,
            onChanged: (q) => setState(() {
              _lookup++;
              _query = q;
              _exactMatch = null;
              _lookingUp = false;
              _lookupFailed = false;
            }),
            onSubmitted: _findHandle,
          ),
        ),
        const SizedBox(width: VistaSpace.md),
        VistaPressable(
          onTap: _cancelSearch,
          child: SizedBox(
            height: VistaSize.tapTarget,
            child: Center(
              child: Text(
                'Cancel',
                style: VistaType.body.copyWith(color: VistaColors.accent),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _livePeople() => FutureBuilder<List<PersonToKnow>>(
    future: _suggestions,
    builder: (context, snapshot) {
      final suggestions = snapshot.data ?? const <PersonToKnow>[];
      final listed = <String, TraderRef>{
        for (final t in TradersSession.followers.value) t.traderId: t,
        for (final t in TradersSession.following.value) t.traderId: t,
        for (final s in suggestions) s.trader.traderId: s.trader,
      };
      if (_exactMatch case final ref?) listed[ref.traderId] = ref;
      final query = _query.trim().toLowerCase().replaceFirst(RegExp(r'^@'), '');
      final real = listed.values.where(
        (t) =>
            !Moderation.isBlocked(t.handle) &&
            (query.isEmpty || t.handle.toLowerCase().contains(query)),
      );
      Widget row(TraderRef trader, {String? detail, bool follow = false}) =>
          VistaPersonRow(
            name: trader.handle,
            stats: detail ?? '',
            onPressed: () =>
                Navigator.of(context).push(RealProfileScreen.route(trader)),
            trailing: follow
                ? VistaFollowButton(
                    following: TradersSession.follows(trader),
                    onPressed: () => TradersSession.toggleFollow(trader),
                  )
                : null,
          );
      if (_searching && real.isNotEmpty) {
        return Column(children: [for (final t in real) row(t)]);
      }
      if (_lookingUp || snapshot.connectionState != ConnectionState.done) {
        return const _PeopleLoading();
      }
      if (_searching) {
        return _lookupFailed
            ? VistaEmptyState(
                message: 'Couldn’t look up this handle',
                actionLabel: 'Try again',
                onAction: () => _findHandle(_query),
              )
            : const VistaEmptyState(message: 'No matches');
      }
      if (snapshot.hasError) {
        return VistaEmptyState(
          message: 'Couldn’t load people',
          actionLabel: 'Try again',
          onAction: () => setState(
            () => _suggestions = Repositories.traders.peopleToKnow(),
          ),
        );
      }
      final visible = suggestions.where(
        (s) => !Moderation.isBlocked(s.trader.handle),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(VistaSpace.gutter),
            child: VistaWidgetCard(
              label: 'Your circle',
              child: VistaWidgetFigure(
                value: TradersSession.followingLabel,
                unit: 'following',
              ),
              onTap: () =>
                  Navigator.of(context)
                      .push(FollowListScreen.route(initialTab: 1)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
            child: Text('PEOPLE TO KNOW', style: VistaType.capsLabel),
          ),
          if (visible.isEmpty)
            const VistaEmptyState(message: 'No suggestions yet')
          else
            for (final s in visible)
              row(s.trader, detail: s.reason, follow: true),
        ],
      );
    },
  );

  /// Everyone matching the search, or "No matches" as on Explore.
  List<Widget> _results() {
    final found = PeopleSearch.match(_query);
    if (found.isEmpty) {
      return const [VistaEmptyState(message: 'No matches')];
    }
    return [
      for (final r in found)
        _SearchResult(person: r, onOpen: () => _openHandle(r.handle)),
    ];
  }
}

/// Still placeholders for the discovery sections from Figma 501:6136.
class _PeopleLoading extends StatelessWidget {
  const _PeopleLoading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(VistaSpace.gutter),
    child: VistaSkeleton(
      label: 'Loading people',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PeopleSkeletonCard(height: 100, titleWidth: 108),
          SizedBox(height: VistaSpace.section),
          Align(
            alignment: Alignment.centerLeft,
            child: VistaSkeletonBar(width: 115, height: 10),
          ),
          SizedBox(height: VistaSpace.sm),
          VistaSkeletonRow(),
          VistaSkeletonRow(),
          VistaSkeletonRow(),
          SizedBox(height: VistaSpace.gutter),
          Row(
            children: [
              Expanded(child: _PeopleSkeletonCard(height: 108, titleWidth: 74)),
              SizedBox(width: VistaSpace.lg),
              Expanded(child: _PeopleSkeletonCard(height: 108, titleWidth: 90)),
            ],
          ),
          SizedBox(height: VistaSpace.section),
          Align(
            alignment: Alignment.centerLeft,
            child: VistaSkeletonBar(width: 110, height: 10),
          ),
          SizedBox(height: VistaSpace.md),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: _PeopleSkeletonCard(height: 194, titleWidth: 105),
              ),
              SizedBox(width: VistaSpace.lg),
              Expanded(
                flex: 2,
                child: _PeopleSkeletonCard(height: 194, titleWidth: 82),
              ),
            ],
          ),
          SizedBox(height: VistaSpace.section),
          Align(
            alignment: Alignment.centerLeft,
            child: VistaSkeletonBar(width: 140, height: 10),
          ),
          VistaSkeletonRow(),
          VistaSkeletonRow(),
          VistaSkeletonRow(),
        ],
      ),
    ),
  );
}

class _PeopleSkeletonCard extends StatelessWidget {
  const _PeopleSkeletonCard({required this.height, required this.titleWidth});

  final double height, titleWidth;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    padding: const EdgeInsets.all(VistaSpace.gutter),
    decoration: BoxDecoration(
      color: VistaColors.surface,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        VistaSkeletonBar(width: titleWidth, height: 10),
        const SizedBox(height: VistaSpace.md),
        const VistaSkeletonBar(width: 64, height: 20),
        const SizedBox(height: VistaSpace.sm),
        const VistaSkeletonBar(width: 92, height: 10),
      ],
    ),
  );
}

/// The search rows use an identity and a market quote when one is available.
class _SearchResult extends StatelessWidget {
  const _SearchResult({required this.person, required this.onOpen});

  final PersonResult person;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final trader = person.trader;
    final caption =
        person.note ??
        '${groupDigits(person.followers.toDouble(), 0)} followers';
    return VistaPressable(
      onTap: onOpen,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: VistaSpace.gutter,
            vertical: 8,
          ),
          child: Row(
            children: [
              TraderAvatar(handle: person.handle, size: 44),
              const SizedBox(width: VistaSpace.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      person.handle,
                      style: VistaType.sectionDense,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(caption, style: VistaType.secondary),
                  ],
                ),
              ),
              if (trader != null) ...[
                const SizedBox(width: VistaSpace.md),
                ValueListenableBuilder(
                  valueListenable: MarketPrices.of(trader.handle),
                  builder: (context, _, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(_price(trader), style: VistaType.bodyDense),
                      Text(
                        _signed(trader.change24),
                        style: VistaType.secondary.copyWith(
                          color: vistaChangeColor(trader.change24),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// [traders] without anyone you've blocked (Terms §9).
List<PeopleTrader> _unblocked(List<PeopleTrader> traders) => [
  for (final t in traders)
    if (!Moderation.isBlocked(t.handle)) t,
];

/// Opens [t]'s profile.
void _openProfile(BuildContext context, PeopleTrader t) =>
    Navigator.of(context).push(ProfileScreen.route(t.handle));

/// Opens a trader from a list, with the picture's tag in [section].
typedef _Open = void Function(PeopleTrader t, String heroTag);

/// [traders] as ranked rows, a hairline between them.
List<Widget> _rows(
  List<PeopleTrader> traders,
  _Open onOpen, {
  required String section,
}) => [
  for (final (i, t) in traders.indexed) ...[
    if (i > 0) const _RowDivider(),
    VistaStagger(
      group: section,
      index: i,
      child: _TraderRow(
        rank: i + 1,
        trader: t,
        heroTag: '$section/${t.handle}',
        onOpen: () => onOpen(t, '$section/${t.handle}'),
      ),
    ),
  ],
];

/// Cards side by side, as tall as the tallest (taller at large text).
class _CardRail extends StatelessWidget {
  const _CardRail({
    required this.traders,
    required this.onOpen,
    required this.section,
  });

  final List<PeopleTrader> traders;
  final _Open onOpen;

  /// Where the cards are, for their pictures' tags.
  final String section;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, t) in traders.indexed) ...[
              if (i > 0) const SizedBox(width: VistaSpace.lg),
              _RisingCard(
                trader: t,
                heroTag: '$section/${t.handle}',
                onOpen: () => onOpen(t, '$section/${t.handle}'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The full lists a section's "›" opens: Rising Traders now (Top Traders
/// and Following are tabs on the page).
enum _PeopleList {
  rising('Rising Traders');

  const _PeopleList(this.title);
  final String title;
}

/// A section in full: the rising traders by their 30-day return.
class _PeopleListPage extends StatefulWidget {
  const _PeopleListPage({required this.list});

  static Route<void> route(_PeopleList list) =>
      MaterialPageRoute(builder: (_) => _PeopleListPage(list: list));

  final _PeopleList list;

  @override
  State<_PeopleListPage> createState() => _PeopleListPageState();
}

class _PeopleListPageState extends State<_PeopleListPage> {
  @override
  Widget build(BuildContext context) {
    void open(PeopleTrader t, String heroTag) => _openProfile(context, t);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([
            FollowState.following,
            Moderation.blocked,
          ]),
          builder: (context, _) {
            final traders = switch (widget.list) {
              _PeopleList.rising => [
                ..._unblocked(PeopleMock.rising),
              ]..sort((a, b) => b.return30.compareTo(a.return30)),
            };
            return ListView(
              padding: EdgeInsets.only(
                bottom:
                    VistaSpace.gutter + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                VistaTitleBar(
                  title: widget.list.title,
                  onBack: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(height: VistaSpace.sm),
                if (traders.isEmpty)
                  VistaEmptyState(
                    message: 'Not following anyone yet',
                    detail: 'Follow a trader and they show up here.',
                    actionLabel: 'Back to People',
                    onAction: () => Navigator.of(context).maybePop(),
                  )
                else ...[
                  ..._rows(
                    traders,
                    open,
                    section: 'people-list:${widget.list.name}',
                  ),
                  const VistaFinePrint.pastResults(),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// [t]'s market price as the app shows it, live.
String _price(PeopleTrader t) =>
    MarketPrices.formatDecimal(MarketPrices.of(t.handle).value);

/// "+286.4%", "−3.1%".
String _signed(double pct) => signedPct(pct);

/// 112000 → "112K", 2300 → "2.3K".
String _count(int n) {
  if (n < 1000) return '$n';
  final (div, unit) = n >= 1000000 ? (1e6, 'M') : (1e3, 'K');
  final v = n / div;
  final s = v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
  return '${s.replaceAll(RegExp(r'\.0$'), '')}$unit';
}

/// A trader's record as the app's small line, for rows and cards.
class _Spark extends StatelessWidget {
  const _Spark({required this.trader});

  final PeopleTrader trader;

  @override
  Widget build(BuildContext context) {
    final series = bridgeSeries(
      'people/${trader.handle}',
      100,
      100 * (1 + trader.return90 / 100),
      n: 24,
    );
    return SizedBox(
      width: double.infinity,
      height: 24,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: SeriesChart(focus: series, lineWidth: 1.5)),
          Positioned(
            right: -6,
            top: 0,
            child: MarketLineEndDot(up: series.last >= series.first),
          ),
        ],
      ),
    );
  }
}

/// The trader For You leads with: their art full-bleed, their 90-day return
/// top right, and who they are with Follow along the bottom.
class _Spotlight extends StatelessWidget {
  const _Spotlight({required this.trader, required this.onOpen});

  final PeopleTrader trader;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final t = trader;
    // Its name, figures and Follow read on their own; tapping the art
    // opens the profile.
    return VistaPressable(
      onTap: onOpen,
      child: SizedBox(
        height: 228,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(PeopleMock.spotlightArt, fit: BoxFit.cover),
            const ColoredBox(color: Color(0x33000000)),
            // A little shade at the top and foot so the return and the
            // name read on any art.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, 0.35, 0.55, 1],
                  colors: [
                    Color(0x8C000000),
                    Color(0x00000000),
                    Color(0x00000000),
                    Color(0x8C000000),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 10,
              right: VistaSpace.gutter,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _signed(t.return90),
                    style: VistaType.figures(
                      VistaType.displayLarge.copyWith(color: VistaColors.long),
                    ),
                  ),
                  Text(
                    '90D Return',
                    style: VistaType.bodyMedium.copyWith(
                      color: VistaColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: VistaSpace.gutter,
              right: VistaSpace.gutter,
              bottom: 18,
              child: Row(
                children: [
                  _Avatar(trader: t, size: 44),
                  const SizedBox(width: VistaSpace.xl),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          t.handle,
                          style: VistaType.headline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        // Their market's cap, from its live price as their
                        // profile works it out.
                        ValueListenableBuilder(
                          valueListenable: MarketPrices.of(t.handle),
                          builder: (context, price, _) => Text(
                            price == Decimal.zero
                                ? 'No market yet'
                                : '${TraderMarketMock.capFor(price)} '
                                      'market cap',
                            style: VistaType.figures(VistaType.bodyMedium)
                                .copyWith(color: VistaColors.textSecondary),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: VistaSpace.md),
                  _BigFollow(handle: t.handle),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The spotlight's Follow: the app's main-action off-white pill, grey once
/// you follow.
class _BigFollow extends StatelessWidget {
  const _BigFollow({required this.handle});

  final String handle;

  @override
  Widget build(BuildContext context) {
    final on = FollowState.isFollowing(handle);
    // Its own node, so the tappable spotlight around it doesn't swallow it.
    return Semantics(
      container: true,
      button: true,
      toggled: on,
      label: on ? 'Following $handle' : 'Follow $handle',
      excludeSemantics: true,
      child: VistaPressable(
        onTap: () {
          HapticFeedback.selectionClick();
          FollowState.toggle(handle);
        },
        child: SizedBox(
          height: VistaSize.tapTarget,
          child: Center(
            child: AnimatedContainer(
              duration: VistaMotion.state,
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 22),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? VistaColors.surfaceRaised : VistaColors.action,
                borderRadius: BorderRadius.circular(VistaRadius.pill),
              ),
              // Morphs Follow ⇄ Following, the pill easing to its width.
              child: VistaMorphLabel(
                on ? 'Following' : 'Follow',
                style: VistaType.subhead.copyWith(
                  color: on ? VistaColors.textPrimary : VistaColors.onAction,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Top Traders  ›": a section's title, the chevron opening its tab.
class _SectionHead extends StatelessWidget {
  const _SectionHead({required this.title, required this.onMore});

  final String title;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'All $title',
      excludeSemantics: true,
      child: VistaPressable(
        onTap: onMore,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
          child: SizedBox(
            height: VistaSize.tapTarget,
            child: Row(
              children: [
                Expanded(child: Text(title, style: VistaType.titleDense)),
                const Icon(
                  Icons.chevron_right,
                  color: VistaColors.textSecondary,
                  size: 26,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A ranked trader: rank (gold, silver, bronze for the top three), picture,
/// name, and their market's price over its 24-hour change, opening their
/// profile; then Follow beside it.
class _TraderRow extends StatelessWidget {
  const _TraderRow({
    this.rank,
    required this.trader,
    required this.onOpen,
    this.heroTag,
  });

  /// Its place on the board; null in search results, which aren't ranked.
  final int? rank;
  final PeopleTrader trader;
  final VoidCallback onOpen;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final t = trader;
    final rank = this.rank;
    final medal = rank != null && rank <= LeaderboardCard.medals.length
        ? LeaderboardCard.medals[rank - 1]
        : null;
    return Padding(
      padding: const EdgeInsets.only(
        left: VistaSpace.gutter,
        right: VistaSpace.gutter,
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label:
                  '${rank == null ? '' : 'Number $rank, '}${t.handle}, '
                  '${_price(t)}, ${_signed(t.change24)} today',
              excludeSemantics: true,
              child: VistaPressable(
                scale: 0.98,
                onTap: onOpen,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: VistaSpace.lg),
                  child: Row(
                    children: [
                      if (rank != null) ...[
                        SizedBox(
                          width: 20,
                          child: Text(
                            '$rank',
                            textAlign: TextAlign.center,
                            style: VistaType.figures(
                              VistaType.headline.copyWith(
                                color: medal ?? VistaColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: VistaSpace.md),
                      ],
                      vistaHero(
                        heroTag,
                        _Avatar(trader: t, size: 44, ring: medal),
                      ),
                      const SizedBox(width: VistaSpace.xl),
                      Expanded(
                        flex: 2,
                        child: Text(
                          t.handle,
                          style: VistaType.headline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: VistaSpace.md),
                      // Their market: price over its 24-hour change,
                      // scaling down rather than crowding the name.
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              ValueListenableBuilder(
                                valueListenable: MarketPrices.of(t.handle),
                                builder: (context, _, _) => VistaRollingNumber(
                                  _price(t),
                                  style: VistaType.headline,
                                ),
                              ),
                              Text(
                                _signed(t.change24),
                                style: VistaType.figures(
                                  VistaType.bodyStrong,
                                ).copyWith(color: vistaChangeColor(t.change24)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: VistaSpace.xl),
          Semantics(
            container: true,
            child: VistaFollowButton(
              following: FollowState.isFollowing(t.handle),
              onPressed: () => FollowState.toggle(t.handle),
            ),
          ),
        ],
      ),
    );
  }
}

/// Someone without a market on People, in search results: picture, name,
/// and in the market's place their record or "Private account"; then
/// Follow, as on a trader's row.
class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.person, required this.onOpen});

  final PersonResult person;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final p = person;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: '${p.handle}, ${p.note}',
              excludeSemantics: true,
              child: VistaPressable(
                scale: 0.98,
                onTap: onOpen,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: VistaSpace.lg),
                  child: Row(
                    children: [
                      TraderAvatar(handle: p.handle, size: 44),
                      const SizedBox(width: VistaSpace.xl),
                      Expanded(
                        child: Text(
                          p.handle,
                          style: VistaType.headline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: VistaSpace.md),
                      if (p.note case final note?)
                        Text(
                          note,
                          style: VistaType.bodyStrong.copyWith(
                            color: VistaColors.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: VistaSpace.xl),
          Semantics(
            container: true,
            child: VistaFollowButton(
              following: FollowState.isFollowing(p.handle),
              onPressed: () => FollowState.toggle(p.handle),
            ),
          ),
        ],
      ),
    );
  }
}

/// The hairline between rows, from the name onwards: after the rank and
/// picture on the board, after the picture alone in search results.
class _RowDivider extends StatelessWidget {
  const _RowDivider({this.indent = 100});

  /// Where the name starts.
  final double indent;

  /// Search rows have no rank: the gutter, picture and gap.
  static const unranked = VistaSpace.gutter + 44 + VistaSpace.xl;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(left: indent, right: VistaSpace.gutter),
    child: const ColoredBox(
      color: VistaColors.hairline,
      child: SizedBox(height: 1, width: double.infinity),
    ),
  );
}

/// A rising trader as a card: picture, name, 30-day return, their line,
/// followers and Follow.
class _RisingCard extends StatelessWidget {
  const _RisingCard({required this.trader, required this.onOpen, this.heroTag});

  final PeopleTrader trader;
  final VoidCallback onOpen;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final t = trader;
    return Semantics(
      button: true,
      label: '${t.handle}, ${_signed(t.return30)} over 30 days',
      child: VistaPressable(
        scale: 0.98,
        onTap: onOpen,
        child: Container(
          width: 168,
          constraints: const BoxConstraints(minHeight: 132),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: VistaColors.surface,
            borderRadius: BorderRadius.circular(VistaRadius.card),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  vistaHero(heroTag, _Avatar(trader: t, size: 40)),
                  const SizedBox(width: VistaSpace.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.handle,
                          style: VistaType.headline,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          _signed(t.return30),
                          style: VistaType.figures(
                            VistaType.headline.copyWith(
                              color: VistaColors.long,
                            ),
                          ),
                        ),
                        Text('30D Return', style: VistaType.chip),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: VistaSpace.md),
              const Spacer(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Up to 54 wide, narrower beside "Following" (wider
                        // than "Follow"); the end dot hangs 6 past it.
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 62),
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _Spark(trader: t),
                          ),
                        ),
                        const SizedBox(height: VistaSpace.xs),
                        Text(
                          '${_count(t.followers)} followers',
                          style: VistaType.meta.copyWith(
                            color: VistaColors.textMuted,
                          ),
                          maxLines: 1,
                        ),
                      ],
                    ),
                  ),
                  // Its own node, apart from the card's tap; "Following"
                  // shrinks a touch rather than overflow a narrow card.
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Semantics(
                        container: true,
                        child: VistaFollowButton(
                          following: FollowState.isFollowing(t.handle),
                          onPressed: () => FollowState.toggle(t.handle),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A trader's picture, round; ringed in [ring] when given (the top three's
/// medals). The art carries a baked-in rim, so it's cropped to the face.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.trader, required this.size, this.ring});

  final PeopleTrader trader;
  final double size;
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final d = ring == null ? size : size - 6;
    // Their photo, or without one their initial on their colour.
    final face = ClipOval(
      child: SizedBox.square(
        dimension: d,
        child: switch (trader.avatar) {
          final a? => Transform.scale(
            scale: 1.14,
            child: Image.asset(a, fit: BoxFit.cover),
          ),
          null => ColoredBox(
            color: Color(trader.color),
            child: Center(
              child: Text(
                trader.handle[0].toUpperCase(),
                style: VistaType.subhead.copyWith(fontSize: d * 0.4),
              ),
            ),
          ),
        },
      ),
    );
    if (ring == null) return face;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(1),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: ring!, width: 2),
      ),
      alignment: Alignment.center,
      child: face,
    );
  }
}
