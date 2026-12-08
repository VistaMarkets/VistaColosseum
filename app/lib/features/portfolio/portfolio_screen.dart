import 'package:flutter/material.dart';

import '../../app_shell.dart';
import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../account/account_session.dart';
import '../account/account_state.dart';
import '../account/account_top_bar.dart';
import '../funding/liquid_balance.dart';
import '../live/market_prices.dart';
import '../markets/market_chart_card.dart';
import '../people/traders_session.dart';
import '../profile/profile_mock.dart';
import '../profile/receipts_screen.dart';
import 'open_order_card.dart';
import 'orders_state.dart';
import 'portfolio_mock.dart';
import 'portfolio_pager.dart';
import 'portfolio_session.dart';
import 'portfolio_widgets.dart';
import 'position_sheet.dart';
import 'trade_history.dart';

/// The Account tab's portfolio (Figma done 103:1984; with a listed market
/// 274:8209; empty 636:5423). Top to bottom, 12 apart on the 16 gutter:
/// the account bar with search and the bell; the balance with its
/// dot-matrix chart and timeframes; Your market; the cash line with
/// Deposit; the first three positions; your calls beside your network;
/// and Invite friends.
///
/// Settings, which the old bar's gear opened, is on Notifications' gear,
/// where Figma puts it. Positions' "See all ›" opens every position with
/// orders and history ([PortfolioListsScreen]).
class PortfolioScreen extends StatefulWidget {
  const PortfolioScreen({super.key, this.onNotBuilt});

  /// Called with a feature name when a control leads somewhere not built yet.
  final ValueChanged<String>? onNotBuilt;

  @override
  State<PortfolioScreen> createState() => _PortfolioScreenState();
}

class _PortfolioScreenState extends State<PortfolioScreen> {
  int _span = PortfolioMock.defaultSpan;
  final _refreshIndicator = GlobalKey<RefreshIndicatorState>();

  /// How far the timeframes' 44 tap row reaches past their 30 pills.
  static const double _rowReach = (VistaSize.tapTarget - 30) / 2;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        TradersSession.changes,
        AccountState.hasMarket,
        AccountState.ticker,
        Scenario.activePersona,
        Scenario.cashCents,
        Scenario.positions,
        PortfolioSession.summary,
        PortfolioSession.problem,
      ]),
      builder: (context, _) =>
          _page(AccountState.hasMarket.value, AccountState.ticker.value),
    );
  }

  /// The market is the creator's: the copier sees it as hers and cannot
  /// list it (ruling, Oct 12).
  bool get _isCopier => Scenario.activePersona.value == Persona.copier;

  /// Nothing in the account: no money and no positions (Figma's empty
  /// frame).
  bool get _empty =>
      PortfolioSession.balanceCents == 0 && Scenario.positions.value.isEmpty;

  String get _handle =>
      AccountSession.account.value?.displayName ??
      Scenario.activePersona.value.handle;

  Widget _page(bool hasMarket, String ticker) {
    const gutter = EdgeInsets.symmetric(horizontal: VistaSpace.gutter);
    const gap = SizedBox(height: 12);
    final market = !_isCopier || hasMarket;
    final live = PortfolioSession.live;
    final missingSummary = live && PortfolioSession.summary.value == null;
    final unavailable = live && PortfolioSession.problem.value != null;
    final list = ListView(
      physics: live ? const AlwaysScrollableScrollPhysics() : null,
      padding: EdgeInsets.only(
        bottom: VistaSpace.gutter + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (missingSummary)
          if (unavailable)
            VistaEmptyState.error(
              what: 'your portfolio',
              onRetry: () => _refreshIndicator.currentState?.show(),
            )
          else
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 24, 16, 0),
              child: _PortfolioSkeleton(),
            )
        else ...[
          if (unavailable)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                'Couldn’t refresh your portfolio. Showing the last update.',
                style: VistaType.bodyMedium.copyWith(
                  color: VistaColors.textMuted,
                ),
              ),
            ),
          // The Balance widget's own 14 on top of the page's 12.
          const SizedBox(height: 12 + 14),
          PortfolioPager(hasMarket: hasMarket, ticker: ticker, span: _span),
          // 10 to the timeframes' pills, less the 7 their 44 row adds.
          const SizedBox(height: 10 - _rowReach),
          Padding(
            padding: gutter,
            child: VistaSpanSelector(
              labels: PortfolioMock.spans,
              selectedIndex: _span,
              onChanged: (i) => setState(() => _span = i),
            ),
          ),
          // The widget's 16 under the pills and the page's 12, less the row.
          const SizedBox(height: 16 + 12 - _rowReach),
          if (market) ...[
            Padding(
              padding: gutter,
              child: PortfolioMarketCard(
                hasMarket: hasMarket,
                ticker: ticker,
                locked: _empty,
                owner: _isCopier ? Persona.creator.handle : null,
              ),
            ),
            gap,
          ],
          const Padding(padding: gutter, child: LiquidBalanceLine()),
          gap,
          Padding(
            padding: gutter,
            child: PortfolioPositions(
              onSeeAll: () =>
                  Navigator.of(context).push(PortfolioListsScreen.route()),
              onSeeAllOrders: () =>
                  Navigator.of(context)
                      .push(PortfolioListsScreen.route(initialTab: 1)),
            ),
          ),
          gap,
          Padding(
            padding: gutter,
            child: PortfolioPair(handle: _handle),
          ),
          gap,
          Padding(
            padding: gutter,
            child: PortfolioInvite(joined: !_empty),
          ),
        ],
      ],
    );
    return SafeArea(
      bottom: false,
      // The account bar stays put, as on every tab; the page scrolls under
      // the floating nav below it, and its end clears it.
      child: Column(
        children: [
          Padding(
            padding: gutter,
            child: AccountTopBar(
              onNotBuilt: widget.onNotBuilt,
              showNotifications: true,
              showSettings: true,
              // Search has no page of its own; Explore's is the app's.
              onSearch: () => AppShell.showExplore(context),
            ),
          ),
          Expanded(
            child: live
                ? RefreshIndicator.adaptive(
                    key: _refreshIndicator,
                    onRefresh: PortfolioSession.refresh,
                    child: list,
                  )
                : list,
          ),
        ],
      ),
    );
  }
}

