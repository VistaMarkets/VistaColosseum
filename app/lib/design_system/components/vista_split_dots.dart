import 'package:flutter/material.dart';

import '../tokens/vista_colors.dart';
import '../tokens/vista_metrics.dart';
import '../tokens/vista_typography.dart';
import 'vista_widget_card.dart';

/// Which way something leans, and how far: square dots split at a centre
/// mark, [perSide] a side, the short side filling left from the centre in
/// pink and the long side right in green. Which side fills says the
/// direction without colour; how far says how much.
///
/// Each side's share is out of the whole (0 to 1), rounded to whole dots;
/// a side with any share keeps at least one dot. Used by People's "Where
/// they stand" (each side out of everyone you follow) and Explore's
/// "Where the market leans" (each side its share of open interest), so the
/// two read as one (owner, 2026-12-02). The square dots are the brand's dot
/// matrix (DESIGN_LANGUAGE §2b), as the order book's depth uses it.
class VistaSplitDots extends StatelessWidget {
  const VistaSplitDots({
    super.key,
    required this.long,
    required this.short,
    this.dot = 4,
    this.gap = 2,
  });

  /// Each side's share of the whole, 0 to 1.
  final double long;
  final double short;

  /// A dot's side and the space between: 4 and 2 in a card, 8 and 3 on a
  /// full row.
  final double dot;
  final double gap;

  /// Dots a side.
  static const perSide = 5;

  /// The centre mark's width.
  static const markWidth = 1.5;

  /// The width at [dot] and [gap]: ten dots, ten gaps (one each side of the
  /// mark) and the mark.
  static double widthOf({double dot = 4, double gap = 2}) =>
      2 * perSide * dot + 2 * perSide * gap + markWidth;

  /// The empty dot: Paper at 6%, the order book's dot track; the centre
  /// mark: Paper at 40%.
  static final Color _track = VistaColors.paper.withValues(alpha: .06);
  static final Color _mark = VistaColors.paper.withValues(alpha: .4);

  @override
  Widget build(BuildContext context) {
    int dots(double share) => share <= 0
        ? 0
        : (share.clamp(0, 1) * perSide).round().clamp(1, perSide);
    final shorts = dots(short), longs = dots(long);
    Widget square(Color c) => Container(
      width: dot,
      height: dot,
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(dot / 5),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Short side: filled from the centre outward, so the dots nearest
        // the mark fill first.
        for (var i = perSide - 1; i >= 0; i--) ...[
          square(i < shorts ? VistaColors.short : _track),
          SizedBox(width: gap),
        ],
        Container(
          width: markWidth,
          height: dot + 6,
          decoration: BoxDecoration(
            color: _mark,
            borderRadius: BorderRadius.circular(markWidth / 2),
          ),
        ),
        for (var i = 0; i < perSide; i++) ...[
          SizedBox(width: gap),
          square(i < longs ? VistaColors.long : _track),
        ],
      ],
    );
  }
}

/// One row of a [VistaSplitTable]: a name and each side's share, 0 to 1.
typedef VistaSplitRow = ({String name, double long, double short});

/// A few names, each with its [VistaSplitDots], inside a [VistaWidgetCard]:
/// a table so the dots line up whatever the names' widths. On a narrow
/// phone at large text, where a name and its dots don't fit on one line,
/// the dots go under the name rather than shrinking to nothing. Shared by
/// People's "Where they stand" and Explore's "Where the market leans".
class VistaSplitTable extends StatelessWidget {
  const VistaSplitTable({super.key, required this.rows, this.cardWidth});

  final List<VistaSplitRow> rows;

  /// The card's width, when known, which decides between one line and two.
  final double? cardWidth;

  /// Whether every name and its dots fit on one line in the card, less
  /// its padding, at the phone's text size.
  bool _stacked(BuildContext context) {
    final w = cardWidth;
    if (w == null) return false;
    final scaler = MediaQuery.textScalerOf(context);
    var widest = 0.0;
    for (final r in rows) {
      final p = TextPainter(
        text: TextSpan(text: r.name, style: VistaType.bodyDense),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      if (p.width > widest) widest = p.width;
      p.dispose();
    }
    final need = widest + VistaSpace.sm + VistaSplitDots.widthOf();
    return need > w - 2 * VistaSpace.gutter;
  }

  @override
  Widget build(BuildContext context) {
    Widget dots(VistaSplitRow r) =>
        VistaSplitDots(long: r.long, short: r.short);
    if (_stacked(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: VistaSpace.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    r.name,
                    style: VistaType.bodyDense,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: VistaSpace.xxs),
                  Align(alignment: Alignment.centerLeft, child: dots(r)),
                ],
              ),
            ),
        ],
      );
    }
    return Table(
      columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth()},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        for (final r in rows)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.only(
                  right: VistaSpace.sm,
                  bottom: VistaSpace.xs,
                ),
                child: Text(r.name, style: VistaType.bodyDense),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: VistaSpace.xs),
                child: Align(alignment: Alignment.centerRight, child: dots(r)),
              ),
            ],
          ),
      ],
    );
  }
}
