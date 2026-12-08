import 'package:flutter/widgets.dart';

import '../tokens/vista_colors.dart';
import '../tokens/vista_metrics.dart';
import '../tokens/vista_typography.dart';

/// One line of a printed receipt: a mono label in upper case, a dotted
/// leader, and the value.
///
/// The leader is what makes a block of facts read as a receipt rather than
/// a settings list, and it joins a short label to a far value without a
/// border or a column. It shrinks to nothing before the value is cut: a
/// long value takes the room, and wraps under the label only when even that
/// is not enough (1.3x text on a 320 phone).
///
/// The value says what it is in plain words ("Bull", "128 Bull / 76 Bear");
/// colour, when given, only repeats a direction the words already state.
class VistaReceiptRow extends StatelessWidget {
  const VistaReceiptRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
    this.labelColor,
  });

  final String label;
  final String value;

  /// [VistaColors.long] / [VistaColors.short] for a side, else Paper.
  final Color? valueColor;

  /// The label's colour where Figma tints it (an order receipt's TAKE
  /// PROFIT green, STOP LOSS red).
  final Color? labelColor;

  /// Figma: 9 between the label, the leader and the value.
  static const double _gap = 9;

  /// The shortest leader still worth drawing; below it the row wraps.
  static const double _minLeader = 16;

  @override
  Widget build(BuildContext context) {
    final valueStyle = valueColor == null
        ? VistaType.monoValue
        : VistaType.monoValue.copyWith(color: valueColor);
    final labelStyle = labelColor == null
        ? VistaType.monoLabel
        : VistaType.monoLabel.copyWith(color: labelColor);
    final labelText = Text(label.toUpperCase(), style: labelStyle);
    final valueText = Text(value, style: valueStyle, textAlign: TextAlign.end);
    return Semantics(
      label: '$label, $value',
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) {
          final scaler = MediaQuery.textScalerOf(context);
          double width(String s, TextStyle style) {
            final p = TextPainter(
              text: TextSpan(text: s, style: style),
              textDirection: TextDirection.ltr,
              textScaler: scaler,
              maxLines: 1,
            )..layout();
            return p.width;
          }

          final need =
              width(label.toUpperCase(), labelStyle) +
              width(value, valueStyle) +
              _gap * 2 +
              _minLeader;
          if (need > box.maxWidth) {
            // Too long for one line: label over value, no leader.
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                labelText,
                const SizedBox(height: VistaSpace.xxs),
                Text(value, style: valueStyle),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              labelText,
              const SizedBox(width: _gap),
              const Expanded(
                child: Padding(
                  // Sits on the baseline, like Figma's line at the row's foot.
                  padding: EdgeInsets.only(bottom: 3),
                  child: VistaDottedLeader(),
                ),
              ),
              const SizedBox(width: _gap),
              valueText,
            ],
          );
        },
      ),
    );
  }
}

/// A run of round dots: the receipt leader, and the entry leader on a chart
/// (S1). Figma: 1.6 weight, dash 1.1 / gap 5.4, round caps, #3B3833 on a
/// receipt.
class VistaDottedLeader extends StatelessWidget {
  const VistaDottedLeader({
    super.key,
    this.color = VistaColors.leader,
    this.dot = 1.6,
    this.pitch = 6.5,
  });

  final Color color;

  /// Dot diameter.
  final double dot;

  /// Centre to centre.
  final double pitch;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: dot,
    width: double.infinity,
    child: CustomPaint(painter: _DotsPainter(color, dot, pitch)),
  );
}

class _DotsPainter extends CustomPainter {
  const _DotsPainter(this.color, this.dot, this.pitch);

  final Color color;
  final double dot;
  final double pitch;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final r = dot / 2;
    for (var x = r; x <= size.width - r; x += pitch) {
      canvas.drawCircle(Offset(x, size.height / 2), r, paint);
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) =>
      old.color != color || old.dot != dot || old.pitch != pitch;
}

/// A word in the receipt's dot matrix, as large as fits [maxWidth] up to a
/// [maxCell] cell (Figma's order receipts: FILLED at a 9.25 cell, the
/// longer SUBMITTED scaled down to 6.23 to fit the same band), centred in a
/// box [height] tall. Drawn, so it needs no font; [spoken] is what a
/// screen reader hears.
class VistaMatrixWord extends StatelessWidget {
  const VistaMatrixWord(
    this.word, {
    super.key,
    required this.color,
    required this.spoken,
    this.maxCell = 9.25,
    this.height = 63.12,
  });

