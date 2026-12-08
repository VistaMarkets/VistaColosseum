import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../design_system/design_system.dart';

/// The trade page's Market tab (Figma done 186:2462 "Market · widgets"): four
/// 179 × 132 widgets, two to a row, 12 apart. Each card is the surface at a
/// 24 radius, padded 14 / 16 / 16 / 16, its label in the ledger face and its
/// parts spread from top to bottom.
///
/// A card whose figures are missing is left out rather than shown empty;
/// the pair closes up.
class TradeMarketWidgets extends StatelessWidget {
  const TradeMarketWidgets({
    super.key,
    this.funding,
    this.split,
    this.range,
    this.openInterest,
  });

  final FundingFigures? funding;

  /// Longs' share of open interest, 0 to 1.
  final double? split;
  final RangeFigures? range;
  final OpenInterestFigures? openInterest;

  static const double gap = VistaSpace.xl;

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
      if (funding case final f?) _FundingCard(f),
      if (split case final s?) _SplitCard(s),
      if (range case final r?) _RangeCard(r),
      if (openInterest case final o?) _OpenInterestCard(o),
    ];
    final rows = <Widget>[];
    for (var i = 0; i < cards.length; i += 2) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: gap));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: cards[i]),
              const SizedBox(width: gap),
              Expanded(
                child: i + 1 < cards.length
                    ? cards[i + 1]
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }
}

class FundingFigures {
  const FundingFigures({
    required this.longsPay,
    required this.rate,
    required this.paid,
    required this.periods,
  });

  final bool longsPay;

  /// Unsigned, e.g. "0.004%".
  final String rate;

  /// Of the last [periods], how many the paying side also paid.
  final int paid;
  final int periods;
}

class RangeFigures {
  const RangeFigures({
    required this.last,
    required this.low,
    required this.high,
    required this.position,
  });

  final String last;
  final String low;
  final String high;

  /// Where the last price sits, 0 to 1; null when it is outside the range.
  final double? position;
}

class OpenInterestFigures {
  const OpenInterestFigures({
    required this.value,
    required this.changePct,
    required this.history,
  });

  final String value;
  final double changePct;
  final List<double> history;
}

/// Figma's widget: label at the top, the rest spread down a 132 card.
class _Card extends StatelessWidget {
  const _Card({
    required this.label,
    required this.children,
    required this.semantics,
  });

  final String label;
  final List<Widget> children;
  final String semantics;

  static const double minHeight = 132;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: semantics,
    excludeSemantics: true,
    child: Container(
      constraints: const BoxConstraints(minHeight: minHeight),
      padding: const EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        VistaSpace.xxl,
        VistaSpace.gutter,
        VistaSpace.gutter,
      ),
      decoration: BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, maxLines: 1, style: _label),
          for (final c in children) ...[
            const SizedBox(height: VistaSpace.md),
            c,
          ],
        ],
      ),
    ),
  );
}

/// Figma: Geist Mono Medium 10.5 at +8%.
final TextStyle _label = VistaType.monoLabel.copyWith(
  fontWeight: FontWeight.w500,
  letterSpacing: VistaType.minSize * .08,
);

/// Figma: Geist Mono Medium 10.5 at +6% (the foot line).
final TextStyle _foot = VistaType.monoLabel.copyWith(
  fontWeight: FontWeight.w500,
);

/// Figma: 28 Heavy at −1%.
TextStyle _hero(Color color) =>
    VistaType.heroDense.copyWith(letterSpacing: 28 * -.01, color: color);

Widget _fit(Widget child) => FittedBox(
  fit: BoxFit.scaleDown,
  alignment: Alignment.centerLeft,
  child: child,
);

class _FundingCard extends StatelessWidget {
  const _FundingCard(this.f);

  final FundingFigures f;

  @override
  Widget build(BuildContext context) {
    final who = f.longsPay ? 'Longs pay shorts' : 'Shorts pay longs';
    // The paid side's colour: green when longs are paid.
    final color = f.longsPay ? VistaColors.short : VistaColors.long;
    // In plain words: a fee one side pays the other to hold, every 8
    // hours, and how often that side has paid lately.
    final foot =
        '${f.longsPay ? 'LONGS' : 'SHORTS'} PAID IN ${f.paid} OF LAST ${f.periods}';
    return _Card(
      label: 'FUNDING FEE',
      semantics: 'Funding fee: $who, ${f.rate} every 8 hours, $foot',
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              who,
              style: VistaType.secondary.copyWith(
                color: VistaColors.textSecondary,
              ),
            ),
            const SizedBox(height: 1),
            _fit(
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(f.rate, style: _hero(color)),
                  const SizedBox(width: VistaSpace.xs),
                  Text(
                    'every 8h',
                    style: VistaType.bodyDense.copyWith(
                      fontWeight: FontWeight.w500,
                      color: VistaColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        _fit(Text(foot, style: _foot)),
      ],
    );
  }
}

class _SplitCard extends StatelessWidget {
  const _SplitCard(this.longShare);

  final double longShare;

  @override
  Widget build(BuildContext context) {
    final long = (longShare * 100).round();
    final longTiles = (longShare * _Tiles.split).round();
    return _Card(
      label: 'LONG / SHORT',
      semantics: 'Long $long%, short ${100 - long}%',
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: _fit(Text('$long%', style: _hero(VistaColors.long))),
            ),
            Flexible(
              child: _fit(
                Text('${100 - long}%', style: _hero(VistaColors.short)),
              ),
            ),
          ],
        ),
        _fit(
          _Tiles(
            rows: 2,
            colorOf: (i) =>
                i < longTiles ? VistaColors.long : VistaColors.short,
          ),
        ),
      ],
    );
  }
}

