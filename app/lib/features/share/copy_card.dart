import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../live/live_feed.dart';

/// The image a shared copy shows as its link preview: Vista mark, a COPIED
/// tag, whose call was copied, the fee and who it went to, and the copier.
/// 346 × 182, the 1.91:1 link-preview shape, like `ShareCallCard`. Every
/// copy fee credits the creator (Oct 12 ruling 1), whoever made the call.
class CopyCard extends StatelessWidget {
  const CopyCard({
    super.key,
    required this.copier,
    required this.author,
    required this.symbol,
    required this.feeCents,
  });

  final String copier;
  final String author;
  final String symbol;
  final int feeCents;

  static const double width = 346;
  static const double height = 182;

  /// The card's lines, top to bottom; the on-screen footer adds
  /// "· Simulated".
  static String headline(String author, String symbol) =>
      'Copied @$author · $symbol';
  static String feeLine(int feeCents) =>
      '${formatCents(feeCents)} copy fee → @${Persona.creator.handle}';
  static String byLine(String copier) => 'by @$copier';

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: ColoredBox(
        color: VistaColors.background,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            const Positioned(
              left: 16,
              top: 14,
              child: VistaIcon(VistaAssets.shareLogo, size: 27.43, height: 24),
            ),
            Positioned(
              right: 16,
              top: 20,
              child: Text(
                'COPIED',
                style: VistaType.micro.copyWith(color: VistaColors.long),
              ),
            ),
            Positioned(
              left: 16,
              width: width - 32,
              top: 64,
              child: Text(
                headline(author, symbol),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: VistaType.subhead.copyWith(fontSize: 16),
              ),
            ),
            Positioned(
              left: 16,
              width: width - 32,
              top: 92,
              child: Text(
                feeLine(feeCents),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: VistaType.body.copyWith(fontSize: 12),
              ),
            ),
            Positioned(
              left: 16,
              bottom: 16,
              child: Text(
                '${byLine(copier)} · Simulated',
                style: VistaType.meta.copyWith(color: VistaColors.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
