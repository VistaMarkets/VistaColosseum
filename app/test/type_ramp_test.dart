import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';

/// The brand kit's ramp (Figma "Vista brand kit · Verified ledger", 03 ·
/// Type, 87:1928), and the receipt specs measured off the `done` frames
/// (Order filled 96:2250, Withdraw sent 431:4608). If a value here changes,
/// the Figma spec changed first — except where the legibility pass (Nov 2026)
/// knowingly departs from it: the floor is 11, not the kit's 10.5, and the
/// mono label and the caption are Medium, not Regular.
void main() {
  void spec(
    String name,
    TextStyle style, {
    required double size,
    required FontWeight weight,
    String family = VistaType.fontFamily,
    double tracking = 0,
  }) {
    test(name, () {
      expect(style.fontSize, size);
      expect(style.fontWeight, weight);
      expect(style.fontFamily, family);
      expect(style.letterSpacing ?? 0, closeTo(size * tracking, 1e-9));
    });
  }

  group('rounded roles', () {
    spec(
      'amount entry',
      VistaType.amountEntry,
      size: 48,
      weight: FontWeight.w700,
      family: VistaType.numberFamily,
    );
    spec(
      'hero, calm',
      VistaType.heroCalm,
      size: 40,
      weight: FontWeight.w700,
      family: VistaType.numberFamily,
    );
    spec(
      'hero, dense',
      VistaType.heroDense,
      size: 28,
      weight: FontWeight.w700,
      family: VistaType.numberFamily,
    );
    spec('title, calm', VistaType.titleCalm, size: 28, weight: FontWeight.w700);
    spec(
      'title, dense',
      VistaType.titleDense,
      size: 20,
      weight: FontWeight.w700,
    );
    spec(
      'section, calm',
      VistaType.sectionCalm,
      size: 22,
      weight: FontWeight.w700,
    );
    spec(
      'section, dense',
      VistaType.sectionDense,
      size: 17,
      weight: FontWeight.w700,
    );
    spec('body, calm', VistaType.bodyCalm, size: 16, weight: FontWeight.w500);
    spec('body, dense', VistaType.bodyDense, size: 15, weight: FontWeight.w600);
    spec('secondary', VistaType.secondary, size: 13, weight: FontWeight.w500);
    spec(
      'caps label',
      VistaType.capsLabel,
      size: 11.5,
      weight: FontWeight.w600,
      tracking: .04,
    );
  });

  group('ledger (Geist Mono) roles', () {
    const mono = VistaType.monoFamily;
    spec(
      'label',
      VistaType.monoLabel,
      size: 11,
      weight: FontWeight.w500,
      family: mono,
      tracking: .06,
    );
    spec(
      'value',
      VistaType.monoValue,
      size: 12,
      weight: FontWeight.w500,
      family: mono,
    );
    spec(
      'stat',
      VistaType.monoStat,
      size: 12,
      weight: FontWeight.w500,
      family: mono,
      tracking: .06,
    );
    spec(
      'receipt title',
      VistaType.monoTitle,
      size: 11,
      weight: FontWeight.w600,
      family: mono,
      tracking: .12,
    );
    spec(
      'side tag',
      VistaType.monoTag,
      size: 11,
      weight: FontWeight.w600,
      family: mono,
      tracking: .08,
    );
  });

  test("the floor is 11, Apple's smallest text size", () {
    expect(VistaType.minSize, 11);
  });

  test('small grey captions are Medium, not Regular', () {
    expect(VistaType.caption.fontSize, 11);
    expect(VistaType.caption.fontWeight, FontWeight.w500);
  });

  test('nothing is set below the 11 floor', () {
    final all = <TextStyle>[
      VistaType.display,
      VistaType.displayLarge,
      VistaType.displayMedium,
      VistaType.displaySmall,
      VistaType.displayNumber,
      VistaType.hero,
      VistaType.title,
      VistaType.headline,
      VistaType.tab,
      VistaType.subhead,
      VistaType.subheadMuted,
      VistaType.navLabel,
      VistaType.body,
      VistaType.bodyStrong,
      VistaType.bodyMedium,
      VistaType.bodyRegular,
      VistaType.row,
      VistaType.rowStrong,
      VistaType.rowMedium,
      VistaType.rowRegular,
      VistaType.chip,
      VistaType.label,
      VistaType.labelStrong,
      VistaType.caption,
      VistaType.meta,
      VistaType.micro,
      VistaType.amountEntry,
      VistaType.heroCalm,
      VistaType.heroDense,
      VistaType.titleCalm,
      VistaType.titleDense,
      VistaType.sectionCalm,
      VistaType.sectionDense,
      VistaType.bodyCalm,
      VistaType.bodyDense,
      VistaType.secondary,
      VistaType.capsLabel,
      VistaType.monoLabel,
      VistaType.monoValue,
      VistaType.monoStat,
      VistaType.monoTitle,
      VistaType.monoTag,
    ];
    for (final s in all) {
      expect(s.fontSize, greaterThanOrEqualTo(VistaType.minSize));
    }
  });

  test('mono falls back to the tabular face, never a proportional one', () {
    for (final s in [
      VistaType.monoLabel,
      VistaType.monoValue,
      VistaType.monoStat,
      VistaType.monoTitle,
      VistaType.monoTag,
    ]) {
      expect(s.fontFamilyFallback, [VistaType.numberFamily]);
    }
  });
}
