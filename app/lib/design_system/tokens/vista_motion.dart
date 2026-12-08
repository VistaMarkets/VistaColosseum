import 'package:flutter/animation.dart';

/// Motion standards: one set of durations and curves for the whole app.
abstract final class VistaMotion {
  /// A control pressing down, and springing back.
  static const pressIn = Duration(milliseconds: 90);
  static const pressOut = Duration(milliseconds: 160);

  /// Small state changes: colour, underline, chip selection.
  static const state = Duration(milliseconds: 180);

  /// Sheets rising and falling.
  static const sheetIn = Duration(milliseconds: 380);
  static const sheetOut = Duration(milliseconds: 240);

  /// A live value easing to its new figure (charts, levels).
  static const live = Duration(milliseconds: 450);

  /// A transition under Reduce Motion (MOBILE_INTERACTIONS §6): a short
  /// cross-fade in place of any rise, slide or resize.
  static const reduced = Duration(milliseconds: 120);

  /// How long a confirmed action shows its result before the sheet closes.
  static const confirmHold = Duration(milliseconds: 450);

  /// Switching tabs: the old tab fades out, the new one fades in
  /// (`app_shell.dart`'s fade-through, Material's 90 / 210 split).
  static const tab = Duration(milliseconds: 300);

  /// Content changing in place: a step of a flow, a section opening and
  /// its chevron turning, a switcher's cross-fade.
  static const swap = Duration(milliseconds: 220);

  /// A dragged thing let go, easing to where it rests: a pager page, a
  /// sheet's detent, a sliding indicator.
  static const settle = Duration(milliseconds: 280);

  /// The sideways no of a tap that can't go through (`VistaShake`).
  static const shake = Duration(milliseconds: 300);

  /// A small overshoot pop, with the [pop] curve: a like, a watch, a
  /// marker landing.
  static const popIn = Duration(milliseconds: 320);

  /// A chart reshaping into a new timeframe (`chart_morph.dart`): long
  /// enough to follow the line from one shape to the next.
  static const morph = Duration(milliseconds: 420);

  static const enter = Curves.easeOutCubic;
  static const exit = Curves.easeInCubic;
  static const sheet = Curves.easeOutQuint;

  /// Small pops only (a like, a marker).
  static const pop = Curves.easeOutBack;
}
