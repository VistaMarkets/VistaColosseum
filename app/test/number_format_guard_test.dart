import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/vista_format.dart';

/// One way to write a signed percentage and a leverage, so the app never
/// shows "+2.4%" on one card and "+2.40 %" or "5×" against "5x" on the next
/// (design review, 2026-12-03). The helpers live in `vista_format.dart`; this
/// guard fails when a screen builds either by hand again. Arrowed moves
/// (▲ 2.4%) are a Figma-drawn style and are not this pattern.
void main() {
  test('signedPct and leverageLabel write the shared forms', () {
    expect(signedPct(2.4), '+2.4%');
    expect(signedPct(-0.05, dp: 2), '−0.05%');
    expect(leverageLabel(5), '5x');
  });

  test('no screen builds a signed percentage or a leverage by hand', () {
    // `'+' : '−'}${x.abs().toStringAsFixed(1)}%` — what signedPct does.
    final handPct = RegExp(
      r"""'\+'\s*:\s*'[−-]'\}\$\{[^}]*toStringAsFixed\(\d\)\}\s*%""",
    );
    // `'$n×'` / `'${n}×'` — a number followed by the multiply sign.
    final handLeverage = RegExp(r"""\$(\{[^}]+\}|[A-Za-z_]\w*)×""");
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.endsWith('vista_format.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('//')) continue;
        if (handPct.hasMatch(line) || handLeverage.hasMatch(line)) {
          offenders.add('${f.path}:${i + 1}: ${line.trim()}');
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });
}
