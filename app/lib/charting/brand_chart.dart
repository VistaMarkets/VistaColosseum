import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

import '../design_system/tokens/vista_colors.dart';
import '../design_system/tokens/vista_motion.dart';
import 'chart_morph.dart';

/// The redesign's line chart (brand kit section 08, DESIGN_LANGUAGE §2b),
/// for any chart that is the subject of a card or a screen: a call's
/// replay, the trade chart in line mode, the portfolio balance, a trader's
/// market. Sparklines in lists stay plain and candles are unchanged.
///
/// "The line stays an exact line. The mosaic lives in what surrounds it":
/// - the line: 2px, round joins, coloured by direction, no glow;
/// - under it, a dot-matrix fill in three bands that thin with distance
///   from the line (0.55 / 0.30 / 0.14), replacing the gradient;
/// - behind it, a dot grid in Paper at 0.10, not rules;
/// - the entry: a dotted leader (the receipt's), and square tiles for
///   markers: Paper for your entry, Highlighter only for a verified call,
///   the direction colour with a soft halo for the live end.
///
/// This painter draws from screen points, so each chart keeps its own data,
/// scale and camera (the replay's, the trade chart's) and only hands over
/// where things land. It adds no data and changes no maths.
class BrandChartPainter extends CustomPainter {
  const BrandChartPainter({
    required this.points,
    required this.color,
    this.entryY,
    this.markers = const [],
    this.grid = true,
    this.revealX,
  });

  /// The series in this canvas's coordinates, left to right.
  final List<Offset> points;

  /// Line and fill: [VistaColors.long] or [VistaColors.short]. Down days turn
  /// both red together.
  final Color color;

  /// Where the entry leader runs, if there is an entry.
  final double? entryY;
  final List<BrandMarker> markers;

  /// The dot grid behind the plot. Off on small cards where it would be
  /// noise.
  final bool grid;

  /// Cuts the line and fill off at this x (a line drawing in), if set.
  final double? revealX;

  // Figma section 08, phone width.
  static const double lineWidth = 2;
  static const double gridPitch = 20;
  static const double gridDot = 1.5;
  static const double gridAlpha = .10;
  static const double fillPitch = 6;
  static const double fillDot = 2;

  /// Clear space under the line before the first band, so the line stays
  /// crisp.
  static const double fillGap = 6;

  /// Band edges, in points below the line, and each band's opacity.
  static const List<(double, double)> bands = [
    (28, .55),
    (72, .30),
    (130, .14),
  ];

  /// How far a band's edge wanders, so it reads as dithered rather than a
  /// ruled stripe. Fixed per dot, so the edge never shimmers between frames.
  static const double _wander = 4;

  /// The opacity of a fill dot [below] points under the line, or 0 for
  /// none. [seed] picks the dot's fixed wander.
  static double fillAlpha(double below, [int seed = 0]) {
    if (below < fillGap) return 0;
    final jitter = ((seed * 2654435761) & 0xFF) / 255 * 2 - 1; // −1..1
    final d = below + jitter * _wander;
    for (final (edge, alpha) in bands) {
      if (d < edge) return alpha;
    }
    return 0;
  }

  /// The line's height at [x], straight between points.
  static double? yAt(List<Offset> pts, double x) {
    if (pts.isEmpty || x < pts.first.dx || x > pts.last.dx) return null;
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      if (x <= b.dx) {
        final span = b.dx - a.dx;
        return span == 0 ? b.dy : a.dy + (b.dy - a.dy) * (x - a.dx) / span;
      }
    }
    return pts.last.dy;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (grid) _grid(canvas, size);
    if (points.length < 2) {
      _markers(canvas);
      return;
    }
    canvas.save();
    if (revealX != null) {
      canvas.clipRect(Rect.fromLTRB(-4, -4, revealX!, size.height + 4));
    }
    _fill(canvas, size);
    canvas.restore();
    if (entryY != null) _leader(canvas, size, entryY!);
    canvas.save();
    if (revealX != null) {
      canvas.clipRect(Rect.fromLTRB(-4, -4, revealX! + 1, size.height + 4));
    }
    canvas.drawPath(
      Path()..addPolygon(points, false),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = lineWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
    _markers(canvas);
  }

  void _grid(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = VistaColors.paper.withValues(alpha: gridAlpha);
    for (var x = 0.0; x <= size.width; x += gridPitch) {
      for (var y = 0.0; y <= size.height; y += gridPitch) {
        canvas.drawRect(Rect.fromLTWH(x, y, gridDot, gridDot), paint);
      }
    }
  }

