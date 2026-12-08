import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../markets/markets_mock.dart';
import 'profile_mock.dart';

/// Slides a finished play's detail up from Record: what it was, its P/L,
/// the side, where it opened and closed, and when (Figma new-pages 123:77).
Future<void> showPlaySheet(BuildContext context, ProfilePlay play) =>
    showVistaSheet<void>(
      context,
      color: VistaColors.background,
      builder: (_) => PlaySheet(play: play),
    );

/// One finished play in full.
class PlaySheet extends StatelessWidget {
  const PlaySheet({super.key, required this.play});

  final ProfilePlay play;

  @override
  Widget build(BuildContext context) {
    final p = play;
    final label = VistaType.bodyMedium.copyWith(color: VistaColors.textMuted);
    final value = VistaType.figures(VistaType.subhead);
    final pnlColor = p.inProfit ? VistaColors.long : VistaColors.short;
    Widget row(String name, Widget v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: VistaSpace.lg),
      child: Row(
        children: [
          Expanded(child: Text(name, style: label)),
          v,
        ],
      ),
    );
    final bottom = MediaQuery.paddingOf(context).bottom;
    final name = MarketsMock.assetNames[p.ticker] ?? p.ticker;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        VistaSpace.gutter + VistaSpace.xs,
        VistaSpace.lg + VistaSpace.xs,
        VistaSpace.gutter + VistaSpace.xs,
        bottom > 0 ? bottom : VistaSpace.gutter,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '$name ${p.side.label.toUpperCase()} ${p.leverage}x',
            style: VistaType.sectionCalm,
          ),
          const SizedBox(height: 18),
          // What it made: dollars (where known) and percent.
          Text(
            p.amount == null ? p.pnl : '${p.amount}   ${p.pnl}',
            textAlign: TextAlign.end,
            style: value.copyWith(color: pnlColor),
          ),
          const SizedBox(height: VistaSpace.sm),
          row(
            'Side',
            Text(
              p.side.label.toUpperCase(),
              style: VistaType.subhead.copyWith(color: p.side.color),
            ),
          ),
          const VistaHairline(),
          row('Called at', Text(p.entry, style: value)),
          const VistaHairline(),
          row(
            p.settled ? 'Settled at' : 'Closed at',
            Text(p.exit, style: value),
          ),
          const VistaHairline(),
          const SizedBox(height: VistaSpace.lg),
          Text(
            p.when[0].toUpperCase() + p.when.substring(1),
            textAlign: TextAlign.end,
            style: label,
          ),
          const SizedBox(height: VistaSpace.xs),
        ],
      ),
    );
  }
}