class _RangeCard extends StatelessWidget {
  const _RangeCard(this.r);

  final RangeFigures r;

  @override
  Widget build(BuildContext context) {
    final at = r.position == null
        ? null
        : (r.position! * (_Tiles.perRow - 1)).round();
    return _Card(
      label: '24H RANGE',
      semantics: '24 hour range ${r.low} to ${r.high}, last ${r.last}',
      children: [
        _fit(Text(r.last, style: _hero(VistaColors.textPrimary))),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The tiles and their ends scale down together on a narrow card.
            _fit(
              SizedBox(
                width: _Tiles.width,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Tiles(
                      rows: 1,
                      colorOf: (i) => i == at ? VistaColors.paper : _Tiles.idle,
                    ),
                    const SizedBox(height: 5),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: _fit(
                            Text(
                              r.low,
                              style: _foot.copyWith(letterSpacing: 0),
                            ),
                          ),
                        ),
                        const SizedBox(width: VistaSpace.sm),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              r.high,
                              style: _foot.copyWith(letterSpacing: 0),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _OpenInterestCard extends StatelessWidget {
  const _OpenInterestCard(this.o);

  final OpenInterestFigures o;

  @override
  Widget build(BuildContext context) {
    final change = signedPct(o.changePct);
    final bold = VistaType.body.copyWith(fontWeight: FontWeight.w700);
    return _Card(
      label: 'OPEN INTEREST',
      semantics: 'Open interest ${o.value}, $change over 24 hours',
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _fit(Text(o.value, style: _hero(VistaColors.textPrimary))),
            const SizedBox(height: 1),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: change),
                  TextSpan(
                    text: '  24h',
                    style: bold.copyWith(color: VistaColors.textSecondary),
                  ),
                ],
              ),
              style: bold,
            ),
          ],
        ),
        _fit(_Bars(o.history)),
      ],
    );
  }
}

/// Figma's keycap tiles: 12 squares on a 14.7 pitch, radius 3.12, ten to a
/// row; the split's two rows fill long first, then short.
class _Tiles extends StatelessWidget {
  const _Tiles({required this.rows, required this.colorOf});

  final int rows;
  final Color Function(int index) colorOf;

  static const int perRow = 10;
  static const int split = 20;
  static const double size = 12;
  static const double pitch = 14.7;
  static const Color idle = Color(0xFF3F3C37);
  static const double width = pitch * (perRow - 1) + size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: pitch * (rows - 1) + size,
    child: CustomPaint(painter: _TilesPainter(rows, colorOf)),
  );
}

class _TilesPainter extends CustomPainter {
  _TilesPainter(this.rows, this.colorOf);

  final int rows;
  final Color Function(int) colorOf;

  @override
  void paint(Canvas canvas, Size size) {
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < _Tiles.perRow; c++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              c * _Tiles.pitch,
              r * _Tiles.pitch,
              _Tiles.size,
              _Tiles.size,
            ),
            const Radius.circular(3.12),
          ),
          Paint()..color = colorOf(r * _Tiles.perRow + c),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_TilesPainter old) => true;
}

/// Figma "OI · 24h": twelve 8-wide bars 4 apart, radius 2, up to 22 tall,
/// the latest in Paper.
class _Bars extends StatelessWidget {
  const _Bars(this.values);

  final List<double> values;

  static const double height = 22;
  static const Color bar = VistaColors.line;

  @override
  Widget build(BuildContext context) {
    final hi = values.reduce(math.max);
    final lo = values.reduce(math.min);
    // Figma's shortest bar is 8 of 22: the span maps above that floor.
    double h(double v) =>
        hi == lo ? height : 8 + (v - lo) / (hi - lo) * (height - 8);
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, v) in values.indexed) ...[
            if (i > 0) const SizedBox(width: VistaSpace.xs),
            Container(
              width: 8,
              height: h(v),
              decoration: BoxDecoration(
                color: i == values.length - 1 ? VistaColors.paper : bar,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The Market tab while the page loads (Figma done 501:5949): four 179 ×
/// 173 tiles at a 20 radius, 12 apart, each with four bars where a label,
/// a figure and two lines will land.
class TradeMarketSkeleton extends StatelessWidget {
  const TradeMarketSkeleton({super.key});

  static const double _tileH = 173;

  @override
  Widget build(BuildContext context) {
    Widget tile() => Container(
      height: _tileH,
      padding: const EdgeInsets.fromLTRB(VistaSpace.xxl, 18, 0, 0),
      decoration: BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VistaSkeletonBar(width: 80, height: 10),
          SizedBox(height: 16),
          VistaSkeletonBar(width: 110, height: 26, radius: 8),
          SizedBox(height: VistaSpace.xl),
          VistaSkeletonBar(width: 130, height: 10),
          SizedBox(height: 8),
          VistaSkeletonBar(width: 151, height: 14),
        ],
      ),
    );
    Widget row() => Row(
      children: [
        Expanded(child: tile()),
        const SizedBox(width: TradeMarketWidgets.gap),
        Expanded(child: tile()),
      ],
    );
    return VistaSkeleton(
      label: 'Loading market',
      child: ClipRect(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            row(),
            const SizedBox(height: TradeMarketWidgets.gap),
            row(),
          ],
        ),
      ),
    );
  }
}
