import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../calls/calls_store.dart';
import '../calls/make_call.dart';
import '../live/live_feed.dart';
import '../portfolio/portfolio_mock.dart';
import '../portfolio/series_chart.dart';
import '../share/share_actions.dart';
import '../trade/callers_panel.dart';
import 'market_mock.dart';
import 'receipt_screens.dart';
import 'trader_market_mock.dart';

/// The user's own market, opened from Portfolio's "Your market" button
/// (Figma done 248:4318).
class YourMarketScreen extends StatefulWidget {
  const YourMarketScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const YourMarketScreen());

  @override
  State<YourMarketScreen> createState() => _YourMarketScreenState();
}

class _YourMarketScreenState extends State<YourMarketScreen> {
  int _span = PortfolioMock.defaultSpan;
  int _tab = 0;
  int _tradeFilter = 0;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    const gap = SizedBox(height: VistaSpace.xl);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ValueListenableBuilder(
              valueListenable: Scenario.ticker,
              builder: (context, ticker, _) => VistaDetailHeader(
                avatarAsset: VistaAssets.portfolioAvatar,
                title: ticker,
                subtitle: '${PortfolioMock.handle}   your market',
                onBack: () => Navigator.of(context).maybePop(),
                actionGlyph: '↗',
                actionLabel: 'Share',
                onAction: () => shareMarket(
                  context,
                  symbol: ticker,
                  capCents: Scenario.ownCapCents,
                  dayChange: Scenario.ownCapCents == null
                      ? null
                      : TraderMarketMock.change24hOf(PortfolioMock.handle),
                  series: ownCapSeries(PortfolioMock.defaultSpan),
                  holders: Scenario.ownCapHasHistory
                      ? YourMarketMock.holders
                      : null,
                ),
              ),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: Scenario.ownCap,
                builder: (context, _) {
                  final cap = Scenario.ownCapCents;
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(
                      VistaSpace.gutter,
                      VistaSpace.md,
                      VistaSpace.gutter,
                      VistaSpace.gutter,
                    ),
                    children: [
                      _marketCap(cap),
                      gap,
                      if (ownCapSeries(_span) case final s?)
                        SizedBox(
                          height: 120,
                          child: SeriesChart(focus: s, brand: true),
                        )
                      else
                        const SizedBox(height: 120),
                      gap,
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: VistaSpace.xl,
                        ),
                        child: VistaSpanSelector(
                          labels: PortfolioMock.spans,
                          selectedIndex: _span,
                          onChanged: (i) => setState(() => _span = i),
                        ),
                      ),
                      gap,
                      _fees(),
                      if (Scenario.ownCapHasHistory) ...[
                        gap,
                        VistaWidgetPair(
                          left: const VistaWidgetCard(
                            label: 'Holders',
                            child: VistaWidgetFigure(
                              value: YourMarketMock.holders,
                              detail: YourMarketMock.holdersChange,
                            ),
                          ),
                          right: const VistaWidgetCard(
                            label: 'Skew',
                            child: VistaWidgetFigure(
                              value: YourMarketMock.skew,
                              detail: 'OI ${YourMarketMock.openInterest}',
                            ),
                          ),
                        ),
                      ],
                      gap,
                      VistaTitleTabs(
                        labels: const ['Trades', 'Calls'],
                        selectedIndex: _tab,
                        onChanged: (i) => setState(() => _tab = i),
                      ),
                      VistaTabContent(
                        index: _tab,
                        child: switch (_tab) {
                          1 => _calls(),
                          _ => _trades(),
                        },
                      ),
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                VistaSpace.gutter,
                VistaSpace.lg,
                VistaSpace.gutter,
                bottomInset > 0 ? bottomInset : VistaSpace.gutter,
              ),
              child: VistaPillButton(
                label: 'Make a call',
                variant: VistaPillVariant.accent,
                onPressed: () => makeCall(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _marketCap(int? cap) {
    assert(YourMarketMock.supplyUnits % 1000000 == 0);
    const muted = VistaColors.textMuted;
    final capText = cap == null ? unavailable : formatCap(cap);

    final move = Scenario.ownCapMoveCents(_span);
    final moveText = cap == null
        ? unavailable
        : formatCapChange(cap - move, cap);
    final moveColor = cap == null
        ? muted
        : (move >= 0 ? VistaColors.long : VistaColors.short);

    final priceText = cap == null
        ? unavailable
        : '${formatUnitPrice(cap, YourMarketMock.supplyUnits)} / unit · ${YourMarketMock.supplyUnits ~/ 1000000}M supply';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Market cap', style: VistaType.subheadMuted),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            capText,
            style: cap == null
                ? VistaType.display.copyWith(color: muted)
                : VistaType.display,
          ),
        ),
        const SizedBox(height: 3),
        Wrap(
          spacing: VistaSpace.xs,
          children: [
            Text(
              moveText,
              style: VistaType.bodyMedium.copyWith(color: moveColor),
            ),
            Text(spanWindows[_span], style: VistaType.bodyMedium),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          priceText,
          style: cap == null
              ? VistaType.caption.copyWith(color: muted)
              : VistaType.caption,
        ),
      ],
    );
  }

  Widget _fees() => ListenableBuilder(
    listenable: Listenable.merge([
      Scenario.feeEntries,
      Scenario.ownCap,
      Scenario.clock,
    ]),
    builder: (context, _) {
      final bins = List.filled(7, 0);
      for (final event in Scenario.marketFees) {
        final age = Scenario.clock.value.difference(event.at);
        if (!age.isNegative && age.inDays < bins.length) {
          bins[bins.length - 1 - age.inDays] += event.amountCents;
        }
      }
      final peak = bins.reduce((a, b) => a > b ? a : b);
      final weeklyFees = bins.fold(0, (total, day) => total + day);
      return VistaPressable(
        onTap: () => Navigator.of(context).push(LedgerScreen.route()),
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(
            horizontal: VistaSpace.gutter,
            vertical: VistaSpace.md,
          ),
          decoration: BoxDecoration(
            color: VistaColors.surface,
            borderRadius: BorderRadius.circular(VistaRadius.sheet),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('FEES / 7D', style: VistaType.monoLabel),
                    const SizedBox(height: VistaSpace.xxs),
                    Wrap(
                      spacing: VistaSpace.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(formatCents(weeklyFees), style: VistaType.subhead),
                        Text('earned', style: VistaType.secondary),
                      ],
                    ),
                  ],
                ),
              ),
              if (peak > 0)
                ExcludeSemantics(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final amount in bins)
                        Padding(
                          padding: const EdgeInsets.only(left: 3),
                          child: Container(
                            width: 7,
                            height: 3 + 22 * amount / peak,
                            decoration: BoxDecoration(
                              color: amount == peak
                                  ? VistaColors.textPrimary
                                  : VistaColors.textPlaceholder,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _trades() => ListenableBuilder(
    listenable: CallsStore.all,
    builder: (context, _) {
      final posts = CallsStore.callersOn(PortfolioMock.handle).where(
        (post) =>
            _tradeFilter == 0 ||
            post.side == TradeSide.values[_tradeFilter - 1],
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VistaPillChoices(
            labels: const ['All', 'Long', 'Short'],
            selectedIndex: _tradeFilter,
            onChanged: (i) => setState(() => _tradeFilter = i),
          ),
          if (posts.isEmpty)
            const VistaEmptyState(message: 'No trades to show')
          else
            for (final post in posts)
              TraderMarketCallRow(ticker: PortfolioMock.handle, post: post),
        ],
      );
    },
  );

  Widget _calls() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      VistaSectionHead(
        title: 'RECORD',
        linkLabel: 'All receipts',
        onLink: () =>
            Navigator.of(context)
                .push(ReceiptsScreen.route(PortfolioMock.handle)),
      ),
      const TraderRecordPanel(handle: PortfolioMock.handle),
      const CallRecordList(author: PortfolioMock.handle),
    ],
  );
}
