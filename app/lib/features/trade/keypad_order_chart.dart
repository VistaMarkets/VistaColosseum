part of 'order_ticket.dart';

class _OrderQuote extends StatelessWidget {
  const _OrderQuote({
    required this.market,
    required this.side,
    required this.quote,
    required this.change,
  });

  final _Market market;
  final TradeSide side;
  final Decimal? quote;
  final double? change;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 42,
    child: Row(
      children: [
        VistaIcon(market.icon, size: 24),
        const SizedBox(width: 8),
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  market.name,
                  style: _keypadType(17, weight: FontWeight.w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 14),
              Text(
                side.label.toUpperCase(),
                style: VistaType.monoLabel.copyWith(color: side.color),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    quote == null || quote! <= Decimal.zero
                        ? 'Price unavailable'
                        : MarketPrices.formatQuote(quote!),
                    style: _keypadType(22, weight: FontWeight.w800),
                  ),
                ),
              ),
              if (change case final pct?)
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        Text('24h', style: _keypadType(13, muted: true)),
                        const SizedBox(width: 22),
                        Text(
                          signedPct(pct),
                          style: _keypadType(
                            15,
                            color: pct >= 0
                                ? VistaColors.long
                                : VistaColors.short,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _OrderPriceChart extends StatelessWidget {
  const _OrderPriceChart({
    required this.height,
    required this.quote,
    required this.history,
    required this.message,
    required this.liquidation,
    required this.call,
    required this.side,
  });

  final double height;
  final Decimal quote;
  final List<double>? history;
  final String? message;
  final Decimal liquidation;
  final TradeIdea? call;
  final TradeSide side;

  static const _style = DotMatrixStyle.order;

  /// The caller's face: the trade page's caller mark size.
  static const _face = 28.0;

  @override
  Widget build(BuildContext context) {
    final history = this.history;
    final note =
        message ??
        (history != null && history.length < 2 ? 'No recent data' : null);
    if (note != null || history == null) {
      return SizedBox(
        height: height,
        child: note == null
            ? const VistaSkeleton(
                label: 'Loading chart',
                child: VistaSkeletonChart(),
              )
            : Center(child: Text(note, style: _keypadType(13, muted: true))),
      );
    }
    final values = [...history.take(history.length - 1), toPixels(quote)];
    final low = values.reduce(math.min);
    final high = values.reduce(math.max);
    // The price range takes in the liquidation level, so its line sits
    // where it is instead of pinned to an edge. A new leverage moves the
    // level, and the chart zooms out (or in) to it over [_zoom].
    final edge = liquidation > Decimal.zero ? toPixels(liquidation) : low;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: edge),
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : _zoom,
      curve: VistaMotion.enter,
      builder: (context, edge, _) =>
          _plot(values, math.min(low, edge), math.max(high, edge), edge),
    );
  }

  /// How long the range takes to follow a new liquidation level.
  static const _zoom = Duration(milliseconds: 320);

  /// The chart over [lo]–[hi]; [edge] is the range's outer bound, which
  /// the line's layout is measured against.
  Widget _plot(List<double> values, double lo, double hi, double edge) {
    final span = hi - lo;
    double level(Decimal price, {double bottomInset = 17}) {
      final fraction = span == 0 ? .5 : (toPixels(price) - lo) / span;
      final from = _style.bottom - (_style.bottom - _style.top) * fraction;
      return (from * height).clamp(15.0, height - bottomInset);
    }

    final liquidationY = level(liquidation);
    return LayoutBuilder(
      builder: (context, bounds) {
        final (points, _) = DotMatrixChartPainter.layout(
          values,
          edge,
          Size(bounds.maxWidth, height),
          _style,
        );
        // The caller's face where they called, as the trade page's
        // Callers chart pins it: at the call's time on this window of
        // hourly history, sitting on the line there. A call older than the
        // window draws nothing.
        Offset? pin;
        if (call case final call?) {
          final window = (values.length - 1) * 60;
          final ago = CallsStore.minutesAgo(call.age);
          if (window > 0 && ago <= window) {
            final x =
                points.first.dx +
                (points.last.dx - points.first.dx) * (1 - ago / window);
            for (var i = 1; i < points.length; i++) {
              final a = points[i - 1], b = points[i];
              if (x <= b.dx) {
                final t = b.dx == a.dx ? 0.0 : (x - a.dx) / (b.dx - a.dx);
                pin = Offset(x, a.dy + (b.dy - a.dy) * t);
                break;
              }
            }
          }
        }
        return SizedBox(
          height: height,
          child: ClipRect(
            child: Stack(
              children: [
                VistaDotMatrixChart(
                  values: values,
                  open: edge,
                  height: height,
                  style: _style,
                  lineColor: side.color,
                ),
                // The call is the caller's face alone: no entry line or
                // price label.
                if (call != null)
                  if (pin case final center?)
                    Positioned(
                      left: (center.dx - _face / 2).clamp(
                        0.0,
                        bounds.maxWidth - _face,
                      ),
                      top: (center.dy - _face / 2).clamp(0.0, height - _face),
                      width: _face,
                      height: _face,
                      // Their picture in the ring of the side they took.
                      child: Semantics(
                        label:
                            "${call!.callerHandle}'s "
                            '${call!.side.label.toLowerCase()} entry, '
                            '${call!.age} ago',
                        excludeSemantics: true,
                        child: CallerFace(
                          handle: call!.callerHandle,
                          side: call!.side,
                          size: _face,
                          ring: true,
                        ),
                      ),
                    ),
                if (liquidation > Decimal.zero) ...[
                  Positioned(
                    top: liquidationY,
                    left: 0,
                    right: 0,
                    height: 1,
                    child: const CustomPaint(
                      painter: _OrderGuide(VistaColors.paper),
                    ),
                  ),
                  Positioned(
                    top: liquidationY - 19,
                    left: 6,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: VistaColors.surface,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        // A label on the chart, in the ledger face like the
                        // brand kit's "ENTRY 203.41" (08).
                        child: Text(
                          'EST. LIQ. ${MarketPrices.formatDecimal(liquidation, compact: true)}',
                          style: VistaType.monoValue.copyWith(
                            fontSize: 11,
                            color: VistaColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                Positioned(
                  top: (points.last.dy + 8).clamp(0, height - 15),
                  right: 3,
                  child: Text(
                    MarketPrices.formatQuote(quote),
                    style: VistaType.monoLabel.copyWith(
                      color: side.color,
                      backgroundColor: VistaColors.background,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _OrderGuide extends CustomPainter {
  const _OrderGuide(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // The receipt's dotted leader (brand kit 08): 1.5pt round dots, 6
    // apart.
    final pen = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (var x = 1.0; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, 0.5), Offset(x + 1, 0.5), pen);
    }
  }

  @override
  bool shouldRepaint(_OrderGuide oldDelegate) => oldDelegate.color != color;
}
