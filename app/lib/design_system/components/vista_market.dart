import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens/vista_colors.dart';
import '../tokens/vista_metrics.dart';
import '../tokens/vista_motion.dart';
import '../tokens/vista_typography.dart';
import '../vista_assets.dart';
import 'vista_icon.dart';
import 'vista_navigation.dart';
import 'vista_pressable.dart';
import 'vista_rolling_number.dart';

/// Two-colour proportion bar (longs vs shorts) with a 2px gap.
class VistaSplitBar extends StatelessWidget {
  const VistaSplitBar({
    super.key,
    required this.leftFraction,
    this.height = 8,
    this.left = VistaColors.long,
    this.right = VistaColors.short,
  });

  /// Share of the left segment, 0–1.
  final double leftFraction;
  final double height;
  final Color left;
  final Color right;

  @override
  Widget build(BuildContext context) {
    final l = (leftFraction.clamp(0.0, 1.0) * 1000).round();
    Widget seg(Color c, int flex) => Expanded(
      flex: flex,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: c,
          borderRadius: BorderRadius.circular(VistaRadius.pill),
        ),
      ),
    );
    return Row(
      children: [
        seg(left, l),
        const SizedBox(width: VistaSpace.xxs),
        seg(right, 1000 - l),
      ],
    );
  }
}

/// A chart's timeframe bar (Figma done 186:2462 "Intervals", 402 × 40):
/// the fixed timeframes ([bar]) in 15 Medium, the selected one a Paper pill
/// in 15 Bold; the viewer's [recent] picks after a thin divider; ⌄ for the
/// panel of every timeframe; then ƒx in a 32 circle and the chart type, a
/// 64 × 32 segmented control with a Paper pill on candles or the line. All
/// are indices into [labels].
class VistaIntervalSelector extends StatelessWidget {
  const VistaIntervalSelector({
    super.key,
    required this.labels,
    required this.bar,
    required this.selectedIndex,
    required this.onChanged,
    this.recent = const [],
    this.onMore,
    this.moreOpen = false,
    this.onIndicators,
    this.onChartType,
    this.chartTypeAsset = VistaAssets.chartTypeToggle,
  });

  final List<String> labels;
  final List<int> bar;
  final List<int> recent;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  /// Opens (or closes) the panel of every timeframe.
  final VoidCallback? onMore;

  /// The panel is open: ⌄ points up.
  final bool moreOpen;

  /// ƒx: the chart's indicators.
  final VoidCallback? onIndicators;

  /// Which chart type is on: [VistaAssets.chartTypeCandles] for candles,
  /// anything else for the line.
  final String chartTypeAsset;
  final VoidCallback? onChartType;

