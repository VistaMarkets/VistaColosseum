import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design_system/design_system.dart';
import '../live/market_prices.dart';
import '../notifications/price_alerts.dart';

/// Alert me (the bell on an asset's page): a price, once or every time.
/// Rising or falling is read from where the market is now. Settings lists
/// and deletes the alerts.
Future<void> showPriceAlertSheet(BuildContext context, String symbol) {
  return showVistaSheet<void>(
    context,
    color: VistaColors.background,
    builder: (_) => PriceAlertSheet(symbol: symbol),
  );
}

class PriceAlertSheet extends StatefulWidget {
  const PriceAlertSheet({super.key, required this.symbol});

  final String symbol;

  @override
  State<PriceAlertSheet> createState() => _PriceAlertSheetState();
}

class _PriceAlertSheetState extends State<PriceAlertSheet> {
  final _price = TextEditingController();
  bool _everyTime = false;

  /// The level exactly as typed (#4).
  Decimal? get _value => Decimal.tryParse(_price.text.replaceAll(',', ''));

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  void _set() {
    final alert = PriceAlerts.add(
      widget.symbol,
      _value!,
      everyTime: _everyTime,
    );
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Alert set: ${alert.title}')));
  }

  @override
  Widget build(BuildContext context) {
    final symbol = widget.symbol;
    // Figma done 637:5185 "Sheet": 48 Heavy figure, typed in place.
    final big = VistaType.figures(VistaType.amountEntry)
        .copyWith(fontWeight: FontWeight.w700);
    final quiet = VistaType.bodyDense.copyWith(
      fontWeight: FontWeight.w500,
      color: VistaColors.textSecondary,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            VistaSpace.gutter,
            10,
            VistaSpace.gutter,
            VistaSpace.gutter,
          ),
          child: ValueListenableBuilder(
            valueListenable: MarketPrices.of(symbol),
            builder: (context, now, _) {
              final value = _value;
              final problem = PriceAlerts.problem(symbol, value);
              final rises = value != null && value > MarketPrices.shown(now);
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: VistaDragHandle(color: _grabber)),
                  const SizedBox(height: VistaSheetSpace.handleToTitle),
                  Text('Alert me on $symbol', style: VistaType.sectionCalm),
                  const SizedBox(height: VistaSheetSpace.titleToNote),
                  Text(
                    'Now ${MarketPrices.formatDecimal(now)}',
                    style: VistaType.secondary.copyWith(
                      color: VistaColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: VistaSheetSpace.noteToBody),
                  Text(
                    'ALERT PRICE',
                    style: VistaType.capsLabel.copyWith(letterSpacing: 0),
                  ),
                  const SizedBox(height: VistaSpace.sm),
                  Semantics(
                    label: 'Alert price',
                    child: TextField(
                      controller: _price,
                      autofocus: true,
                      onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
                      ],
                      // The decimal pad has no return key: a tap anywhere
                      // else closes it (VistaKeyboardDismiss).
                      style: big,
                      cursorColor: VistaColors.accent,
                      decoration: InputDecoration(
                        isCollapsed: true,
                        border: InputBorder.none,
                        prefixText: r'$',
                        prefixStyle: big,
                        hintText: '0.00',
                        hintStyle: big.copyWith(color: VistaColors.textMuted),
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  // What it will wait for, once there is a price.
                  Text(
                    problem == null
                        ? 'When $symbol ${rises ? 'rises' : 'falls'} to '
                              '${MarketPrices.formatDecimal(value!)}'
                        : ' ',
                    style: quiet,
                  ),
                  const SizedBox(height: 22),
                  _Repeat(
                    everyTime: _everyTime,
                    onChanged: (v) => setState(() => _everyTime = v),
                  ),
                  const SizedBox(height: 28),
                  VistaPrimaryButton(
                    label: problem ?? 'Set alert',
                    enabled: problem == null,
                    action: true,
                    height: 46,
                    onPressed: _set,
                  ),
                  const SizedBox(height: VistaSpace.xxl),
                  Text(
                    'Alerts live in Settings › Notifications.',
                    style: VistaType.secondary.copyWith(
                      color: VistaColors.textMuted,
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

  /// Figma's sheet grabber.
  static const Color _grabber = VistaColors.line;
}

/// Once or every time (Figma "Repeat"): a full-width 40 pill on the
/// surface, the chosen half a raised 34 pill, labels in 15 Semibold.
class _Repeat extends StatelessWidget {
  const _Repeat({required this.everyTime, required this.onChanged});

  final bool everyTime;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget half(String label, bool on, bool value) => Expanded(
      child: Semantics(
        button: true,
        selected: on,
        label: label,
        excludeSemantics: true,
        child: VistaPressable(
          feel: VistaFeel.select,
          onTap: () => onChanged(value),
          child: Container(
            height: 34,
            alignment: Alignment.center,
            decoration: on
                ? BoxDecoration(
                    color: VistaColors.surfaceRaised,
                    borderRadius: BorderRadius.circular(VistaRadius.pill),
                  )
                : null,
            child: Text(
              label,
              style: VistaType.bodyDense.copyWith(
                color: on ? VistaColors.textPrimary : VistaColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.circular(VistaRadius.pill),
      ),
      child: Row(
        children: [
          half('Once', !everyTime, false),
          half('Every time', everyTime, true),
        ],
      ),
    );
  }
}
