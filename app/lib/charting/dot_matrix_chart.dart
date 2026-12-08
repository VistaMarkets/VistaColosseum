import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../design_system/tokens/vista_motion.dart';

import '../design_system/tokens/vista_colors.dart';
import 'brand_chart.dart';
import 'chart_morph.dart';

/// The measurements of one of Figma's "Chart · dot-matrix fill" variants.
@immutable
class DotMatrixStyle {
  const DotMatrixStyle({
    required this.pitchX,
    required this.pitchY,
    required this.dot,
    required this.left,
    required this.right,
    required this.top,
    required this.bottom,
    required this.tile,
    required this.gap,
    required this.bands,
    this.flatAt = .5,
    this.showLeader = true,
    this.grid,
  });

  /// Dot grid: column and row pitch, and the square dot's side.
  final double pitchX;
  final double pitchY;
  final double dot;

  /// The line's inset from the left, and the room at the right for the end
  /// square.
  final double left;
  final double right;

  /// The line's band, as shares of the height.
  final double top;
  final double bottom;

  /// The live end's square.
  final double tile;

  /// The first dot this far under the line.
  final double gap;

  /// Band edges (points under the line) and their opacity; past the last,
  /// nothing: the fill thins to nothing (brand kit 08).
  final List<(double, double)> bands;

  /// With nothing to draw, the leader alone at this share of the height.
  final double flatAt;
  final bool showLeader;

  /// The brand kit's dot grid behind the plot (column and row pitch), on
  /// charts big enough for it; none on small cards, where it is noise.
  final (double, double)? grid;

  /// The Favorites card (done 120:2290, 147 × 56).
  static const favorite = DotMatrixStyle(
    pitchX: 4,
    pitchY: 4,
    dot: 2,
    left: 2,
    right: 8,
    top: .159,
    bottom: .652,
    tile: 6,
    gap: 3,
    bands: [(9, .55), (22, .30), (36, .14)],
  );

  /// Portfolio's balance (done 103:1984, 368 × 120).
  static const portfolio = DotMatrixStyle(
    pitchX: 6.5,
    pitchY: 6,
    dot: 2,
    left: 2,
    right: 8,
    top: .15,
    bottom: .9,
    tile: 8,
    gap: 6,
    bands: [(24, .55), (48, .30), (84, .14)],
    // The empty frame (636:5423): the leader 95 down the 120.
    flatAt: 95 / 120,
  );

  /// The order ticket's compact, edge-to-edge price history.
  static const order = DotMatrixStyle(
    pitchX: 5.5,
    pitchY: 5,
    dot: 1.5,
    left: 0,
    right: 4,
    top: .1,
    bottom: .86,
    tile: 7,
    gap: 4,
    bands: [(25, .55), (55, .30), (95, .14)],
    showLeader: false,
    grid: (BrandChartPainter.gridPitch, BrandChartPainter.gridPitch),
  );
}

/// Figma's "Chart · dot-matrix fill", drawn to a [DotMatrixStyle] and to
/// the brand kit's line chart (section 08, as [BrandChartPainter]):
///
/// - the leader at the level the period opened: the receipt's dotted
///   leader, 1.5pt round dots 6 apart, in [VistaColors.textSecondary];
/// - the line, 2pt with round ends and joins, in one colour by direction:
///   green when it ends at or above the open, red below. Down days turn the
///   line and the fill red together;
/// - square dots on the style's grid under the line, in bands that thin
///   with depth to nothing;
/// - a square at the live end in that colour, with a soft halo;
/// - on charts that have one, the dot grid behind (Paper at 0.10).
///
/// It adds no data: [values] are drawn as given, oldest first, measured
/// against [open]. With fewer than two values it draws the leader alone,
/// at the style's [DotMatrixStyle.flatAt].
class VistaDotMatrixChart extends StatefulWidget {
  const VistaDotMatrixChart({
    super.key,
    required this.values,
    required this.open,
    this.height = 56,
    this.style = DotMatrixStyle.favorite,
    this.lineColor,
    this.morphKey,
  });

  /// When this changes (a timeframe picked), the line, its fill and the
  /// leader reshape from what is on screen into the new series over
  /// [VistaMotion.morph] (`chart_morph.dart`); a live tick keeps the key
  /// and redraws at once. Null never morphs, nor does Reduce Motion.
  final Object? morphKey;

  final List<double> values;

  /// Where the period opened: the leader, and the line's colour boundary.
  final double open;
  final double height;
  final DotMatrixStyle style;
  final Color? lineColor;

  @override
  State<VistaDotMatrixChart> createState() => _VistaDotMatrixChartState();
}