  final String word;
  final Color color;
  final String spoken;
  final double maxCell;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    label: spoken,
    excludeSemantics: true,
    child: LayoutBuilder(
      builder: (context, box) {
        final cells = word.length * 6 - 1;
        final cell = box.maxWidth.isFinite
            ? (box.maxWidth / cells).clamp(1.0, maxCell)
            : maxCell;
        final size = Size(cells * cell, 7 * cell);
        return SizedBox(
          height: height,
          child: Align(
            alignment: Alignment.centerLeft,
            child: CustomPaint(
              size: size,
              painter: _MatrixPainter(word, color, cell),
            ),
          ),
        );
      },
    ),
  );
}

class _MatrixPainter extends CustomPainter {
  const _MatrixPainter(this.word, this.color, this.cell);

  final String word;
  final Color color;
  final double cell;

  /// The dot’s share of its cell (7.62 of 9.25 on a receipt).
  static const double dotShare = .824;

  /// Rows top to bottom, five bits each, left bit first.
  static const _glyphs = <String, List<int>>{
    'A': [0x0E, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11],
    // B, E, F, L, M, S, U: copied from Figma's receipt words (done
    // 376:4086 SUBMITTED, 96:2250 FILLED).
    'B': [0x1E, 0x11, 0x11, 0x1E, 0x11, 0x11, 0x1E],
    'C': [0x0E, 0x11, 0x10, 0x10, 0x10, 0x11, 0x0E],
    'D': [0x1E, 0x11, 0x11, 0x11, 0x11, 0x11, 0x1E],
    'E': [0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x1F],
    'F': [0x1F, 0x10, 0x10, 0x1E, 0x10, 0x10, 0x10],
    'L': [0x10, 0x10, 0x10, 0x10, 0x10, 0x10, 0x1F],
    'M': [0x11, 0x1B, 0x15, 0x15, 0x11, 0x11, 0x11],
    'P': [0x1E, 0x11, 0x11, 0x1E, 0x10, 0x10, 0x10],
    'S': [0x0F, 0x10, 0x10, 0x0E, 0x01, 0x01, 0x1E],
    'U': [0x11, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E],
    'G': [0x0F, 0x10, 0x10, 0x13, 0x11, 0x11, 0x0F],
    'H': [0x11, 0x11, 0x11, 0x1F, 0x11, 0x11, 0x11],
    'I': [0x1F, 0x04, 0x04, 0x04, 0x04, 0x04, 0x1F],
    'J': [0x07, 0x02, 0x02, 0x02, 0x02, 0x12, 0x0C],
    'N': [0x11, 0x19, 0x15, 0x13, 0x11, 0x11, 0x11],
    'O': [0x0E, 0x11, 0x11, 0x11, 0x11, 0x11, 0x0E],
    'R': [0x1E, 0x11, 0x11, 0x1E, 0x14, 0x12, 0x11],
    'T': [0x1F, 0x04, 0x04, 0x04, 0x04, 0x04, 0x04],
    'W': [0x11, 0x11, 0x11, 0x15, 0x15, 0x15, 0x0A],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final dot = cell * dotShare; // DESIGN_LANGUAGE §2b: 6.4 in an 8 cell
    final inset = (cell - dot) / 2;
    final radius = Radius.circular(dot * .26);
    for (var i = 0; i < word.length; i++) {
      final rows = _glyphs[word[i]]!;
      final left = i * 6 * cell;
      for (var y = 0; y < 7; y++) {
        for (var x = 0; x < 5; x++) {
          if (rows[y] & (0x10 >> x) == 0) continue;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(
                left + x * cell + inset,
                y * cell + inset,
                dot,
                dot,
              ),
              radius,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_MatrixPainter old) =>
      old.word != word || old.color != color || old.cell != cell;
}

/// The receipt's torn foot: half-circles (10.9 across, 19.6 apart, the first
/// 13.1 in) bitten out of the bottom edge.
class VistaReceiptPerforation extends CustomClipper<Path> {
  const VistaReceiptPerforation();

  static const double _d = 10.9;
  static const double _pitch = 19.6;
  static const double _first = 13.1;

  @override
  Path getClip(Size size) {
    final body = Path()..addRect(Offset.zero & size);
    final bites = Path();
    for (var x = _first; x + _d <= size.width; x += _pitch) {
      bites.addOval(Rect.fromLTWH(x, size.height - _d / 2, _d, _d));
    }
    return Path.combine(PathOperation.difference, body, bites);
  }

  @override
  bool shouldReclip(VistaReceiptPerforation old) => false;
}
