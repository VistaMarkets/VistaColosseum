import 'package:flutter/material.dart';

import '../../app_shell.dart';
import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../markets/market_chart_card.dart';
import '../portfolio/portfolio_mock.dart';
import '../home/home_feed.dart';
import '../share/share_actions.dart';
import '../trade/order_receipt.dart';
import 'calls_store.dart';
import 'take.dart';
import 'compose_take_screen.dart';

/// Make a call (Home's +, Your market): every call is backed by a
/// position, so first pick one of yours, then write the call over it. It
/// posts to the one list of calls, so Home, the asset's Callers and your
/// record all show it. With no positions, the sheet points to Explore.
Future<void> makeCall(BuildContext context) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  // The app's own messenger: a tab's may have no scaffold showing.
  final messenger = ScaffoldMessenger.of(navigator.context);
  final position = await showVistaSheet<PortfolioPosition>(
    context,
    builder: (_) => const PickPositionSheet(),
  );
  if (position == null) return;
  final take = await navigator.push(ComposeTakeScreen.route(position));
  if (take == null) return;
  CallsStore.add(take);
  messenger.hideCurrentSnackBar();
  if (!navigator.mounted) return;
  await showCallPosted(navigator.context, take: take, position: position);
}

/// The posted call's receipt (Figma done 395:4103, "confirmed posted
/// call"): POSTED in the Paper band, the side and market over the call's
/// words, the side you took and the position backing it. Done closes it;
/// Share call opens the phone's share sheet with the call's card.
///
/// Figma's "Other seat" and "Ends" rows are left out: a call has no
/// opposing seat (that was Arena's) and carries no deadline, so there is
/// nothing true to print in them.
Future<void> showCallPosted(
  BuildContext context, {
  required Take take,
  required PortfolioPosition position,
}) {
  return showVistaSheet<void>(
    context,
    color: VistaColors.background,
    builder: (sheet) {
      final nav = Navigator.of(sheet);
      return OrderReceiptSheet(
        kind: OrderReceiptKind.posted,
        bandLabel: 'Call',
        side: take.side,
        title: take.ticker,
        question: take.body,
        lines: [
          OrderReceiptLine('Your side', take.side.label),
          OrderReceiptLine(
            'Backed by',
            '${position.detail.symbol} '
                '${position.side.label.toLowerCase()} '
                '${position.leverage}x  ${position.pnlPercent}',
          ),
        ],
        actions: [
          OrderReceiptAction('Done', () => nav.pop()),
          OrderReceiptAction(
            'Share call',
            () => shareCall(nav.context, HomeFeed.ideaOf(take)),
            main: true,
          ),
        ],
      );
    },
  );
}

/// "Make a call": your open positions as Portfolio lists them; tap one to
/// back the call with it.
class PickPositionSheet extends StatelessWidget {
  const PickPositionSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context).bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.75;
    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: const BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(VistaRadius.sheet),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        10,
        VistaSpace.gutter,
        VistaSpace.gutter + safe,
      ),
      child: ValueListenableBuilder(
        valueListenable: Scenario.positions,
        builder: (context, positions, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: VistaDragHandle()),
            const SizedBox(height: VistaSheetSpace.handleToTitle),
            Text('Make a call', style: VistaType.sectionCalm),
            const SizedBox(height: VistaSheetSpace.titleToNote),
            Text(
              positions.isEmpty
                  ? 'Every call is backed by a position. Open one first.'
                  : 'Pick the position your call is backed by.',
              style: VistaType.bodyRegular.copyWith(
                color: VistaColors.textMuted,
              ),
            ),
            const SizedBox(height: VistaSheetSpace.noteToBody),
            if (positions.isEmpty)
              VistaPrimaryButton(
                label: 'Explore markets',
                onPressed: () {
                  Navigator.of(context).pop();
                  AppShell.showExplore(context);
                },
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: [
                    for (final (i, p) in positions.indexed) ...[
                      if (i > 0) const SizedBox(height: VistaSpace.sm),
                      VistaListRow(
                        leading: p.coinAsset != null
                            ? VistaListRow.coin(p.coinAsset!)
                            : VistaListRow.initial(p.initial!),
                        title: p.title,
                        tag: p.tag,
                        tagColor: p.side.color,
                        chart: PositionLineChart(position: p),
                        color: VistaColors.surfaceRaised,
                        value: p.pnl,
                        change: p.pnlPercent,
                        valueColor: p.pnlColor,
                        onPressed: () => Navigator.of(context).pop(p),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
