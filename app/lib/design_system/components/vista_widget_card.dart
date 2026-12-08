import 'package:flutter/widgets.dart';

import '../tokens/vista_colors.dart';
import '../tokens/vista_metrics.dart';
import '../tokens/vista_typography.dart';
import 'vista_pressable.dart';

/// The redesign's small card: one label, one figure, one line under it
/// (Figma `Widget / Record`, `Widget / Network`, `Widget / Your circle`,
/// `Widget / BIGGEST MARKET`; 179 × 108 in a [VistaWidgetPair]).
///
/// It replaced the big hero cards on Portfolio, People and Explore traders:
/// a glanceable number, two to a row, each opening the page behind it. A
/// widget never carries more than one figure; something that needs a table
/// is a page.
///
/// Surface fill, 24 radius, no border. The label is upper case in
/// [VistaColors.textSecondary]; what goes under it is the [child], usually a
/// [VistaWidgetFigure].
class VistaWidgetCard extends StatelessWidget {
  const VistaWidgetCard({
    super.key,
    required this.label,
    required this.child,
    this.onTap,
    this.semanticsLabel,
    this.dense = false,
  });

  /// A widget with nothing to show yet (Figma `Widget / Your calls · empty`):
  /// the label, a line saying so, and where to go about it ("Make a call ›").
  /// Never a zero dressed as a figure.
  VistaWidgetCard.empty({
    super.key,
    required this.label,
    required String line,
    required String action,
    required VoidCallback this.onTap,
  }) : semanticsLabel = '$label. $line. $action',
       dense = false,
       child = _EmptyBody(line: line, action: action);

  final String label;
  final Widget child;

  /// Opens the page behind the widget. Null for a widget that is only a
  /// read-out.
  final VoidCallback? onTap;

  /// What VoiceOver reads for the whole card. Defaults to the label alone,
  /// with the child's own semantics after it.
  final String? semanticsLabel;

  /// The record card on a trader market (Figma 473:5438): 88 tall, the
  /// label in [VistaType.capsLabel] 4 above the figure, 10 under the last
  /// line. Pair it with a dense [VistaWidgetFigure].
  final bool dense;

  /// Figma: 179 × 108 at 402 wide. A minimum, so 1.3x text grows the card
  /// rather than cutting it.
  static const double minHeight = 108;
  static const double denseMinHeight = 88;
  static const double _radius = 24;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      constraints: BoxConstraints(
        minHeight: dense ? denseMinHeight : minHeight,
      ),
      padding: EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        VistaSpace.xxl,
        VistaSpace.gutter,
        dense ? VistaSpace.lg : VistaSpace.xxl,
      ),
      decoration: BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.circular(_radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: dense
                ? VistaType.capsLabel
                : VistaType.label.copyWith(color: VistaColors.textSecondary),
          ),
          SizedBox(height: dense ? VistaSpace.xs : VistaSpace.lg),
          child,
        ],
      ),
    );
    final labelled = semanticsLabel == null
        ? card
        : Semantics(label: semanticsLabel, excludeSemantics: true, child: card);
    if (onTap == null) return labelled;
    return Semantics(
      button: true,
      child: VistaPressable(scale: 0.98, onTap: onTap, child: labelled),
    );
  }
}

/// The body of a widget card: a big figure, an optional word after it
/// ("74% right"), and one muted line under it ("39 of 53 settled").
class VistaWidgetFigure extends StatelessWidget {
  const VistaWidgetFigure({
    super.key,
    required this.value,
    this.unit,
    this.detail,
    this.detailColor,
    this.dense = false,
  });

  final String value;

  /// The 22 Bold figure of a dense [VistaWidgetCard] (Figma 473:5438).
  final bool dense;

  /// A word set after the figure in the quiet style.
  final String? unit;
  final String? detail;

  /// For a direction already stated in the words (a ▲ or ▼ change).
  final Color? detailColor;

  @override
  Widget build(BuildContext context) {
    final quiet = VistaType.bodyMedium.copyWith(color: VistaColors.textMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Scales down rather than cutting a long figure on a 320 phone.
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: dense ? VistaType.sectionCalm : VistaType.displayMedium,
              ),
              if (unit != null) ...[
                const SizedBox(width: VistaSpace.xs),
                Text(unit!, style: VistaType.subheadMuted),
              ],
            ],
          ),
        ),
        if (detail != null) ...[
          SizedBox(height: dense ? VistaSpace.xs : VistaSpace.xxs),
          Text(
            detail!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: detailColor == null
                ? quiet
                : quiet.copyWith(color: detailColor),
          ),
        ],
      ],
    );
  }
}

class _EmptyBody extends StatelessWidget {
  const _EmptyBody({required this.line, required this.action});

  final String line;
  final String action;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(line, style: VistaType.tab),
      const SizedBox(height: VistaSpace.md),
      Text(
        '$action  ›',
        style: VistaType.body.copyWith(color: VistaColors.textMuted),
      ),
    ],
  );
}

/// Two widget cards side by side, the same height, 12 apart (Figma `Pair`,
/// 370 wide). Each takes half; on a 320 phone each is 146 wide and the
/// figure scales down before anything is cut.
class VistaWidgetPair extends StatelessWidget {
  const VistaWidgetPair({super.key, required this.left, required this.right});

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: left),
        const SizedBox(width: VistaSpace.xl),
        Expanded(child: right),
      ],
    ),
  );
}

/// Two [VistaWidgetCard]s side by side, as tall as the taller one's
/// content and no taller (People's "Your circle" and "Where they stand",
/// Explore's "Your favorites" and "Where the market leans"). Each side is
/// built with the card's width, read above the [IntrinsicHeight], which
/// cannot measure a LayoutBuilder inside it.
class VistaWidgetCardPair extends StatelessWidget {
  const VistaWidgetCardPair({
    super.key,
    required this.left,
    required this.right,
  });

  final Widget Function(double cardWidth) left;
  final Widget Function(double cardWidth) right;

  static const double gap = VistaSpace.xl;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = (box.maxWidth - gap) / 2;
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: left(w)),
            const SizedBox(width: gap),
            Expanded(child: right(w)),
          ],
        ),
      );
    },
  );
}