  void _fill(Canvas canvas, Size size) {
    // One paint per band, so the loop only sets geometry.
    final paints = {
      for (final (_, a) in bands)
        a: Paint()..color = color.withValues(alpha: a),
    };
    final left = points.first.dx, right = points.last.dx;
    var col = 0;
    for (var x = left; x <= right; x += fillPitch, col++) {
      final top = yAt(points, x + fillDot / 2);
      if (top == null) continue;
      var row = 0;
      for (
        var y = (top / fillPitch).ceil() * fillPitch;
        y < size.height;
        y += fillPitch, row++
      ) {
        final a = fillAlpha(y - top, col * 7919 + row);
        if (a == 0) {
          if (y - top > bands.last.$1 + _wander) break;
          continue;
        }
        canvas.drawRect(Rect.fromLTWH(x, y, fillDot, fillDot), paints[a]!);
      }
    }
  }

  void _leader(Canvas canvas, Size size, double y) {
    final paint = Paint()
      ..color = VistaColors.textSecondary
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final from = points.first.dx;
    final to = math.max(points.last.dx, from);
    // Dash 1, gap 5: a round cap turns each dash into a dot.
    for (var x = from; x <= to; x += 6) {
      canvas.drawLine(Offset(x, y), Offset(x + 1, y), paint);
    }
  }

  void _markers(Canvas canvas) {
    for (final m in markers) {
      final s = m.kind.size;
      final rect = Rect.fromCenter(center: m.at, width: s, height: s);
      final r = RRect.fromRectAndRadius(rect, const Radius.circular(1.5));
      if (m.kind == BrandMarkerKind.live) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect.inflate(5), const Radius.circular(3)),
          Paint()..color = color.withValues(alpha: .22),
        );
        canvas.drawRRect(r, Paint()..color = color);
        continue;
      }
      canvas
        ..drawRRect(
          r,
          Paint()
            ..color = m.kind == BrandMarkerKind.verified
                ? VistaColors.highlighter
                : VistaColors.paper,
        )
        ..drawRRect(
          r,
          Paint()
            ..color = m.ringColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
    }
  }

  @override
  bool shouldRepaint(BrandChartPainter old) =>
      !listEquals(old.points, points) ||
      old.color != color ||
      old.entryY != entryY ||
      !listEquals(old.markers, markers) ||
      old.grid != grid ||
      old.revealX != revealX;
}

/// What a square tile on the chart marks.
enum BrandMarkerKind {
  /// Your entry: Paper, 10.
  entry(10),

  /// A verified call's entry: Highlighter, 10. The only Highlighter on a
  /// chart.
  verified(10),

  /// A point of note on the line (a reply, a fill): Paper, 6.
  point(6),

  /// The live end: the direction colour, 10, with a 0.22 halo.
  live(10);

  const BrandMarkerKind(this.size);
  final double size;
}

@immutable
class BrandMarker {
  const BrandMarker(this.at, this.kind, {this.ringColor = VistaColors.surface});

  final Offset at;
  final BrandMarkerKind kind;

  /// The 2px ring that cuts a tile out of the line: the colour behind the
  /// chart (a card's surface, or the page).
  final Color ringColor;

  @override
  bool operator ==(Object other) =>
      other is BrandMarker &&
      other.at == at &&
      other.kind == kind &&
      other.ringColor == ringColor;

  @override
  int get hashCode => Object.hash(at, kind, ringColor);
}

/// A widget placed on a [VistaBrandChart] at one of its values: the caller's
/// avatar at a call's entry and exit (DESIGN_LANGUAGE §2b: green ring on
/// entry, red on exit), a fill badge.
class BrandChartPin {
  const BrandChartPin({
    required this.index,
    required this.child,
    this.size = 24,
  });

  /// Which value in [VistaBrandChart.values] it sits on.
  final int index;
  final Widget child;
  final double size;
}

/// [BrandChartPainter] over a plain list of values, for charts that have no
/// camera of their own: the portfolio balance, a trader's market, a card's
/// small replay. Scales the values to fit with a little headroom, colours by
/// direction (last against first, or against [entry] when there is one),
/// and marks the live end.
///
/// Says nothing for a screen reader on its own: the screen states the
/// figure the chart shows, in words.
class VistaBrandChart extends StatefulWidget {
  const VistaBrandChart({
    super.key,
    required this.values,
    this.entry,
    this.verified = false,
    this.live = true,
    this.grid = true,
    this.pins = const [],
    this.ringColor = VistaColors.surface,
    this.height = 180,
    this.morphKey,
  });

  /// When this changes (a timeframe picked), the line, its fill and the
  /// entry leader reshape from what is on screen into the new series over
  /// [VistaMotion.morph] (`chart_morph.dart`); a live tick keeps the key and
  /// redraws at once. Null never morphs, nor does Reduce Motion.
  final Object? morphKey;

  final List<double> values;

  /// The entry price, drawn as the leader and, when it lies on the chart,
  /// sets the colour: above it is green.
  final double? entry;

