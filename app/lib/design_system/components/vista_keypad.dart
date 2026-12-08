import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../tokens/vista_colors.dart';
import '../tokens/vista_typography.dart';
import 'vista_pressable.dart';

/// The app's one number pad, 3×4: every amount the user types (an order's
/// cash, a limit price, a deposit, a withdrawal, a cash-out) goes through
/// it. It started in funding as `FundingKeypad` and the order ticket
/// borrowed it from there; it lives here now that both use it.
///
/// A 3×4 number pad. [onKey] gets a digit, '.', '⌫' or 'Clear'.
class VistaKeypad extends StatelessWidget {
  const VistaKeypad({
    super.key,
    required this.onKey,
    this.decimal = true,
    this.brand = false,
    this.clear = false,
  });

  final ValueChanged<String> onKey;
  final bool decimal;
  final bool brand;
  final bool clear;

  @override
  Widget build(BuildContext context) {
    const rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
    ];
    return Column(
      children: [
        for (final r in rows) Row(children: [for (final k in r) _key(k)]),
        Row(
          children: [
            _key(clear ? 'Clear' : (decimal ? '.' : '')),
            _key('0'),
            _key('⌫'),
          ],
        ),
      ],
    );
  }

  Widget _key(String k) => Expanded(
    child: k.isEmpty
        ? SizedBox(height: brand ? 54 : 52)
        : Semantics(
            button: true,
            label: k == '⌫' ? 'Delete' : (k == '.' ? 'Decimal point' : k),
            excludeSemantics: true,
            child: VistaPressable(
              onTap: () {
                HapticFeedback.selectionClick();
                onKey(k);
              },
              child: SizedBox(
                height: brand ? 54 : 52,
                child: Center(
                  child: k == '⌫'
                      ? const Icon(
                          Icons.backspace_outlined,
                          size: 22,
                          color: VistaColors.textPrimary,
                        )
                      : Text(
                          k,
                          style: brand
                              ? VistaType.bodyCalm.copyWith(
                                  fontSize: k == 'Clear' ? 15 : 28,
                                  color: k == 'Clear'
                                      ? VistaColors.textMuted
                                      : null,
                                )
                              : VistaType.displaySmall,
                        ),
                ),
              ),
            ),
          ),
  );
}

/// Applies a keypad press to [text], keeping at most [decimals] places and
/// no leading zeros. Returns the new text.
String applyKey(String text, String key, {required int decimals}) {
  if (key == '⌫') {
    return text.isEmpty ? text : text.substring(0, text.length - 1);
  }
  if (key == '.') {
    if (decimals == 0 || text.contains('.')) return text;
    return text.isEmpty ? '0.' : '$text.';
  }
  final dot = text.indexOf('.');
  if (dot >= 0 && text.length - dot - 1 >= decimals) return text;
  if (text == '0') return key;
  if (text.length >= 12) return text;
  return '$text$key';
}
