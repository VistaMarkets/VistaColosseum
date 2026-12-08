import 'package:flutter/widgets.dart';

import '../tokens/vista_colors.dart';
import '../tokens/vista_metrics.dart';
import '../tokens/vista_typography.dart';
import 'vista_icon.dart';
import 'vista_pressable.dart';

/// Rounded card row: leading mark, title over a coloured tag, a spark chart,
/// and a coloured value over its percentage. Used for positions.
class VistaListRow extends StatelessWidget {
  const VistaListRow({
    super.key,
    required this.leading,
    required this.title,
    required this.tag,
    required this.tagColor,
    this.sparkAsset,
    this.chart,
    this.tagNote,
    required this.value,
    required this.change,
    required this.valueColor,
    this.changeColor,
    this.onPressed,
    this.color = VistaColors.surface,
  });

  /// 30×30 mark — see [VistaListRow.coin] and [VistaListRow.initial].
  final Widget leading;
  final String title;
  final String tag;
  final Color tagColor;

  /// Muted words after the tag, e.g. "closed 2d ago".
  final String? tagNote;

  /// Spark chart vector (88×30), unless a live [chart] is given.
  final String? sparkAsset;

  /// A live chart in the spark's 88×30 slot, in place of [sparkAsset].
  final Widget? chart;
  final String value;
  final String change;
  final Color valueColor;

  /// The line under [value], where it isn't a gain or loss in
  /// [valueColor]: an order's "3.8% below" is a distance, so it is muted.
  final Color? changeColor;
  final VoidCallback? onPressed;

  /// Coin artwork as the leading mark.
  static Widget coin(String asset) =>
      VistaIcon(asset, size: 30.588, height: VistaSize.listLeading);

  /// Tinted circle with an initial, for people rather than assets.
  static Widget initial(String letter) => Container(
    width: VistaSize.listLeading,
    height: VistaSize.listLeading,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: VistaColors.accentTint,
      shape: BoxShape.circle,
    ),
    child: Text(
      letter,
      style: VistaType.body.copyWith(color: VistaColors.accent),
    ),
  );

  /// The card's fill. [VistaColors.surfaceRaised] on a sheet that is
  /// itself [VistaColors.surface], or the card vanishes and its padding
  /// reads as a stray indent.
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onPressed != null,
      label: '$title, $tag, $value, $change',
      excludeSemantics: true,
      child: VistaPressable(
        scale: 0.98,
        onTap: onPressed,
        child: Container(
          constraints: const BoxConstraints(minHeight: 59),
          padding: const EdgeInsets.symmetric(
            horizontal: VistaSpace.gutter,
            vertical: VistaSpace.xl,
          ),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(VistaRadius.card),
          ),
          // On a narrow phone at large text the spark chart goes before the
          // name does: it is decoration, the name and side are the row.
          child: LayoutBuilder(
            builder: (context, box) {
              final spark =
                  (chart != null || sparkAsset != null) &&
                  box.maxWidth -
                          VistaSize.listLeading -
                          _sparkSlot -
                          _valueMinWidth -
                          2 * VistaSpace.lg >=
                      MediaQuery.textScalerOf(context).scale(_minNameWidth);
              return Row(
                children: [
                  leading,
                  const SizedBox(width: VistaSpace.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: VistaType.subhead,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: VistaSpace.xxs),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: tag,
                                style: TextStyle(color: tagColor),
                              ),
                              if (tagNote != null)
                                TextSpan(
                                  text: '   $tagNote',
                                  style: const TextStyle(
                                    color: VistaColors.textMuted,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                            ],
                          ),
                          style: VistaType.labelStrong,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: VistaSpace.lg),
                  if (!spark)
                    const SizedBox.shrink()
                  else if (chart != null) ...[
                    SizedBox(width: 88, height: 30, child: chart),
                    // Clear of the live end dot on the chart's edge.
                    const SizedBox(width: VistaSpace.xl),
                  ] else if (sparkAsset != null) ...[
                    // Spark chart; the vector bleeds 0.85% past each side.
                    SizedBox(
                      width: 88,
                      height: 30,
                      child: OverflowBox(
                        maxWidth: 88 * 1.017,
                        child: VistaIcon(
                          sparkAsset!,
                          size: 88 * 1.017,
                          height: 30,
                        ),
                      ),
                    ),
                    const SizedBox(width: VistaSpace.lg),
                  ],
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: _valueMinWidth),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          value,
                          style: VistaType.figures(VistaType.headline)
                              .copyWith(color: valueColor),
                        ),
                        const SizedBox(height: VistaSpace.xxs),
                        Text(
                          change,
                          style: VistaType.figures(VistaType.label).copyWith(
                            fontWeight: FontWeight.w500,
                            color: changeColor ?? valueColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// The spark chart and the gap after it.
  static const double _sparkSlot = 88 + VistaSpace.xl;
  static const double _valueMinWidth = 64;

  /// The least room the name keeps before the spark chart is dropped, at
  /// 1× text.
  static const double _minNameWidth = 96;
}