class _VistaDotMatrixChartState extends State<VistaDotMatrixChart>
    with SingleTickerProviderStateMixin {
  late final _t = AnimationController(vsync: this, duration: VistaMotion.morph)
    ..value = 1;

  /// The line and leader as last painted, as shares of the canvas.
  DotMatrixShape? _shown;

  /// Where a running morph starts.
  DotMatrixShape? _from;

  @override
  void didUpdateWidget(VistaDotMatrixChart old) {
    super.didUpdateWidget(old);
    if (widget.morphKey != null &&
        old.morphKey != null &&
        widget.morphKey != old.morphKey &&
        _shown != null &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _from = _shown;
      _t.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: widget.height,
    child: AnimatedBuilder(
      animation: _t,
      builder: (context, _) => CustomPaint(
        size: Size.infinite,
        painter: DotMatrixChartPainter(
          values: widget.values,
          open: widget.open,
          style: widget.style,
          lineColor: widget.lineColor,
          from: _t.value < 1 ? _from : null,
          t: VistaMotion.enter.transform(_t.value),
          onPainted: (shape) => _shown = shape,
        ),
      ),
    ),
  );
}

/// A dot-matrix line as painted, as shares of its canvas: where the next
/// morph starts.
typedef DotMatrixShape = ({List<Offset> line, double lead});

class DotMatrixChartPainter extends CustomPainter {
  const DotMatrixChartPainter({
    required this.values,
    required this.open,
    this.style = DotMatrixStyle.favorite,
    this.lineColor,
    this.from,
    this.t = 1,
    this.onPainted,
  });

  /// Mid-morph: the shape the line is leaving, [t] of the way to [values].
  final DotMatrixShape? from;
  final double t;

  /// Told the shape each paint draws, so a morph can start from it.
  final ValueChanged<DotMatrixShape>? onPainted;

  final List<double> values;
  final double open;
  final DotMatrixStyle style;
  final Color? lineColor;

  static const double lineWidth = 2;

  /// The series in canvas points, and the leader's height.
  static (List<Offset>, double) layout(
    List<double> values,
    double open,
    Size size, [
    DotMatrixStyle style = DotMatrixStyle.favorite,
  ]) {
    final lo = math.min(values.reduce(math.min), open);
    final hi = math.max(values.reduce(math.max), open);
    final span = hi - lo == 0 ? 1.0 : hi - lo;
    final y0 = size.height * style.top, y1 = size.height * style.bottom;
    double y(double v) => y1 - (v - lo) / span * (y1 - y0);
    final w = size.width - style.left - style.right;
    final step = values.length > 1 ? w / (values.length - 1) : 0.0;
    return (
      [
        for (var i = 0; i < values.length; i++)
          Offset(style.left + i * step, y(values[i])),
      ],
      y(open),
    );
  }

  static double? _yAt(List<Offset> pts, double x) {
    if (x < pts.first.dx || x > pts.last.dx) return null;
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      if (x <= b.dx) {
        final s = b.dx - a.dx;
        return s == 0 ? b.dy : a.dy + (b.dy - a.dy) * (x - a.dx) / s;
      }
    }
    return pts.last.dy;
  }

  /// The fill's opacity [d] points under the line, in [style]'s bands;
  /// nothing past the last.
  static double bandAlpha(
    double d, [
    DotMatrixStyle style = DotMatrixStyle.favorite,
  ]) {
    for (final (edge, a) in style.bands) {
      if (d < edge) return a;
    }
    return 0;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = style;
    if (s.grid case (final dx, final dy)) {
      final dot = Paint()
        ..color = VistaColors.paper.withValues(
          alpha: BrandChartPainter.gridAlpha,
        );
      for (var x = 0.0; x < size.width; x += dx) {
        for (var y = 12.0; y < size.height; y += dy) {
          canvas.drawRect(
            Rect.fromLTWH(
              x,
              y,
              BrandChartPainter.gridDot,
              BrandChartPainter.gridDot,
            ),
            dot,
          );
        }
      }
    }
    if (values.length < 2) {
      if (s.showLeader) {
        _leader(canvas, size, (size.height * s.flatAt).roundToDouble());
      }
      return;
    }
    var (pts, lead) = layout(values, open, size, s);
    if (from case final from? when t < 1 && from.line.isNotEmpty) {
      Offset place(Offset p) => Offset(p.dx * size.width, p.dy * size.height);
      pts = blendLine([for (final p in from.line) place(p)], pts, t);
      final was = from.lead * size.height;
      lead = was + (lead - was) * t;
    }
    onPainted?.call((
      line: [
        for (final p in pts) Offset(p.dx / size.width, p.dy / size.height),
      ],
      lead: lead / size.height,
    ));
    // One colour by direction: the end against the open.
    final color =
        lineColor ??
        (pts.last.dy <= lead ? VistaColors.long : VistaColors.short);

    // Fill: under the line, thinning with depth to nothing.
    final paints = {
      for (final (_, a) in s.bands)
        a: Paint()..color = color.withValues(alpha: a),
    };
    for (var x = s.left; x + s.dot <= pts.last.dx + s.dot / 2; x += s.pitchX) {
      final l = _yAt(pts, x + s.dot / 2);
      if (l == null) continue;
      for (
        var row = ((l + s.gap) / s.pitchY).ceil() * s.pitchY;
        row + s.dot <= size.height - s.dot;
        row += s.pitchY
      ) {
        final a = bandAlpha(row - l, s);
        if (a == 0) break;
        canvas.drawRect(Rect.fromLTWH(x, row, s.dot, s.dot), paints[a]!);
      }
    }

    if (s.showLeader) _leader(canvas, size, lead);

    canvas.drawPath(
      Path()..addPolygon(pts, false),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = lineWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // The live end: a square tile with a soft halo.
    final tile = Rect.fromCenter(
      center: pts.last,
      width: s.tile,
      height: s.tile,
    );
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          tile.inflate(s.tile / 2),
          const Radius.circular(3),
        ),
        Paint()..color = color.withValues(alpha: .22),
      )
      ..drawRect(tile, Paint()..color = color);
  }

  /// The leader at [y]: the receipt's dotted leader, 1.5pt round dots 6
  /// apart, across the whole width.
  static void _leader(Canvas canvas, Size size, double y) {
    final dot = Paint()
      ..color = VistaColors.textSecondary
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (var x = 1.0; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, y), Offset(x + 1, y), dot);
    }
  }

  @override
  bool shouldRepaint(DotMatrixChartPainter old) =>
      !listEquals(old.values, values) ||
      old.open != open ||
      old.style != style ||
      old.lineColor != lineColor ||
      old.from != from ||
      old.t != t;
}