/// Figma done 664:5806. The temporary shapes end at the three position rows.
class _PortfolioSkeleton extends StatelessWidget {
  const _PortfolioSkeleton();

  @override
  Widget build(BuildContext context) => VistaSkeleton(
    label: 'Loading portfolio',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const VistaSkeletonBar(width: 100, height: 10),
        const SizedBox(height: 10),
        const VistaSkeletonBar(width: 200, height: 40, radius: 12),
        const SizedBox(height: 18),
        const VistaSkeletonBar(
          height: 150,
          radius: 16,
          color: VistaColors.surface,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            for (var i = 0; i < PortfolioMock.spans.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              const Flexible(child: VistaSkeletonBar(width: 52, height: 30)),
            ],
          ],
        ),
        const SizedBox(height: 20),
        const VistaSkeletonBar(
          height: 96,
          radius: 24,
          color: VistaColors.surface,
        ),
        const SizedBox(height: 12),
        const VistaSkeletonBar(
          height: 58,
          radius: 24,
          color: VistaColors.surface,
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 22),
          decoration: BoxDecoration(
            color: VistaColors.surface,
            borderRadius: BorderRadius.circular(24),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              VistaSkeletonBar(width: 90, height: 10),
              SizedBox(height: 18),
              _PositionSkeletonRow(),
              SizedBox(height: 18),
              _PositionSkeletonRow(),
              SizedBox(height: 18),
              _PositionSkeletonRow(),
            ],
          ),
        ),
      ],
    ),
  );
}

class _PositionSkeletonRow extends StatelessWidget {
  const _PositionSkeletonRow();

  @override
  Widget build(BuildContext context) => const Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      VistaSkeletonCircle(size: 32),
      SizedBox(width: 10),
      Expanded(
        child: Padding(
          padding: EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              VistaSkeletonBar(width: 90, height: 12),
              SizedBox(height: 6),
              VistaSkeletonBar(width: 60, height: 10),
            ],
          ),
        ),
      ),
      Padding(
        padding: EdgeInsets.only(top: 4),
        child: VistaSkeletonBar(width: 64, height: 12),
      ),
    ],
  );
}

/// Every position, with resting orders and closed trades: the lists the
/// tab carried before the redesign, behind Positions' "See all ›".
class PortfolioListsScreen extends StatefulWidget {
  const PortfolioListsScreen({super.key, this.initialTab = 0});

  static Route<void> route({int initialTab = 0}) => MaterialPageRoute(
    builder: (_) => PortfolioListsScreen(initialTab: initialTab),
  );

  final int initialTab;

  @override
  State<PortfolioListsScreen> createState() => _PortfolioListsScreenState();
}

class _PortfolioListsScreenState extends State<PortfolioListsScreen> {
  late int _list = widget.initialTab;

