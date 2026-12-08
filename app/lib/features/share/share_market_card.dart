import 'package:flutter/material.dart';

import '../../charting/brand_chart.dart';
import '../../design_system/design_system.dart';

/// The native 346 × 182 market share image from Figma 625:4834.
class ShareMarketCard extends StatelessWidget {
  const ShareMarketCard({
    super.key,
    required this.title,
    required this.owner,
    required this.url,
    this.unitPrice,
    this.marketCap,
    this.change,
    this.holders,
    this.series,
  });

  final String title, owner, url;
  final String? unitPrice, marketCap, change, holders;
  final List<double>? series;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 346,
    height: 182,
    child: ColoredBox(
      color: VistaColors.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const VistaIcon(VistaAssets.logoMark, size: 16, height: 14),
                const SizedBox(width: VistaSpace.xs),
                Text('Vista', style: VistaType.headline),
                const Spacer(),
                Text('MARKET', style: VistaType.monoLabel),
              ],
            ),
            const SizedBox(height: VistaSpace.sm),
            Row(
              children: [
                CircleAvatar(
                  radius: 10,
                  backgroundColor: VistaColors.surfaceRaised,
                  child: Text(
                    owner.isEmpty ? '?' : owner.characters.first.toUpperCase(),
                    style: VistaType.label,
                  ),
                ),
                const SizedBox(width: VistaSpace.sm),
                Text(title, style: VistaType.bodyStrong),
                const SizedBox(width: VistaSpace.md),
                Expanded(
                  child: Text(
                    '$owner’s demo market',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: VistaType.caption,
                  ),
                ),
              ],
            ),
            const SizedBox(height: VistaSpace.xs),
            Row(
              children: [
                if (unitPrice case final price?)
                  Flexible(
                    flex: 3,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(price, style: VistaType.heroDense),
                    ),
                  ),
                if (change case final movement?) ...[
                  const SizedBox(width: VistaSpace.sm),
                  Flexible(
                    flex: 3,
                    child: Text(
                      '$movement today',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: VistaType.bodyMedium.copyWith(
                        color: movement.startsWith('−')
                            ? VistaColors.short
                            : VistaColors.long,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (holders case final count?)
                      Text(count, style: VistaType.caption),
                    if (marketCap case final cap?)
                      Text('$cap cap', style: VistaType.caption),
                  ],
                ),
              ],
            ),
            const SizedBox(height: VistaSpace.sm),
            if (series case final values? when values.length > 1)
              VistaBrandChart(values: values, grid: false, height: 40)
            else
              const SizedBox(height: 40),
            const SizedBox(height: VistaSpace.md),
            Text(
              url,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: VistaType.monoLabel.copyWith(color: VistaColors.textMuted),
            ),
          ],
        ),
      ),
    ),
  );
}
