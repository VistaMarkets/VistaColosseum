import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The greys that had been typed by hand across features now have names in
/// `VistaColors` (design review, 2026-12-03): Figma's #45413B is `line`,
/// the receipt grabber's #6F6B62 is `lineOnScrim`, the dark well #1A1917 is
/// `inset`. This fails when one is typed out again outside the tokens.
void main() {
  test('named greys are used by name outside the tokens', () {
    final literal = RegExp(r'Color\(0x(FF45413B|FF6F6B62|FF1A1917)\)');
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.contains('${Platform.pathSeparator}tokens')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (literal.hasMatch(lines[i])) {
          offenders.add('${f.path}:${i + 1}: ${lines[i].trim()}');
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });
}
