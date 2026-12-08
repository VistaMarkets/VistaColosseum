import 'package:flutter/widgets.dart';

import '../tokens/vista_colors.dart';
import '../tokens/vista_metrics.dart';
import '../tokens/vista_typography.dart';
import 'vista_icon.dart';
import 'vista_pressable.dart';

/// Text glyph (e.g. "↗", "•••") centred in a 44pt tap target.
class VistaGlyphButton extends StatelessWidget {
  const VistaGlyphButton({
    super.key,
    required this.glyph,
    required this.semanticLabel,
    this.size = 15,
    this.onPressed,
  });

  final String glyph;
  final String semanticLabel;
  final double size;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: VistaPressable(
        scale: 0.95,
        onTap: onPressed,
        child: SizedBox.square(
          dimension: VistaSize.tapTarget,
          child: Center(
            child: Text(
              glyph,
              style: VistaType.headline.copyWith(fontSize: size),
            ),
          ),
        ),
      ),
    );
  }
}

/// Centred bold figure over a small label, e.g. "62 / Settled".
class VistaCountStat extends StatelessWidget {
  const VistaCountStat({
    super.key,
    required this.value,
    required this.label,
    this.valueColor = VistaColors.textPrimary,
    this.onPressed,
  });

  final String value;
  final String label;
  final Color valueColor;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: VistaType.subhead.copyWith(
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: VistaType.caption.copyWith(color: VistaColors.textMuted),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
    if (onPressed == null) return body;
    return Semantics(
      button: true,
      label: '$value $label',
      excludeSemantics: true,
      child: VistaPressable(scale: 0.95, onTap: onPressed, child: body),
    );
  }
}

/// Filter pill; the selected one is light with dark text.
class VistaFilterChip extends StatelessWidget {
  const VistaFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
    this.accent = false,
    this.prominent = false,
    this.tab = false,
    this.compactTab = false,
    this.horizontalPadding,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  /// Sort-chip style: accent when selected, grey text when not.
  final bool accent;

  /// A section's own sort row (Explore's Markets, Figma done 120:2290): a
  /// [prominentHeight] pill in 15 Semibold, idle chips on
  /// [VistaColors.surface] with secondary text, the selected one
  /// [VistaColors.action]. Taller than the 30pt filter because it is the
  /// section's only control, not one of a dense row of filters.
  final bool prominent;

  /// A page's panel tabs as chips (the trade page's Market, Callers, Book;
  /// Figma done 186:2462 "Tabs · chips"): the [prominent] pill with 16pt
  /// sides and the label in 15 Bold.
  final bool tab;

  /// The inbox tabs, with the same label and colors in a 30pt pill.
  final bool compactTab;

  /// Side padding when the Figma variant differs from the default chip.
  final double? horizontalPadding;

  static const double _height = 30;
  static const double prominentHeight = 36;

  @override
  Widget build(BuildContext context) {
    final Color fill;
    final Color ink;
    final tabStyle = tab || compactTab;
    final pill = prominent || tabStyle;
    if (pill) {
      fill = selected ? VistaColors.action : VistaColors.surface;
      ink = selected ? VistaColors.onAction : VistaColors.textSecondary;
    } else {
      fill = selected
          ? (accent ? VistaColors.accent : VistaColors.textPrimary)
          : VistaColors.surfaceRaised;
      ink = selected
          ? (accent ? VistaColors.onAccent : VistaColors.ink)
          : (accent ? VistaColors.textChip : VistaColors.textPrimary);
    }
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: VistaPressable(
        scale: 0.95,
        feel: VistaFeel.select,
        onTap: onPressed,
        child: SizedBox(
          height: VistaSize.tapTarget,
          child: Center(
            widthFactor: 1,
            child: Container(
              height: compactTab || !pill ? _height : prominentHeight,
              padding: EdgeInsets.symmetric(
                horizontal:
                    horizontalPadding ??
                    (tab
                        ? VistaSpace.gutter
                        : prominent
                        ? VistaSpace.xxl
                        : VistaSpace.xl),
              ),
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(VistaRadius.pill),
              ),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  // Figma: 15 Semibold on a sort chip, 15 Bold on a tab.
                  style:
                      (pill
                              ? VistaType.bodyDense.copyWith(
                                  fontWeight: tabStyle
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                )
                              : VistaType.body)
                          .copyWith(color: ink),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A call receipt in a timeline: rail segment, title, and a coloured lead
/// with quieter detail.
class VistaReceipt extends StatelessWidget {
  const VistaReceipt({
    super.key,
    required this.railAsset,
    required this.title,
    required this.lead,
    required this.leadColor,
    required this.detail,
    this.railHeight,
    this.compact = false,
    this.onTap,
  });

  /// Opens the receipt's detail.
  final VoidCallback? onTap;

  /// Rail vector (10 wide, 56 tall).
  final String railAsset;

  /// Overrides the rail height (e.g. 54 in the compact record panel).
  final double? railHeight;

  /// Tighter spacing, no bottom padding (the rail sets the row height).
  final bool compact;
  final String title;
  final String lead;
  final Color leadColor;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final meta = VistaType.chip.copyWith(fontWeight: FontWeight.w500);
    final row = _row(meta);
    if (onTap == null) return row;
    return Semantics(
      button: true,
      label: '$title, $lead',
      excludeSemantics: true,
      child: VistaPressable(scale: 0.98, onTap: onTap, child: row),
    );
  }

  Widget _row(TextStyle meta) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        VistaIcon(railAsset, size: 10, height: railHeight ?? 56),
        const SizedBox(width: VistaSpace.xl),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: compact ? 0 : VistaSpace.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: VistaType.subhead),
                SizedBox(height: compact ? 3 : VistaSpace.xs),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: lead,
                        style: meta.copyWith(
                          fontWeight: FontWeight.w700,
                          color: leadColor,
                        ),
                      ),
                      TextSpan(text: '   $detail'),
                    ],
                  ),
                  style: meta.copyWith(color: VistaColors.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
