import 'package:flutter/material.dart';

import '../../core/tab_reselect.dart';
import '../../api/repositories.dart';
import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../account/account_session.dart';
import '../assets/live_assets.dart';
import '../calls/calls_session.dart';
import '../calls/calls_store.dart';
import '../moderation/moderation.dart';
import '../people/follow_state.dart';
import '../profile/edit_profile_screen.dart';
import '../settings/settings_screen.dart';
import '../trade/asset_trade_screen.dart';
import '../watchlist/watchlist_state.dart';
import 'explore_feeds.dart';
import 'explore_markets.dart';
import 'live_explore.dart';
import 'markets_mock.dart';
import 'trader_sections.dart';

enum _ExploreTab { forYou, assets, traders }

/// Explore's For you, Assets, and Traders frames (866:5975, 872:6102,
/// 872:6206). Each category shares the account and market search header.

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  static final _traderBoardRequests = ValueNotifier<int>(0);

  static void openTraderBoard() => _traderBoardRequests.value++;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  static const _searchHint = 'Search assets and traders';

  final _scroll = ScrollController();
  final _search = TextEditingController();
  final _focus = FocusNode();
  _ExploreTab _tab = _ExploreTab.forYou;
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    ExploreScreen._traderBoardRequests.addListener(_openTraderBoard);
    TabReselect.taps.addListener(_onReselect);
  }

  /// Explore tapped while open: back to the top of the list. (1 is
  /// Explore's tab; the shell imports this screen, so not its constant.)
  void _onReselect() {
    if (TabReselect.taps.value.$1 != 1) return;
    if (!_scroll.hasClients || _scroll.offset <= 0) return;
    if (MediaQuery.disableAnimationsOf(context)) return _scroll.jumpTo(0);
    _scroll.animateTo(
      0,
      duration: VistaMotion.sheetIn,
      curve: VistaMotion.sheet,
    );
  }

  @override
  void dispose() {
    TabReselect.taps.removeListener(_onReselect);
    ExploreScreen._traderBoardRequests.removeListener(_openTraderBoard);
    _focus.dispose();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // Search stays open when the keyboard goes (a scroll or a tap off the
  // field dismisses it): its results are a list to scroll. Cancel closes it.

  void _openTraderBoard() => _select(_ExploreTab.traders);

  void _select(_ExploreTab tab) {
    _search.clear();
    _focus.unfocus();
    setState(() {
      _searching = false;
      _tab = tab;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _openAsset(MarketItem market) =>
      Navigator.of(context).push(AssetTradeScreen.route(market.id));

  Widget _header() {
    final handle =
        AccountSession.account.value?.handle ??
        Scenario.activePersona.value.handle;
    final initial = handle.characters.firstOrNull?.toUpperCase() ?? '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Row(
        children: [
          if (!_searching) ...[
            Semantics(
              button: true,
              // Your avatar opens Settings, as it does in every tab's bar.
              label: 'Settings',
              excludeSemantics: true,
              child: VistaPressable(
                onTap: () => Navigator.of(context).push(SettingsScreen.route()),
                child: SizedBox(
                  width: VistaSize.tapTarget,
                  height: VistaSize.tapTarget,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OwnAvatar(
                      size: 40,
                      fallback: Stack(
                        alignment: Alignment.center,
                        children: [
                          const VistaIcon(
                            VistaAssets.portfolioAvatar,
                            size: 40,
                          ),
                          Text(
                            initial,
                            style: VistaType.titleDense.copyWith(fontSize: 18),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: _searching
                ? VistaSearchField(
                    hint: _searchHint,
                    controller: _search,
                    focusNode: _focus,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                  )
                : Semantics(
                    label: 'Search',
                    button: true,
                    excludeSemantics: true,
                    child: VistaPressable(
                      onTap: () {
                        setState(() => _searching = true);
                        if (_scroll.hasClients) _scroll.jumpTo(0);
                      },
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: VistaColors.surface,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Row(
                          children: [
                            const VistaIcon(
                              'assets/figma/explore_search.svg',
                              size: 22,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                _searchHint,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: VistaType.bodyCalm.copyWith(
                                  color: VistaColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
          if (_searching) ...[
            const SizedBox(width: 12),
            VistaPressable(
              onTap: () => _select(_tab),
              child: SizedBox(
                height: VistaSize.tapTarget,
                child: Center(child: Text('Cancel', style: VistaType.tab)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _results() {
    final query = _search.text.trim().toLowerCase();
    final assets = rankedAssets('Movers');
    final traders = rankedTraders('Market cap');
    final matches = [
      for (final market in assets)
        if (market.id.toLowerCase().contains(query) ||
            market.fullName.toLowerCase().contains(query))
          ExploreSearchRow(market: market, onTap: () => _openAsset(market)),
      for (final market in traders)
        if (market.name.toLowerCase().contains(query) ||
            (MarketsMock.traderCards[market.id]?.symbol.toLowerCase().contains(
                  query,
                ) ??
                false))
          ExploreSearchRow(
            market: market,
            trader: true,
            onTap: () => openTraderMarket(context, market),
          ),
    ];
    return matches.isEmpty
        ? [
            Padding(
              padding: const EdgeInsets.only(top: VistaSpace.section),
              child: Center(child: Text('No matches', style: noMatchesStyle)),
            ),
          ]
        : matches;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      AccountSession.account,
      Scenario.activePersona,
      Scenario.hasMarket,
      Scenario.marketsLoadFails,
      WatchlistState.assets,
      FollowState.following,
      Moderation.blocked,
      CallsStore.all,
      CallsSession.following,
      CallsSession.forYou,
      CallsSession.loaded,
      CallsSession.problem,
      LiveAssets.figures,
      LiveAssets.venues,
      LiveAssets.catalogFailed,
      LiveAssets.catalogOffline,
      LiveExplore.rails,
    ]),
    builder: (context, _) {
      final navSpace = MediaQuery.paddingOf(context).bottom;
      final failed = Scenario.marketsLoadFails.value;
      final noCatalog =
          Repositories.assetsLive && LiveAssets.venues.value == null;
      final needsAssets = _tab != _ExploreTab.traders;
      final assets = rankedAssets('Movers');
      return SafeArea(
        bottom: false,
        child: Column(
          children: [
            _header(),
            if (!_searching)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: VistaTitleTabs(
                    labels: const ['For you', 'Assets', 'Traders'],
                    selectedIndex: _tab.index,
                    onChanged: (index) => _select(_ExploreTab.values[index]),
                    gap: 18,
                  ),
                ),
              ),
            Expanded(
              child: IndexedStack(
                index: failed ? 0 : 1,
                children: [
                  ListView(
                    children: [
                      VistaEmptyState.error(
                        what: 'markets',
                        onRetry: () => Scenario.marketsLoadFails.value = false,
                      ),
                    ],
                  ),
                  ListView(
                    controller: _scroll,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.only(bottom: navSpace + 16),
                    children: [
                      if (_searching)
                        ..._results()
                      else if (needsAssets &&
                          noCatalog &&
                          LiveAssets.catalogOffline.value)
                        Padding(
                          padding: const EdgeInsets.only(top: 137),
                          child: VistaEmptyState.offline(
                            onRetry: LiveAssets.start,
                          ),
                        )
                      else if (needsAssets &&
                          noCatalog &&
                          LiveAssets.catalogFailed.value)
                        VistaEmptyState.error(
                          what: 'markets',
                          onRetry: LiveAssets.start,
                        )
                      else if (needsAssets && noCatalog)
                        const VistaSkeletonList(
                          count: 5,
                          label: 'Loading markets',
                        )
                      else
                        ...switch (_tab) {
                          _ExploreTab.forYou => exploreForYou(
                            assets: assets,
                            onAsset: _openAsset,
                            onTraders: _openTraderBoard,
                          ),
                          _ExploreTab.assets => exploreAssets(
                            assets,
                            onOpen: _openAsset,
                          ),
                          _ExploreTab.traders => exploreTraderMarkets(),
                        },
                      if (!_searching)
                        ExploreFollowedCalls(
                          showAssets: _tab != _ExploreTab.traders,
                          showTraders: _tab != _ExploreTab.assets,
                        ),
                      if (!_searching && _tab != _ExploreTab.assets)
                        const VistaFinePrint.pastResults(),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}
