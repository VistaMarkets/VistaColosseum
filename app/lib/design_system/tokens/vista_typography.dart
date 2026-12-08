import 'package:flutter/painting.dart';

import 'vista_colors.dart';

/// Type scale. Figma uses SF Pro Rounded; the app ships Open Runde (OFL) so the
/// same face renders on iOS and Android.
///
/// Weight follows the text's role, not its size (2026-10-24), so the figures
/// that matter stand out instead of everything reading bold:
///
/// - **Bold (700):** numbers that matter (prices, P/L, caps) and primary
///   buttons.
/// - **Semibold (600):** names and handles, titles, tabs, row titles, short
///   labels.
/// - **Medium (500):** secondary labels and figures, timestamps.
/// - **Regular (400):** anything read as a sentence: call and take text,
///   descriptions, explanations, empty states, sheet copy. Use [bodyRegular],
///   [rowRegular] or [caption]; never [body] or [subhead] for a sentence.
abstract final class VistaType {
  static const String fontFamily = 'OpenRunde';

  /// Open Runde with fixed-width digits (Open Runde has no `tnum`), so
  /// numbers don't shift sideways as they tick and columns line up. Same
  /// shapes; only the digits' spacing differs.
  static const String numberFamily = 'OpenRundeTabular';

  /// [style] set in the number face, for prices, sizes and P/L.
  static TextStyle figures(TextStyle style) =>
      style.copyWith(fontFamily: numberFamily, fontFeatures: _fixedSpacing);

  /// Kerning off for numbers: the face's kern pairs (e.g. "1,") would
  /// otherwise make equal-width digits set at different widths.
  static const _fixedSpacing = [FontFeature.disable('kern')];

  static const TextStyle _base = TextStyle(
    fontFamily: fontFamily,
    color: VistaColors.textPrimary,
    height: 1.2,
  );

  /// 36 Bold — hero balance.
  static final TextStyle display = _base.copyWith(
    fontSize: 36,
    fontWeight: FontWeight.w700,
    fontFamily: numberFamily,
    fontFeatures: _fixedSpacing,
  );

  /// 20 Bold — headline numbers (price).
  /// Hero figures between display (36) and displayNumber (20): a market's
  /// price or cap (32), avatars' initials and big stats (26), headline
  /// changes (24).
  static final TextStyle displayLarge = _base.copyWith(
    fontSize: 32,
    fontWeight: FontWeight.w700,
    fontFamily: numberFamily,
    fontFeatures: _fixedSpacing,
  );
  static final TextStyle displayMedium = _base.copyWith(
    fontSize: 26,
    fontWeight: FontWeight.w700,
    fontFamily: numberFamily,
    fontFeatures: _fixedSpacing,
  );
  static final TextStyle displaySmall = _base.copyWith(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    fontFamily: numberFamily,
    fontFeatures: _fixedSpacing,
  );

  static final TextStyle displayNumber = _base.copyWith(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    fontFamily: numberFamily,
    fontFeatures: _fixedSpacing,
  );

  /// 24 Bold, kerned — the one headline on a screen with nothing else to
  /// compete with it: the welcome screen and the sign-in steps. The
  /// display styles above are the number face with kerning off, which sets
  /// words loose ("Tr", "Th"); this is the text face. Bold, not Semibold
  /// like [title], because it stands alone over an illustration.
  static final TextStyle hero = _base.copyWith(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 1.15,
    letterSpacing: -0.2,
  );

  /// 20 Semibold, tight leading — card question / thesis.
  static final TextStyle title = _base.copyWith(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    height: 1.15,
  );

  /// 17 Bold — asset ticker, pill button labels.
  static final TextStyle headline = _base.copyWith(
    fontSize: 17,
    fontWeight: FontWeight.w700,
  );

  /// 17 Semibold — segmented tab labels.
  static final TextStyle tab = _base.copyWith(
    fontSize: 17,
    fontWeight: FontWeight.w600,
  );

  /// 15 Semibold — list titles and profile handle.
  static final TextStyle subhead = _base.copyWith(
    fontSize: 15,
    fontWeight: FontWeight.w600,
  );

  /// 15 Medium — section captions ("My portfolio").
  static final TextStyle subheadMuted = _base.copyWith(
    fontSize: 15,
    fontWeight: FontWeight.w500,
    color: VistaColors.textTertiary,
  );

