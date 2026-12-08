import 'package:flutter/widgets.dart';

import '../tokens/vista_colors.dart';
import '../tokens/vista_metrics.dart';

/// Loading placeholders, drawn from Figma's `Skeleton /` components (done
/// section, rows 02, 03, 05 and 07 "loading / …").
///
/// The rules they follow:
/// - Every block is [VistaColors.surfaceRaised] with fully round ends, so a
///   bar reads as "text goes here" and never as a control. A card behind
///   them is [VistaColors.surface], as anywhere else.
/// - They are the shape of what is coming, at its real size, so nothing
///   jumps when the data lands.
/// - They don't pulse. Figma draws them still; a looping animation also
///   never lets a widget test settle, and costs a frame on every tick for a
///   state the user should only see for a moment.
/// - The whole placeholder reads as one "Loading" to a screen reader, not as
///   a row of empty boxes.
///
/// A screen keeps its own load signal (a null, a `BalanceView`, a future)
/// and picks a skeleton while it waits; these widgets know nothing about
/// where data comes from.
class VistaSkeleton extends StatelessWidget {
  const VistaSkeleton({super.key, required this.child, this.label});

  final Widget child;

  /// What is loading, for VoiceOver ("Loading markets"). Defaults to
  /// "Loading".
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
    // Its own node, so it isn't read as part of a heading above it.
    container: true,
    label: label ?? 'Loading',
    excludeSemantics: true,
    child: child,
  );
}

/// One placeholder bar: a line of text, a figure or a button. Round ended.
class VistaSkeletonBar extends StatelessWidget {
  const VistaSkeletonBar({
    super.key,
    this.width,
    required this.height,
    this.radius,
    this.color = VistaColors.surfaceRaised,
  });

  /// Null fills the width it is given.
  final double? width;
  final double height;

  /// Defaults to half the height: a capsule.
  final double? radius;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius ?? height / 2),
    ),
  );
}

/// A round placeholder: an avatar or a coin.
class VistaSkeletonCircle extends StatelessWidget {
  const VistaSkeletonCircle({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: const BoxDecoration(
      color: VistaColors.surfaceRaised,
      shape: BoxShape.circle,
    ),
  );
}

/// Figma `Skeleton / List row` (370 × 62): avatar, name over sub-line on the
/// left, value over change on the right. Stands in for every market, trader
/// and position row.
class VistaSkeletonRow extends StatelessWidget {
  const VistaSkeletonRow({super.key});

  static const double height = 62;

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: height,
    child: Row(
      children: [
        VistaSkeletonCircle(size: VistaSize.avatar),
        SizedBox(width: VistaSpace.xl),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              VistaSkeletonBar(width: 120, height: 12),
              SizedBox(height: VistaSpace.sm),
              VistaSkeletonBar(width: 72, height: 10),
            ],
          ),
        ),
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            VistaSkeletonBar(width: 56, height: 12),
            SizedBox(height: VistaSpace.sm),
            VistaSkeletonBar(width: 40, height: 10),
          ],
        ),
      ],
    ),
  );
}

/// [count] list-row skeletons, gutter-inset: a market list, a trader list,
/// positions.
class VistaSkeletonList extends StatelessWidget {
  const VistaSkeletonList({super.key, this.count = 6, this.label});

  final int count;
  final String? label;

  @override
  Widget build(BuildContext context) => VistaSkeleton(
    label: label,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [for (var i = 0; i < count; i++) const VistaSkeletonRow()],
      ),
    ),
  );
}

/// Figma `Skeleton / Chart block`: a row of 8-wide dot-matrix columns over a
/// 2px baseline, in the rough shape of a price that dipped and recovered.
///
/// The shape is the same every time on purpose: a random one would read as
/// data. Column count follows the width (Figma: 24 across 370), so it fills
/// any phone without stretching the columns.
class VistaSkeletonChart extends StatelessWidget {
  const VistaSkeletonChart({super.key, this.height = 180});

  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: const CustomPaint(painter: _ChartSkeletonPainter()),
  );
}

class _ChartSkeletonPainter extends CustomPainter {
  const _ChartSkeletonPainter();

  /// Figma's 24 column heights over a 168 plot, as fractions of it.
  static const _shape = [
    .58, .66, .73, .68, .71, .72, .61, .59, .56, .42, .39, .37, //
    .25, .26, .29, .23, .29, .37, .36, .46, .57, .55, .65, .72,
  ];
  static const double _column = 8;
  static const double _pitch = 370 / 23.5; // Figma: 24 columns across 370
  static const double _baseline = 2;

  /// Figma: columns end 8 above the baseline, which sits 2 off the bottom.
  static const double _baselineGap = 8;
  static const double _foot = 2;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = VistaColors.surfaceRaised;
    final plot = size.height - _foot - _baseline - _baselineGap;
    final count = ((size.width - _column) / _pitch).floor() + 1;
    final pitch = count > 1 ? (size.width - _column) / (count - 1) : 0.0;
    for (var i = 0; i < count; i++) {
      // Sample the shape at this column's place across the width.
      final t = count > 1 ? i / (count - 1) * (_shape.length - 1) : 0.0;
      final lo = t.floor(), hi = (lo + 1).clamp(0, _shape.length - 1);
      final f = _shape[lo] + (_shape[hi] - _shape[lo]) * (t - lo);
      final h = plot * f;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * pitch, plot - h, _column, h),
          const Radius.circular(_column / 2),
        ),
        paint,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          0,
          size.height - _foot - _baseline,
          size.width,
          _baseline,
        ),
        const Radius.circular(_baseline / 2),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(_ChartSkeletonPainter oldDelegate) => false;
}