  @override
  Widget build(BuildContext context) {
    final candles = chartTypeAsset == VistaAssets.chartTypeCandles;
    Widget interval(int i) {
      final on = i == selectedIndex;
      return Semantics(
        button: true,
        selected: on,
        label: labels[i],
        excludeSemantics: true,
        child: VistaPressable(
          scale: 0.95,
          onTap: () {
            HapticFeedback.selectionClick();
            onChanged(i);
          },
          child: SizedBox(
            height: VistaSize.tapTarget,
            child: Center(
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: on ? 10 : VistaSpace.md,
                  vertical: 5,
                ),
                decoration: on
                    ? BoxDecoration(
                        color: VistaColors.action,
                        borderRadius: BorderRadius.circular(VistaRadius.pill),
                      )
                    : null,
                child: Text(
                  labels[i],
                  style: on
                      ? VistaType.bodyDense.copyWith(
                          fontWeight: FontWeight.w700,
                          color: VistaColors.onAction,
                        )
                      : VistaType.bodyDense.copyWith(
                          fontWeight: FontWeight.w500,
                          color: VistaColors.textSecondary,
                        ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget gap() => const SizedBox(width: VistaSpace.xs);

    return Padding(
      padding: const EdgeInsets.only(left: VistaSpace.md, right: 5),
      child: Row(
        children: [
          // The timeframes and ⌄ take the left, scrolling only on a narrow
          // phone, so ⌄ sits right after the last one.
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (n, i) in bar.indexed) ...[
                          if (n > 0) gap(),
                          interval(i),
                        ],
                        if (recent.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Container(
                              width: 1.5,
                              height: 18,
                              color: VistaColors.textPrimary.withValues(
                                alpha: 0.32,
                              ),
                            ),
                          ),
                          for (final (n, i) in recent.indexed) ...[
                            if (n > 0) gap(),
                            interval(i),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
                gap(),
                // Pinned: ⌄ stays reachable however long the row gets.
                Semantics(
                  button: true,
                  label: moreOpen ? 'Fewer timeframes' : 'More timeframes',
                  excludeSemantics: true,
                  child: VistaPressable(
                    scale: 0.95,
                    onTap: onMore,
                    child: SizedBox(
                      width: 24,
                      height: VistaSize.tapTarget,
                      child: Center(
                        child: AnimatedRotation(
                          turns: moreOpen ? 0.5 : 0,
                          duration: VistaMotion.state,
                          child: const VistaIcon(
                            VistaAssets.chevronDown24,
                            size: 24,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: VistaSpace.md),
          // ƒx and the chart type stay fixed at the right; the timeframes
          // give way before they do.
          Semantics(
            button: true,
            label: 'Indicators',
            excludeSemantics: true,
            child: VistaPressable(
              scale: 0.95,
              onTap: onIndicators,
              child: Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: VistaColors.surface,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  'ƒx',
                  style: VistaType.bodyDense.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: VistaSpace.sm),
          Semantics(
            button: true,
            label: 'Chart type',
            value: candles ? 'Candles' : 'Line',
            excludeSemantics: true,
            child: VistaPressable(
              scale: 0.95,
              onTap: onChartType,
              child: Container(
                width: 64,
                height: 32,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: VistaColors.surface,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    _ChartTypeSeg(
                      on: candles,
                      asset: VistaAssets.chartCandlesGlyph,
                      width: 30,
                      glyph: const Size(14, 16),
                    ),
                    Expanded(
                      child: _ChartTypeSeg(
                        on: !candles,
                        asset: VistaAssets.chartLineGlyph,
                        glyph: const Size(18, 14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One side of the chart-type control: the Paper pill (28 tall, radius 14)
/// with the glyph in ink when on, the glyph in Paper on the surface when
/// off.
class _ChartTypeSeg extends StatelessWidget {
  const _ChartTypeSeg({
    required this.on,
    required this.asset,
    required this.glyph,
    this.width,
  });

  final bool on;
  final String asset;
  final Size glyph;
  final double? width;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: 28,
    alignment: Alignment.center,
    decoration: on
        ? BoxDecoration(
            color: VistaColors.action,
            borderRadius: BorderRadius.circular(14),
          )
        : null,
    child: VistaIcon(
      asset,
      size: glyph.width,
      height: glyph.height,
      color: on ? VistaColors.onAction : VistaColors.textPrimary,
    ),
  );
}

/// Every timeframe, grouped (Figma TIMEFRAME, the ⌄ panel): each group's
/// name over its timeframes in a row, plain grey like the bar's, the
/// selected one off-white with the bar's blue underline, on the chart
/// controls' surface. [available] limits it (a live chart offers only what
/// the Gateway serves).
class VistaTimeframePanel extends StatelessWidget {
  const VistaTimeframePanel({
    super.key,
    required this.labels,
    required this.groups,
    required this.selectedIndex,
    required this.onPick,
    this.available,
  });

  final List<String> labels;
  final List<(String, List<int>)> groups;
  final int selectedIndex;
  final ValueChanged<int> onPick;
  final bool Function(int index)? available;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final (name, items) in groups)
        (
          name,
          [
            for (final i in items)
              if (available?.call(i) ?? true) i,
          ],
        ),
    ].where((g) => g.$2.isNotEmpty).toList();
    return Container(
      padding: const EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        VistaSpace.xxl,
        VistaSpace.gutter,
        VistaSpace.lg,
      ),
      decoration: BoxDecoration(
        color: VistaColors.control,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: VistaColors.hairline),
        boxShadow: const [
          BoxShadow(
            color: Color(0x59000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (gi, (name, items)) in shown.indexed) ...[
            if (gi > 0) const SizedBox(height: VistaSpace.md),
            Text(
              name,
              style: VistaType.meta.copyWith(color: VistaColors.textMuted),
            ),
            Row(
              children: [
                for (final i in items)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: i == selectedIndex,
                      label: labels[i],
                      excludeSemantics: true,
                      child: VistaPressable(
                        scale: 0.95,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onPick(i);
                        },
                        child: SizedBox(
                          height: VistaSize.tapTarget,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                labels[i],
                                style: i == selectedIndex
                                    ? VistaType.row.copyWith(
                                        fontWeight: FontWeight.w700,
                                      )
                                    : VistaType.row.copyWith(
                                        color: VistaColors.textMuted,
                                      ),
                              ),
                              const SizedBox(height: VistaSpace.xs),
                              Container(
                                width: 14,
                                height: 2,
                                decoration: BoxDecoration(
                                  color: i == selectedIndex
                                      ? VistaColors.accent
                                      : null,
                                  borderRadius: BorderRadius.circular(1),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                // Rows of four leave a fifth space, so columns line up.
                for (var k = items.length; k < 5; k++)
                  const Expanded(child: SizedBox()),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Page indicator: the current page is a 16×6 pill, others 6pt dots.
class VistaPageDots extends StatelessWidget {
  const VistaPageDots({super.key, required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(width: VistaSpace.sm),
          AnimatedContainer(
            duration: VistaMotion.state,
            width: i == index ? 16 : 6,
            height: 6,
            decoration: BoxDecoration(
              // Inactive dots match the exported dot (#F5F3FF at 30%).
              color: i == index
                  ? VistaColors.textPrimary
                  : VistaColors.textPrimary.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ],
      ],
    );
  }
}

/// Grabber pill for a draggable sheet (36×4, white at 25%).
class VistaDragHandle extends StatelessWidget {
  const VistaDragHandle({
    super.key,
    this.color = const Color(0x40FFFFFF),
    this.height = 4,
  });

  /// Figma draws a sheet's grabber in #45413B, 4 tall, and the trade
  /// page's in the leader colour, 3 tall.
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(VistaRadius.pill),
      ),
    );
  }
}

/// ★ / ☆ favourite toggle in a 28×44 tap target.
class VistaStarButton extends StatelessWidget {
  const VistaStarButton({
    super.key,
    required this.starred,
    required this.onPressed,
    this.size = 15,
    this.starredColor = VistaColors.favorite,
  });

  final bool starred;
  final VoidCallback onPressed;
  final double size;

  /// The filled star's colour. Edit favorites draws it in Paper (Figma
  /// 248:4277), where every star on the page is filled.
  final Color starredColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: starred,
      label: 'Favorite',
      excludeSemantics: true,
      child: VistaPressable(
        scale: 0.9,
        feel: VistaFeel.select,
        onTap: onPressed,
        child: SizedBox(
          width: 28,
          height: VistaSize.tapTarget,
          child: Center(
            child: Text(
              starred ? '★' : '☆',
              style: VistaType.body.copyWith(
                fontSize: size,
                color: starred ? starredColor : VistaColors.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The header star on an asset or trader market page: the outline star when
/// not watched, filled in the favourite colour when watched, with a small
/// pop as it changes. 44pt tap target.
class VistaWatchButton extends StatefulWidget {
  const VistaWatchButton({
    super.key,
    required this.watched,
    required this.onPressed,
  });

  final bool watched;
  final VoidCallback onPressed;

  @override
  State<VistaWatchButton> createState() => _VistaWatchButtonState();
}

class _VistaWatchButtonState extends State<VistaWatchButton>
    with SingleTickerProviderStateMixin {
  late final _pop = AnimationController(
    vsync: this,
    duration: VistaMotion.popIn,
    value: 1,
  );

  @override
  void didUpdateWidget(VistaWatchButton old) {
    super.didUpdateWidget(old);
    // Pop only on a change, not when the page first builds.
    if (old.watched != widget.watched) _pop.forward(from: 0);
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: widget.watched,
      label: 'Favorite',
      excludeSemantics: true,
      child: VistaPressable(
        scale: 0.9,
        feel: VistaFeel.select,
        onTap: widget.onPressed,
        child: SizedBox.square(
          dimension: VistaSize.tapTarget,
          child: Center(
            child: ScaleTransition(
              scale: _pop.drive(
                Tween(
                  begin: 1.3,
                  end: 1.0,
                ).chain(CurveTween(curve: Curves.easeOutBack)),
              ),
              // Figma done 186:2462: the star in Paper, filled when watched.
              child: VistaIcon(
                widget.watched ? VistaAssets.starFilled : VistaAssets.star,
                size: 22,
                color: VistaColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Up/down change label, e.g. "▲ 1.2%" / "▼ 0.4%".
String vistaChangeLabel(double pct) =>
    '${pct >= 0 ? '▲' : '▼'} ${pct.abs().toStringAsFixed(1)}%';

Color vistaChangeColor(double pct) =>
    pct >= 0 ? VistaColors.long : VistaColors.short;

/// Favourite card in a horizontal rail (Figma "Widget / Favorite", 179 ×
/// 179, in 120:2290): coin, name, badge and a Paper star; the price in 22
/// Heavy over its change; then the market's 56pt line with its dot-matrix
/// fill. Square like the widget cards beside it, at their 24 radius.
class VistaMarketCard extends StatelessWidget {
  const VistaMarketCard({
    super.key,
    required this.icon,
    required this.name,
    required this.badge,
    required this.price,
    required this.changePct,
    required this.chart,
    this.onPressed,
    this.heroTag,
    this.changeLabel,
    this.semanticsNote,
    this.footnote,
  });

  final String icon;

  /// The icon's shared-element tag (see [vistaHero]).
  final String? heroTag;
  final String name;
  final String badge;
  final String price;

  /// Prints the change exactly so, in place of [vistaChangeLabel]'s.
  final String? changeLabel;

  /// Heard after the price and change.
  final String? semanticsNote;

  /// One muted line under the chart, such as the venue of a live price.
  final String? footnote;

  /// Null shows no change at all.
  final double? changePct;

  /// The chart under the price, [chartHeight] tall across the card.
  final Widget chart;
  final VoidCallback? onPressed;

  /// The card's side (Figma 179), also its least height.
  static const double size = 179;

  /// Figma's widget-card corner.
  static const double radius = 24;

  static const double chartHeight = 56;

  @override
  Widget build(BuildContext context) {
    final change = changePct;
    final changeText = change == null
        ? null
        : changeLabel ?? vistaChangeLabel(change);
    return Semantics(
      button: true,
      label: [name, price, ?changeText, ?semanticsNote].join(', '),
      excludeSemantics: true,
      child: VistaPressable(
        scale: 0.98,
        onTap: onPressed,
        child: Container(
          width: size,
          constraints: const BoxConstraints(minHeight: size),
          padding: const EdgeInsets.fromLTRB(
            VistaSpace.gutter,
            VistaSpace.xxl,
            VistaSpace.gutter,
            VistaSpace.gutter,
          ),
          decoration: BoxDecoration(
            color: VistaColors.surface,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  vistaHero(heroTag, VistaIcon(icon, size: 22)),
                  const SizedBox(width: VistaSpace.sm),
                  Expanded(
                    child: Row(
                      children: [
                        // Shrinks slightly before truncating: the card is a
                        // fixed 179 wide.
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              name,
                              style: VistaType.bodyDense.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        if (badge.isNotEmpty) ...[
                          const SizedBox(width: VistaSpace.sm),
                          _Badge(badge, figma: _BadgeSize.card),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: VistaSpace.sm),
                  Text(
                    '★',
                    style: VistaType.bodyDense.copyWith(
                      fontSize: 16,
                      color: VistaColors.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: VistaSpace.xxl),
              // Scales down at large text sizes instead of overflowing.
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: VistaRollingNumber(
                  price,
                  tint: true,
                  style: VistaType.figures(VistaType.sectionCalm)
                      .copyWith(letterSpacing: -0.22),
                ),
              ),
              if (change != null) ...[
                const SizedBox(height: VistaSpace.xxs),
                Text(
                  changeText!,
                  style: VistaType.figures(VistaType.body)
                      .copyWith(color: vistaChangeColor(change)),
                ),
              ],
              const SizedBox(height: VistaSpace.xl),
              SizedBox(
                width: double.infinity,
                height: chartHeight,
                child: chart,
              ),
              if (footnote case final note?) ...[
                const SizedBox(height: VistaSpace.sm),
                Text(
                  note,
                  style: VistaType.caption.copyWith(
                    color: VistaColors.textMuted,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Pill-shaped list row: star, icon, name with badge over a subline, then
/// price, change and a third figure in right-aligned columns.
class VistaMarketRow extends StatelessWidget {
  const VistaMarketRow({
    super.key,
    required this.starred,
    required this.onStar,
    required this.icon,
    required this.name,
    required this.subline,
    required this.price,
    required this.changePct,
    required this.third,
    this.badge,
    this.onPressed,
  });

  final bool starred;
  final VoidCallback onStar;
  final String icon;
  final String name;
  final String? badge;
  final String subline;
  final String price;
  final double changePct;

  /// Last column: funding for assets, market cap for traders.
  final String third;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    Widget col(double width, Widget child) => SizedBox(
      width: width,
      child: Align(
        alignment: Alignment.centerRight,
        child: FittedBox(fit: BoxFit.scaleDown, child: child),
      ),
    );
    return VistaPressable(
      scale: 0.98,
      onTap: onPressed,
      child: Container(
        height: 56,
        padding: const EdgeInsets.only(left: 6, right: VistaSpace.gutter),
        decoration: BoxDecoration(
          color: VistaColors.surface,
          borderRadius: BorderRadius.circular(VistaRadius.pill),
        ),
        child: Row(
          children: [
            VistaStarButton(starred: starred, onPressed: onStar),
            Expanded(
              child: Row(
                children: [
                  VistaIcon(icon, size: 26),
                  const SizedBox(width: VistaSpace.md),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                name,
                                style: VistaType.bodyStrong,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (badge != null) ...[
                              const SizedBox(width: VistaSpace.xs),
                              _Badge(badge!),
                            ],
                          ],
                        ),
                        Text(
                          subline,
                          style: VistaType.caption.copyWith(
                            color: VistaColors.textMuted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // Figma: 78 / 58 / 70. Price and last column give up a few
            // points so handles fit in the wider Open Runde face.
            col(72, VistaRollingNumber(price, style: VistaType.body)),
            col(
              58,
              Text(
                vistaChangeLabel(changePct),
                style: VistaType.figures(VistaType.body)
                    .copyWith(color: vistaChangeColor(changePct)),
              ),
            ),
            col(64, Text(third, style: VistaType.figures(VistaType.body))),
          ],
        ),
      ),
    );
  }
}

/// "50x" / "3 open" tag.
class _Badge extends StatelessWidget {
  const _Badge(this.label, {this.figma});

  final String label;

  /// Figma's leverage tag: 11.5 on a Favorites card; Paper-dim on the
  /// raised surface, radius 6.
  final _BadgeSize? figma;

  @override
  Widget build(BuildContext context) {
    final f = figma;
    return Container(
      padding: f == null
          ? const EdgeInsets.symmetric(horizontal: 5, vertical: 1)
          : EdgeInsets.symmetric(horizontal: f.side, vertical: 1),
      decoration: BoxDecoration(
        color: VistaColors.surfaceRaised,
        borderRadius: BorderRadius.circular(VistaRadius.sm),
      ),
      child: Text(
        label,
        style: f == null
            ? VistaType.label.copyWith(color: VistaColors.textMuted)
            : VistaType.body.copyWith(
                fontSize: f.text,
                color: VistaColors.textSecondary,
              ),
      ),
    );
  }
}

enum _BadgeSize {
  card(11.5, 6);

  const _BadgeSize(this.text, this.side);
  final double text;
  final double side;
}

/// Bar histogram; bars whose index falls in [selected] are accent, the rest
/// neutral. Heights are relative to the tallest bar.
class VistaHistogram extends StatelessWidget {
  const VistaHistogram({
    super.key,
    required this.values,
    required this.selected,
    this.height = 38,
  });

  final List<double> values;

  /// Inclusive index range drawn in the accent colour.
  final (int, int) selected;
  final double height;

  @override
  Widget build(BuildContext context) {
    final maxV = values.fold<double>(0, (m, v) => v > m ? v : m);
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++) ...[
            if (i > 0) const SizedBox(width: VistaSpace.xs),
            Expanded(
              child: AnimatedContainer(
                duration: VistaMotion.state,
                height: maxV == 0 ? 0 : height * values[i] / maxV,
                decoration: BoxDecoration(
                  color: i >= selected.$1 && i <= selected.$2
                      ? VistaColors.accent
                      : VistaColors.surfaceRaised,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Two-thumb range slider on the Vista track (4pt, accent between the
/// thumbs, 24pt light thumbs), snapping to [divisions].
class VistaRangeSlider extends StatelessWidget {
  const VistaRangeSlider({
    super.key,
    required this.values,
    required this.onChanged,
    this.divisions = 10,
    this.semanticFormatter,
  });

  final RangeValues values;
  final ValueChanged<RangeValues> onChanged;
  final int divisions;
  final String Function(double)? semanticFormatter;

  @override
  Widget build(BuildContext context) {
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: 4,
        activeTrackColor: VistaColors.accent,
        inactiveTrackColor: VistaColors.surfaceRaised,
        thumbColor: VistaColors.textPrimary,
        overlayShape: SliderComponentShape.noOverlay,
        rangeThumbShape: const RoundRangeSliderThumbShape(
          enabledThumbRadius: 12,
          elevation: 0,
          pressedElevation: 0,
        ),
        rangeTickMarkShape: const RoundRangeSliderTickMarkShape(
          tickMarkRadius: 0,
        ),
        rangeTrackShape: const RoundedRectRangeSliderTrackShape(),
        showValueIndicator: ShowValueIndicator.never,
      ),
      child: SizedBox(
        height: 24,
        child: RangeSlider(
          values: values,
          divisions: divisions,
          semanticFormatterCallback: semanticFormatter,
          onChanged: (v) {
            // Keep at least one bucket selected.
            if (v.end - v.start >= 1 / divisions - 1e-9) onChanged(v);
          },
        ),
      ),
    );
  }
}

/// The line under a market's price (Figma 232:159, "24h change · V3"): an
/// arrow, the move in money and percent in the direction's colour, then the
/// window in grey, e.g. "▲ $798.00 (1.20%)  Past 24 hours".
class VistaChangeLine extends StatelessWidget {
  const VistaChangeLine({
    super.key,
    required this.up,
    required this.percent,
    this.amount,
    this.window = 'Past 24 hours',
  });

  final bool up;

  /// Unsigned, e.g. "$798.00"; the arrow carries the direction. Null shows
  /// the percent alone.
  final String? amount;

  /// Unsigned, e.g. "1.20%".
  final String percent;
  final String window;

  @override
  Widget build(BuildContext context) {
    final color = up ? VistaColors.long : VistaColors.short;
    return Semantics(
      label: amount == null
          ? '${up ? 'Up' : 'Down'} $percent, $window'
          : '${up ? 'Up' : 'Down'} $amount, $percent, $window',
      excludeSemantics: true,
      // Figma done 186:2462 "24h change": the arrow, amount and percent in
      // 15 Semibold in the direction colour, then the window in 15 Medium.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          children: [
            Text(
              '${up ? '▲' : '▼'} '
              '${amount == null ? percent : '$amount ($percent)'}',
              style: VistaType.figures(VistaType.bodyDense)
                  .copyWith(color: color),
            ),
            const SizedBox(width: VistaSpace.sm),
            Text(
              window,
              style: VistaType.bodyDense.copyWith(
                fontWeight: FontWeight.w500,
                color: VistaColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
