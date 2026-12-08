import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';

/// The picture a shared market or profile carries: Vista mark, what it is
/// ([tag]), a big [title], one [line] of figures, and the [url]. 346 × 182,
/// the 1.91:1 link-preview shape, like `ShareCallCard` and `CopyCard`.
class ShareLinkCard extends StatelessWidget {
  const ShareLinkCard({
    super.key,
    required this.tag,
    required this.title,
    required this.line,
    required this.url,
  });

  final String tag;
  final String title;
  final String line;
  final String url;

  static const double width = 346;
  static const double height = 182;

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
                tag,
                style: VistaType.micro.copyWith(color: VistaColors.accent),
              ),
            ),
            Positioned(
              left: 16,
              width: width - 32,
              top: 62,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: VistaType.displayNumber,
              ),
            ),
            Positioned(
              left: 16,
              width: width - 32,
              top: 100,
              child: Text(
                line,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: VistaType.figures(VistaType.body),
              ),
            ),
            Positioned(
              left: 16,
              width: width - 32,
              bottom: 16,
              child: Text(
                url,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: VistaType.meta.copyWith(color: VistaColors.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
