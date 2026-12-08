part of 'order_ticket.dart';

class _OrderExitControls extends StatelessWidget {
  const _OrderExitControls({
    required this.label,
    required this.color,
    required this.percent,
    required this.max,
    required this.price,
    required this.onChanged,
  });

  final String label;
  final Color color;
  final int percent;
  final int max;
  final Decimal? price;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: SizedBox(
      height: 100,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label, style: _keypadType(17, color: color)),
              ),
              for (final p in [0, 1, 3, 5])
                _KeypadButton(
                  label: '$label ${p == 0 ? 'Off' : '$p%'}',
                  selected: p == percent,
                  onTap: () => onChanged(math.min(p, max)),
                  child: SizedBox(
                    height: 44,
                    width: 46,
                    child: Center(
                      child: Text(
                        p == 0 ? 'Off' : '$p%',
                        style: _keypadType(14, muted: p == 0 || p != percent),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  price == null ? 'Off' : MarketPrices.formatQuote(price!),
                  style: _keypadType(27, weight: FontWeight.w700),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _step(false),
              const SizedBox(width: 3),
              _step(true),
              const SizedBox(width: 5),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _step(bool increase) => _KeypadButton(
    label:
        '${increase ? 'Increase' : 'Decrease'} ${label.toLowerCase()} distance',
    onTap: () => onChanged((percent + (increase ? 1 : -1)).clamp(0, max)),
    child: SizedBox(
      width: 46,
      height: 44,
      child: Center(
        child: Container(
          width: 42,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: VistaColors.surfaceRaised,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(increase ? '+' : '−', style: _keypadType(23)),
        ),
      ),
    ),
  );
}

class _OrderLeverageSlider extends StatelessWidget {
  const _OrderLeverageSlider({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final (color, risk) = value <= 3
        ? (VistaColors.paper, 'Low')
        : value < 10
        ? (VistaColors.amber, 'Moderate')
        : (VistaColors.short, 'High');
    return SizedBox(
      height: 44,
      child: Row(
        // No "Leverage" label: the header above already says "Set
        // leverage", so its 68 goes to the bar.
        children: [
          SizedBox(
            width: 56,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 2),
                Text(
                  leverageLabel(value),
                  style: _keypadType(18, color: color),
                ),
                Flexible(
                  child: FittedBox(
                    alignment: Alignment.topLeft,
                    fit: BoxFit.scaleDown,
                    child: Text(risk, style: _keypadType(11, color: color)),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 30,
                  child: CustomPaint(
                    painter: _OrderLeverageTrack(
                      color: color,
                      steps: max - min,
                      selected: value - min,
                    ),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  left: 3,
                  right: 0,
                  child: Row(
                    children: [
                      Text(
                        leverageLabel(min),
                        style: _keypadType(11, muted: true),
                      ),
                      const SizedBox(width: 18),
                      if (min + 1 < max)
                        Text(
                          leverageLabel(min + 1),
                          style: _keypadType(11, muted: true),
                        ),
                      const Spacer(),
                      Text(
                        leverageLabel(max),
                        style: _keypadType(11, muted: true),
                      ),
                    ],
                  ),
                ),
                Positioned.fill(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      padding: const EdgeInsets.symmetric(horizontal: 11),
                      trackHeight: 0,
                      showValueIndicator: ShowValueIndicator.never,
                      tickMarkShape: SliderTickMarkShape.noTickMark,
                      thumbShape: SliderComponentShape.noThumb,
                      overlayShape: SliderComponentShape.noOverlay,
                    ),
                    child: Semantics(
                      label: 'Leverage',
                      child: Slider(
                        value: value.toDouble(),
                        min: min.toDouble(),
                        max: max.toDouble(),
                        divisions: max - min,
                        semanticFormatterCallback: (v) =>
                            leverageLabel(v.round()),
                        onChanged: (v) => onChanged(v.round()),
                      ),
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
}

/// The rounded rail, discrete marks and vertical grip from the Figma slider.
/// The native slider above it owns gesture, keyboard and semantic actions.
class _OrderLeverageTrack extends CustomPainter {
  const _OrderLeverageTrack({
    required this.color,
    required this.steps,
    required this.selected,
  });

  final Color color;
  final int steps;
  final int selected;

  @override
  void paint(Canvas canvas, Size size) {
    const railRadius = Radius.circular(11);
    double x(int step) => 11 + (size.width - 22) * step / steps;
    void bar(Color fill, double width) => canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 4, width, 22), railRadius),
      Paint()..color = fill,
    );
    bar(VistaColors.surfaceRaised, size.width);
    bar(color, x(selected) + 11);
    for (var i = 1; i < steps; i++) {
      final height = i == 1 ? 10.0 : 6.0;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x(i), 15), width: 2, height: height),
          const Radius.circular(1),
        ),
        Paint()..color = i <= selected ? VistaColors.ink : VistaColors.leader,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x(selected), 15), width: 20, height: 30),
        const Radius.circular(10),
      ),
      Paint()..color = color,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x(selected), 15), width: 2, height: 12),
        const Radius.circular(1),
      ),
      Paint()..color = VistaColors.ink,
    );
  }

  @override
  bool shouldRepaint(_OrderLeverageTrack old) =>
      old.color != color || old.steps != steps || old.selected != selected;
}