  /// Marks the entry in Highlighter: only for a call whose result is
  /// verified.
  final bool verified;

  /// Whether the last value is live (a halo tile at the end).
  final bool live;
  final bool grid;
  final List<BrandChartPin> pins;

  /// The colour behind the chart, for the tiles' rings.
  final Color ringColor;
  final double height;

  /// Space kept above and below the series, as a share of the height.
  static const double _headroom = .12;

  /// Maps [values] (and [entry]) into a [size] canvas.
  static List<Offset> layout(List<double> values, Size size, {double? entry}) {
    if (values.isEmpty) return const [];
    var lo = values.reduce(math.min), hi = values.reduce(math.max);
    if (entry != null) {
      lo = math.min(lo, entry);
      hi = math.max(hi, entry);
    }
    final span = hi - lo == 0 ? 1.0 : hi - lo;
    final pad = size.height * _headroom;
    final h = size.height - pad * 2;
    final step = values.length > 1 ? size.width / (values.length - 1) : 0.0;
    return [
      for (var i = 0; i < values.length; i++)
        Offset(i * step, pad + h * (1 - (values[i] - lo) / span)),
    ];
  }

  /// Green when the series ends at or above where it is measured from.
  static Color directionOf(List<double> values, {double? entry}) {
    if (values.isEmpty) return VistaColors.long;
    final from = entry ?? values.first;
    return values.last >= from ? VistaColors.long : VistaColors.short;
  }

  @override
  State<VistaBrandChart> createState() => _VistaBrandChartState();
}

class _VistaBrandChartState extends State<VistaBrandChart>
    with SingleTickerProviderStateMixin {
  late final _t = AnimationController(vsync: this, duration: VistaMotion.morph)
    ..value = 1;

  /// The line and entry as last drawn, as shares of the canvas.
  List<Offset>? _shown;
  double? _shownEntry;

  /// Where a running morph starts.
  List<Offset>? _from;
  double? _fromEntry;

  @override
  void didUpdateWidget(VistaBrandChart old) {
    super.didUpdateWidget(old);
    if (widget.morphKey != null &&
        old.morphKey != null &&
        widget.morphKey != old.morphKey &&
        _shown != null &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _from = _shown;
      _fromEntry = _shownEntry;
      _t.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final values = widget.values, entry = widget.entry, height = widget.height;
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, box) => AnimatedBuilder(
          animation: _t,
          builder: (context, _) {
            final size = Size(box.maxWidth, height);
            var pts = VistaBrandChart.layout(values, size, entry: entry);
            double? entryY;
            if (entry != null && values.isNotEmpty) {
              entryY = VistaBrandChart.layout(
                [...values, entry],
                size,
                entry: entry,
              ).last.dy;
            }
            // Mid-morph: the line from the shape it is leaving.
            if (_t.value < 1 && _from != null && pts.isNotEmpty) {
              final t = VistaMotion.enter.transform(_t.value);
              Offset place(Offset p) =>
                  Offset(p.dx * size.width, p.dy * size.height);
              pts = blendLine([for (final p in _from!) place(p)], pts, t);
              if (entryY != null && _fromEntry != null) {
                final was = _fromEntry! * size.height;
                entryY = was + (entryY - was) * t;
              }
            }
            if (pts.isNotEmpty && size.width > 0 && size.height > 0) {
              _shown = [
                for (final p in pts)
                  Offset(p.dx / size.width, p.dy / size.height),
              ];
              _shownEntry = entryY == null ? null : entryY / size.height;
            }
            return _draw(size, pts, entryY);
          },
        ),
      ),
    );
  }

  Widget _draw(Size size, List<Offset> pts, double? entryY) {
    final w = widget;
    final markers = [
      if (entryY != null && pts.isNotEmpty)
        BrandMarker(
          Offset(pts.first.dx + BrandMarkerKind.entry.size / 2, entryY),
          w.verified ? BrandMarkerKind.verified : BrandMarkerKind.entry,
          ringColor: w.ringColor,
        ),
      if (w.live && pts.isNotEmpty)
        BrandMarker(
          pts.last - Offset(BrandMarkerKind.live.size / 2, 0),
          BrandMarkerKind.live,
        ),
    ];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: BrandChartPainter(
              points: pts,
              color: VistaBrandChart.directionOf(w.values, entry: w.entry),
              entryY: entryY,
              markers: markers,
              grid: w.grid,
            ),
          ),
        ),
        for (final pin in w.pins)
          if (pin.index >= 0 && pin.index < pts.length)
            Positioned(
              left: (pts[pin.index].dx - pin.size / 2).clamp(
                0.0,
                math.max(0.0, size.width - pin.size),
              ),
              top: pts[pin.index].dy - pin.size / 2,
              width: pin.size,
              height: pin.size,
              child: pin.child,
            ),
      ],
    );
  }
}