  @override
  Widget build(BuildContext context) {
    const gutter = EdgeInsets.symmetric(horizontal: VistaSpace.gutter);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            VistaTitleBar(
              title: 'Positions',
              onBack: () => Navigator.of(context).maybePop(),
            ),
            Padding(
              padding: gutter,
              child: VistaUnderlineTabs(
                labels: const ['Positions', 'Orders', 'History'],
                selectedIndex: _list,
                onChanged: (i) => setState(() => _list = i),
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  VistaSpace.gutter,
                  VistaSpace.sm,
                  VistaSpace.gutter,
                  VistaSpace.gutter + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  // Cross-fades with a small shift the way the tabs moved.
                  VistaTabContent(
                    index: _list,
                    child: switch (_list) {
                      0 => _positions(),
                      1 => _openOrders(),
                      _ => _history(),
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _positions() => ValueListenableBuilder(
    valueListenable: Scenario.positions,
    builder: (context, positions, _) => _positionList(positions),
  );

  Widget _positionList(List<PortfolioPosition> positions) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (positions.isEmpty)
          VistaEmptyState(
            message: 'No positions yet',
            actionLabel: 'Explore markets',
            onAction: () => AppShell.showExplore(context),
          ),
        for (final (i, p) in positions.indexed) ...[
          const SizedBox(height: VistaSpace.sm),
          VistaStagger(
            group: 'portfolio-positions',
            index: i,
            child: VistaListRow(
              leading: p.coinAsset != null
                  ? VistaListRow.coin(p.coinAsset!)
                  : VistaListRow.initial(p.initial!),
              title: p.title,
              tag: p.tag,
              tagColor: p.side.color,
              chart: PositionLineChart(position: p),
              value: p.pnl,
              change: p.pnlPercent,
              valueColor: p.pnlColor,
              onPressed: () => showPositionSheet(context, p),
            ),
          ),
        ],
      ],
    );
  }

  /// Closed trades, newest first: what, side, exit and realised P/L. A row
  /// opens its receipt (entry, exit, result).
  Widget _history() => ValueListenableBuilder(
    valueListenable: TradeHistory.closed,
    builder: (context, trades, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (trades.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: VistaSpace.section),
            child: Text(
              'Closed trades show up here with what they made.',
              textAlign: TextAlign.center,
              style: VistaType.bodyRegular.copyWith(
                color: VistaColors.textMuted,
              ),
            ),
          ),
        for (final t in trades) ...[
          const SizedBox(height: VistaSpace.sm),
          VistaListRow(
            leading: t.coinAsset != null
                ? VistaListRow.coin(t.coinAsset!)
                : VistaListRow.initial(t.initial ?? t.title[0].toUpperCase()),
            title: t.title,
            tag: t.tag,
            tagNote: t.closed == 'now'
                ? 'closed now'
                : 'closed ${t.closed} ago',
            tagColor: t.side.color,
            value: t.pnl,
            change: t.pnlPercent,
            valueColor: t.pnlColor,
            onPressed: () => showClosedTradeReceipt(context, t),
          ),
        ],
      ],
    ),
  );

  // Open orders has no Figma design; cards follow the backend's order model.
  Widget _openOrders() {
    return ValueListenableBuilder(
      valueListenable: OrdersState.open,
      builder: (context, orders, _) => _orderList(orders),
    );
  }

  Widget _orderList(List<OpenOrder> orders) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (orders.isEmpty)
          VistaEmptyState(
            message: 'No open orders',
            actionLabel: 'Explore markets',
            onAction: () => AppShell.showExplore(context),
          ),
        for (final o in orders)
          Padding(
            key: ValueKey(o.id),
            padding: const EdgeInsets.only(top: VistaSpace.sm),
            // Real orders (live portfolio) are view-only.
            child: OpenOrderCard(
              order: o,
              onCancel: PortfolioSession.live
                  ? null
                  : () => cancelOpenOrder(context, o),
            ),
          ),
      ],
    );
  }
}

/// A closed trade's receipt (entry, exit, result), as History and the
/// asset page's Activity tab open it.
Future<void> showClosedTradeReceipt(BuildContext context, ClosedTrade t) =>
    showReceiptSheet(
      context,
      ProfileReceipt(
        rail: t.inProfit
            ? VistaAssets.railRecordRight
            : VistaAssets.railRecordWrong,
        title: '${t.title} ${t.tag}',
        side: t.side,
        entry: MarketPrices.formatDecimal(t.entry, compact: true),
        close: 'Closed ${MarketPrices.formatDecimal(t.exit, compact: true)}',
        lead: '${t.pnl}   ${t.pnlPercent}',
        leadColor: t.pnlColor,
        detail: t.closed == 'now'
            ? 'Closed just now'
            : 'Closed ${t.closed} ago',
      ),
    );
