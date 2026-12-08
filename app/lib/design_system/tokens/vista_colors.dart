import 'package:flutter/painting.dart';

/// Colour tokens for the Vista dark theme.
///
/// Source: the November 2026 redesign, Figma "Vista — every page, as built"
/// (brand kit section 01 and the `done` section). `docs/DESIGN_LANGUAGE.md`
/// §2 carries the reasoning and the contrast measurements.
///
/// The redesign replaced the cool greys and the azure accent (#5AA6DE) with a
/// warm charcoal and Paper. Names were kept wherever they still mean the same
/// thing, so every call site moved with the palette; what each name now holds
/// is noted on it.
abstract final class VistaColors {
  // Surfaces, darkest to lightest: warm charcoal. Depth is a step up in fill,
  // never a border (DESIGN_LANGUAGE §1.1). Was #16171A / #24262B / #33363D.
  static const Color background = Color(0xFF161513);
  static const Color surface = Color(0xFF201E1B);
  static const Color surfaceOverlay = Color(0xEB201E1B); // surface at 92%

  /// Blocks inside a card: secondary buttons, resting chips, skeleton bars,
  /// segmented tracks.
  static const Color surfaceRaised = Color(0xFF2B2925);

  /// A chart's controls: the chart-type toggle and the timeframe panel. Sits
  /// between the page and a card.
  static const Color control = Color(0xFF1C1B18);

  /// The nav's selected pill. In the redesign selection is Paper, with
  /// [onAccent] (charcoal) on it. Was #4A4E57 with a white label.
  static const Color surfaceSelected = paper;

  /// Paper: primary text and the selection colour (selected chip, segment,
  /// tab pill and the primary button fill).
  static const Color paper = Color(0xFFF3EFE4);

  // Text.
  static const Color textPrimary = paper;

  /// Labels, sub-lines, captions. 6.35:1 on the page, 5.05:1 on
  /// [surfaceRaised].
  static const Color textSecondary = Color(0xFF9D988C);
  static const Color textTertiary = Color(0xFFB8B3A7);

  /// Quiet text that still has to be read: same value as [textSecondary] so
  /// it keeps AA on every surface.
  static const Color textMuted = Color(0xFF9D988C);

  /// Disabled and decorative text only (rank numerals, inactive labels).
  /// Fails AA for body text: 3.34:1 on the page, 2.66:1 on [surfaceRaised].
  static const Color textDim = Color(0xFF6E695F);
  static const Color textInactive = Color(0x99F3EFE4); // Paper at 60%
  static const Color textFaint = Color(0x73F3EFE4); // Paper at 45%
  static const Color textPlaceholder = textDim;
  static const Color textChip = textSecondary; // unselected sort chips

  /// Text and icons on any saturated or Paper fill: charcoal, never white.
  /// White on the Long green was 1.92:1. Was #FFFFFF.
  static const Color onAccent = Color(0xFF161513);

  /// Dark text on light fills. Was #0B0B0B; now the page colour.
  static const Color ink = Color(0xFF161513);

  // Lines.
  static const Color divider = Color(0x33F3EFE4); // Paper at 20%

  /// Behind every bottom sheet: black at 45%.
  static const Color scrim = Color(0x73000000);

  /// Kept for rules inside lists. Cards and boxes take no border in the
  /// redesign; do not use this as a card edge.
  static const Color hairline = Color(0x14F3EFE4); // Paper at 8%

  /// The dotted leader on a receipt row, between label and value. Below
  /// AA on purpose: it is a guide for the eye, never something to read.
  static const Color leader = Color(0xFF3B3833);

  /// A screen's main action (Post, Deposit, +): a Paper pill
  /// with charcoal text.
  static const Color action = paper;
  static const Color onAction = Color(0xFF161513);

  /// Interactive and selected, non-directional. Paper in the redesign (was
  /// azure #5AA6DE), so a selected chip is a Paper fill with [onAccent].
  static const Color accent = paper;
  static const Color accentTint = Color(0x38F3EFE4); // Paper at 22%

  /// Favourite stars.
  static const Color favorite = Color(0xFFF2B35A);

  /// Fee earnings and open (unsettled) calls.
  static const Color fees = Color(0xFF9685E0);

  // Direction: P/L, Long/Short, Bull/Bear
  // only. Never "action" or "success".
  static const Color long = Color(0xFF34D399);
  static const Color short = Color(0xFFF16082);

  /// Verified results, and one brand moment per screen. Never a button.
  static const Color highlighter = Color(0xFFF4E23D);

  /// Figma's #45413B: a sheet's grabber, and the bars and slashes drawn
  /// on a card. Eight files had typed it by hand.
  static const Color line = Color(0xFF45413B);

  /// The grabber over the scrim above a paper receipt, lighter than [line]
  /// so it still reads against the dimmed page.
  static const Color lineOnScrim = Color(0xFF6F6B62);

  /// A dark well inside a card: the funding ledger and the invite card.
  static const Color inset = Color(0xFF1A1917);

  /// Errors.
  static const Color ember = Color(0xFFFF5F1F);

  /// Warnings, the current step in a flow, unread dots.
  static const Color amber = Color(0xFFFFA62B);

  /// The one gradient, always stepped: ASCII scenes and the brand chart's
  /// glow, nowhere else. Darkest to brightest.
  static const List<Color> sunrise = [
    Color(0xFF2B2925),
    Color(0xFF3A2316),
    Color(0xFF55301A),
    Color(0xFF7A3417),
    Color(0xFF9A461C),
    Color(0xFFC8501B),
    Color(0xFFFF5F1F),
    Color(0xFFFF8424),
    Color(0xFFFFA62B),
    Color(0xFFFFC83A),
  ];
}