  /// 11 Semibold — bottom-nav labels under the icons (Bold when selected).
  static final TextStyle navLabel = _base.copyWith(
    fontSize: 11,
    fontWeight: FontWeight.w600,
  );

  /// 13 Semibold — handles, usernames and short labels. Not for sentences:
  /// use [bodyRegular].
  static final TextStyle body = _base.copyWith(
    fontSize: 13,
    fontWeight: FontWeight.w600,
  );

  /// 13 Bold — emphasised secondary numbers (change since call).
  static final TextStyle bodyStrong = _base.copyWith(
    fontSize: 13,
    fontWeight: FontWeight.w700,
  );

  /// 13 Medium — secondary figures and unselected segments.
  static final TextStyle bodyMedium = _base.copyWith(
    fontSize: 13,
    fontWeight: FontWeight.w500,
  );

  /// 13 Regular — sentences: descriptions, empty states, sheet copy.
  static final TextStyle bodyRegular = _base.copyWith(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    color: VistaColors.textMuted,
  );

  /// 12 Semibold — activity pills.
  /// 14pt list rows and ticket rows (between body 13 and subhead 15).
  static final TextStyle row = _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w600,
  );
  static final TextStyle rowStrong = _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w700,
  );
  static final TextStyle rowMedium = _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w500,
  );
  static final TextStyle rowRegular = _base.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w400,
  );

  static final TextStyle chip = _base.copyWith(
    fontSize: 12,
    fontWeight: FontWeight.w600,
  );

  /// 11 Semibold — counts and small labels.
  static final TextStyle label = _base.copyWith(
    fontSize: 11,
    fontWeight: FontWeight.w600,
  );

  /// 11 Bold — badges and chart event labels.
  static final TextStyle labelStrong = _base.copyWith(
    fontSize: 11,
    fontWeight: FontWeight.w700,
  );

  /// 11 Medium — secondary descriptors (asset name). Medium, not Regular:
  /// at 11 in grey, Regular read thin (legibility pass, Nov 2026).
  static final TextStyle caption = _base.copyWith(
    fontSize: 11,
    fontWeight: FontWeight.w500,
    color: VistaColors.textSecondary,
  );

  /// 11 Medium — timestamps.
  static final TextStyle meta = _base.copyWith(
    fontSize: 11,
    fontWeight: FontWeight.w500,
    color: VistaColors.textSecondary,
  );

  /// 11 Bold — dense chart annotations, at the floor ([minSize]).
  static final TextStyle micro = _base.copyWith(
    fontSize: minSize,
    fontWeight: FontWeight.w700,
  );

  // ---------------------------------------------------------------------------
  // The brand kit's ramp (S8)
  //
  // Figma "Vista brand kit · Verified ledger (proposal)", 03 · Type (87:1928),
  // which the redesign's `done` frames follow. One size per role, in two
  // modes: **calm** for onboarding, receipts and settings, **dense** for
  // markets, trading and profiles. Nothing below [minSize]; nothing scaled.
  //
  // Redesigned screens take these roles. The older tokens above stay until
  // each screen's phase (R2–R12) moves it across, so nothing shifts before
  // its frame is built.
  // ---------------------------------------------------------------------------

  /// The floor: no text is set below 11, Apple's smallest text size. The
  /// brand kit draws 10.5; it was raised for legibility (Nov 2026), and 10
  /// before S8.
  static const double minSize = 11;

  /// 48 Bold, number face — amount entry only (Add funds, order size).
  static final TextStyle amountEntry = _base.copyWith(
    fontSize: 48,
    fontWeight: FontWeight.w700,
    height: 1.1,
    fontFamily: numberFamily,
    fontFeatures: _fixedSpacing,
  );

  /// 40 Bold, number face — the one hero number on a calm screen (a
  /// result, "+5.97%").
  static final TextStyle heroCalm = _base.copyWith(
    fontSize: 40,
    fontWeight: FontWeight.w700,
    height: 1.1,
    fontFamily: numberFamily,
    fontFeatures: _fixedSpacing,
  );

  /// 28 Bold, number face — the hero number on a dense screen (a price,
  /// "$2,968.40").
  static final TextStyle heroDense = _base.copyWith(
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 1.15,
    fontFamily: numberFamily,
    fontFeatures: _fixedSpacing,
  );

  /// 28 Bold, text face — a calm screen's title ("You're in").
  static final TextStyle titleCalm = _base.copyWith(
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 1.15,
  );

  /// 20 Bold, text face — a dense screen's title ("For you").
  static final TextStyle titleDense = _base.copyWith(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.15,
  );

  /// 22 Bold — a section or card title on a calm screen ("Add funds").
  static final TextStyle sectionCalm = _base.copyWith(
    fontSize: 22,
    fontWeight: FontWeight.w700,
  );

  /// 17 Bold — a section or card title on a dense screen ("Recent
  /// trades").
  static final TextStyle sectionDense = _base.copyWith(
    fontSize: 17,
    fontWeight: FontWeight.w700,
  );

  /// 16 Medium — body and row titles on a calm screen ("Money goes into
  /// your own wallet.").
  static final TextStyle bodyCalm = _base.copyWith(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    height: 1.35,
  );

  /// 15 Semibold — body and row titles on a dense screen (a handle).
  static final TextStyle bodyDense = _base.copyWith(
    fontSize: 15,
    fontWeight: FontWeight.w600,
  );

  /// 13 Medium — secondary lines in both modes ("Entry $2,801.10 /
  /// Holding").
  static final TextStyle secondary = _base.copyWith(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: VistaColors.textSecondary,
  );

  /// Figma's caption, 11.5 Medium in the secondary grey: "since call",
  /// "entry to exit", a market row's meta line. Four screens had built it
  /// from [secondary] by hand.
  static final TextStyle secondarySmall = secondary.copyWith(fontSize: 11.5);

  /// 11.5 Semibold, caps, tracked 4% — group labels ("SUGGESTED FOR YOU").
  /// Pass the text upper-cased; the style doesn't change case.
  static final TextStyle capsLabel = _base.copyWith(
    fontSize: 11.5,
    fontWeight: FontWeight.w600,
    letterSpacing: 11.5 * .04,
    color: VistaColors.textSecondary,
  );

  /// The redesign's mono, Geist Mono (DESIGN_LANGUAGE §3): receipt rows,
  /// verdict side-counts and rank numerals. The brand kit calls it the
  /// ledger voice, used only for proof: timestamps, serials and receipt
  /// figures, never sentences or buttons. Bundled in four weights (pubspec);
  /// the tabular Open Runde stays as the fallback for any glyph it lacks.
  static const String monoFamily = 'GeistMono';
  static const _monoFallback = [numberFamily];

  static TextStyle _mono(double size, FontWeight weight, double tracking) =>
      _base.copyWith(
        fontFamily: monoFamily,
        fontFamilyFallback: _monoFallback,
        fontSize: size,
        fontWeight: weight,
        letterSpacing: size * tracking,
        fontFeatures: _fixedSpacing,
      );

  /// 11 Medium mono, tracked 6% — receipt and data labels ("FILLED AT",
  /// "SEP 25"). Pass the text upper-cased. Medium, not the brand kit's
  /// Regular: these sit beside money, and Regular grey mono read thin.
  static final TextStyle monoLabel = _mono(
    minSize,
    FontWeight.w500,
    .06,
  ).copyWith(color: VistaColors.textSecondary);

  /// 12 Medium mono, untracked — a receipt value, in Paper or a direction
  /// colour ("$2,902.70").
  static final TextStyle monoValue = _mono(12, FontWeight.w500, 0);

  /// 11 Medium mono, untracked, grey — a chart's axis labels ("$2,950",
  /// "6h ago"; brand kit 08). One style for every chart: the line chart and
  /// Explore's chart card each kept their own copy, in Regular. Medium for
  /// the reason [monoLabel] is: Regular grey mono read thin.
  static final TextStyle monoAxis = _mono(
    minSize,
    FontWeight.w500,
    0,
  ).copyWith(color: VistaColors.textSecondary);

  /// 12 Medium mono, tracked 6% — a record line ("81% RIGHT / 112 CALLS").
  static final TextStyle monoStat = _mono(12, FontWeight.w500, .06);

  /// 11 SemiBold mono, tracked 12% — a receipt's title ("ORDER
  /// RECEIPT").
  static final TextStyle monoTitle = _mono(minSize, FontWeight.w600, .12);

  /// 11 SemiBold mono, tracked 8% — a side tag, in the direction colour,
  /// no outline ("LONG 3x").
  static final TextStyle monoTag = _mono(minSize, FontWeight.w600, .08);
}