/// Figma `Skeleton / Call card` (402 wide): the caller strip, three lines of
/// the call, the market row, the replay chart and the two buttons. Home's
/// feed and the call page while they load.
class VistaSkeletonCallCard extends StatelessWidget {
  const VistaSkeletonCallCard({super.key, this.chartHeight = 300});

  /// Figma's chart is about 300 tall in a 620 card; a feed that shows more
  /// than one card passes less.
  final double chartHeight;

  @override
  Widget build(BuildContext context) => VistaSkeleton(
    label: 'Loading calls',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The caller strip: a surface card, 8 in from the edge.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: VistaSpace.md),
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: VistaSpace.lg),
            decoration: BoxDecoration(
              color: VistaColors.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Row(
              children: [
                VistaSkeletonCircle(size: 34),
                SizedBox(width: VistaSpace.lg),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      VistaSkeletonBar(width: 110, height: 12),
                      SizedBox(height: VistaSpace.md),
                      VistaSkeletonBar(width: 170, height: 10),
                    ],
                  ),
                ),
                VistaSkeletonBar(width: 28, height: 10),
                SizedBox(width: VistaSpace.xl),
                VistaSkeletonBar(width: 20, height: 8),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            VistaSpace.gutter,
            VistaSpace.xxl,
            VistaSpace.gutter,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const VistaSkeletonBar(height: 14),
              const SizedBox(height: VistaSpace.md),
              const VistaSkeletonBar(height: 14),
              const SizedBox(height: VistaSpace.md),
              const FractionallySizedBox(
                widthFactor: 230 / 370,
                child: VistaSkeletonBar(height: 14),
              ),
              const SizedBox(height: VistaSpace.sectionLg),
              const Row(
                children: [
                  VistaSkeletonCircle(size: 32),
                  SizedBox(width: VistaSpace.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        VistaSkeletonBar(width: 44, height: 14),
                        SizedBox(height: VistaSpace.md),
                        FractionallySizedBox(
                          widthFactor: .8,
                          child: VistaSkeletonBar(height: 10),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: VistaSpace.xl),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      VistaSkeletonBar(width: 100, height: 24, radius: 8),
                      SizedBox(height: VistaSpace.sm),
                      VistaSkeletonBar(width: 46, height: 10),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: VistaSpace.section),
              VistaSkeletonChart(height: chartHeight),
              const SizedBox(height: VistaSpace.section),
              const Row(
                children: [
                  Expanded(
                    child: VistaSkeletonBar(height: VistaSize.pillButton),
                  ),
                  SizedBox(width: VistaSpace.xl),
                  Expanded(
                    child: VistaSkeletonBar(height: VistaSize.pillButton),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Figma `Skeleton / Widget card` (179 × 179, radius 24): the Favorites
/// card's shape, with the symbol, the price and the chart as blocks where
/// each lands (`VistaMarketCard`).
class VistaSkeletonWidgetCard extends StatelessWidget {
  const VistaSkeletonWidgetCard({super.key});

  static const double size = 179;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: const EdgeInsets.fromLTRB(
      VistaSpace.gutter,
      18,
      VistaSpace.gutter,
      VistaSpace.gutter,
    ),
    decoration: BoxDecoration(
      color: VistaColors.surface,
      borderRadius: BorderRadius.circular(24),
    ),
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        VistaSkeletonBar(width: 70, height: 12),
        SizedBox(height: 22),
        VistaSkeletonBar(width: 85, height: 28, radius: 10),
        Spacer(),
        VistaSkeletonBar(height: 56, radius: 12),
      ],
    ),
  );
}

/// Figma `Skeleton / Profile header` (402 × 386): banner, avatar over its
/// lower edge, name and Follow, handle, two lines of bio.
class VistaSkeletonProfileHeader extends StatelessWidget {
  const VistaSkeletonProfileHeader({super.key, this.bannerHeight = 250});

  final double bannerHeight;

  static const double _avatar = 78;

  @override
  Widget build(BuildContext context) => VistaSkeleton(
    label: 'Loading profile',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: bannerHeight + 1,
          child: const Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                bottom: 1,
                child: ColoredBox(color: VistaColors.surface),
              ),
              Positioned(
                left: VistaSpace.gutter,
                bottom: 0,
                child: VistaSkeletonCircle(size: _avatar),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(
            VistaSpace.gutter,
            VistaSpace.gutter,
            VistaSpace.gutter,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: VistaSkeletonBar(width: 150, height: 24),
                    ),
                  ),
                  VistaSkeletonBar(width: 100, height: 38),
                ],
              ),
              SizedBox(height: VistaSpace.sm),
              VistaSkeletonBar(width: 90, height: 12),
              SizedBox(height: VistaSpace.xxl),
              VistaSkeletonBar(height: 12),
              SizedBox(height: VistaSpace.md),
              FractionallySizedBox(
                widthFactor: 220 / 370,
                child: VistaSkeletonBar(height: 12),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
