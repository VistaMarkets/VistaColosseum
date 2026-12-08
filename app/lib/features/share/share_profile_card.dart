import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../people/trader_avatar.dart';

/// Profile share art (Figma 617:4858 and 639:5382). The same profile data is
/// formatted for link previews and vertical stories.
class ShareProfileCard extends StatelessWidget {
  const ShareProfileCard({
    super.key,
    required this.handle,
    required this.link,
    this.bio,
    this.record,
    this.followers,
    this.call,
    this.callMove,
    this.callUp,
    this.demoAvatar = false,
    this.story = false,
  });

  final String handle, link;
  final String? bio, record, followers, call, callMove;
  final bool? callUp;
  final bool demoAvatar, story;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: story ? 360 : 346,
    height: story ? 640 : 182,
    child: ColoredBox(
      color: VistaColors.surface,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(
            left: 0,
            top: 0,
            right: 0,
            height: story ? 320 : 182,
            child: Image.asset(
              story
                  ? VistaAssets.profileStoryAscii
                  : VistaAssets.profileShareAscii,
              fit: BoxFit.fill,
              excludeFromSemantics: true,
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            right: 0,
            height: story ? 320 : 182,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: story
                    ? const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x00201E1B),
                          Color(0x33201E1B),
                          VistaColors.surface,
                        ],
                        stops: [0, .55, 1],
                      )
                    : const LinearGradient(
                        colors: [
                          VistaColors.surface,
                          VistaColors.surface,
                          Color(0x26201E1B),
                          Color(0x00201E1B),
                        ],
                        stops: [0, .50, .78, 1],
                      ),
              ),
            ),
          ),
          Positioned(
            top: story ? 28 : 12,
            left: story ? 24 : 16,
            child: Row(
              children: [
                VistaIcon(VistaAssets.logoMark, size: story ? 26 : 16),
                const SizedBox(width: 4),
                Text(
                  'Vista',
                  style: story ? VistaType.titleCalm : VistaType.sectionDense,
                ),
              ],
            ),
          ),
          Positioned(
            left: story ? 24 : 16,
            right: story ? 24 : 16,
            top: story ? 304 : 38,
            bottom: story ? 24 : 6,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (story) ...[
                  _avatar(72),
                  const SizedBox(height: VistaSpace.lg),
                  _identity(),
                ] else
                  Row(
                    children: [
                      _avatar(36),
                      const SizedBox(width: VistaSpace.md),
                      Expanded(child: _identity()),
                    ],
                  ),
                SizedBox(height: story ? VistaSpace.sectionLg : VistaSpace.sm),
                if (record case final count?)
                  Text.rich(
                    TextSpan(
                      text: count,
                      children: [
                        TextSpan(text: ' right', style: VistaType.secondary),
                      ],
                    ),
                    style: story ? VistaType.heroCalm : VistaType.titleCalm,
                    maxLines: 1,
                  ),
                if (followers case final count?)
                  Text('$count followers', style: VistaType.secondary),
                if (call case final title?) ...[
                  SizedBox(height: story ? VistaSpace.xl : VistaSpace.xs),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: VistaColors.surfaceRaised,
                      borderRadius: BorderRadius.circular(VistaRadius.pill),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: story ? 16 : 10,
                        vertical: story ? 12 : 5,
                      ),
                      child: Row(
                        children: [
                          if (!story) ...[
                            Text('Latest call', style: VistaType.secondary),
                            const SizedBox(width: VistaSpace.sm),
                          ],
                          Expanded(
                            child: Text(
                              title,
                              style: VistaType.bodyDense.copyWith(
                                fontSize: story ? 15 : 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (callMove case final move?) ...[
                            const SizedBox(width: VistaSpace.sm),
                            Text(
                              move,
                              style: VistaType.secondary.copyWith(
                                color: callUp == true
                                    ? VistaColors.long
                                    : VistaColors.short,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
                if (!story) ...[
                  const Spacer(),
                  Text(
                    link,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: VistaType.monoLabel.copyWith(
                      color: VistaColors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _avatar(double size) => demoAvatar
      ? TraderAvatar(handle: handle, size: size)
      : CircleAvatar(
          radius: size / 2,
          backgroundColor: VistaColors.surfaceRaised,
          foregroundColor: VistaColors.textSecondary,
          child: Text(
            handle.isEmpty ? '?' : handle.characters.first.toUpperCase(),
          ),
        );

  Widget _identity() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        handle,
        style: story ? VistaType.sectionCalm : VistaType.sectionDense,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      if (bio case final line? when line.isNotEmpty)
        Text(
          line,
          style: VistaType.secondary,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
    ],
  );
}
