import 'package:flutter/foundation.dart';

/// A tap on the bottom tab that is already open: back to its top, as every
/// phone app does (docs/MOBILE_INTERACTIONS.md, re-tap to top).
///
/// The shell reports it; a tab that scrolls with its own controller (Home's
/// feed pager, Explore's list) listens and goes to its start. Tabs whose
/// list uses the primary scroll controller are scrolled by the shell.
abstract final class TabReselect {
  static final _taps = ValueNotifier<(int, int)>((-1, 0));

  /// The last re-tapped tab, and a count so the same tab twice still fires.
  static ValueListenable<(int, int)> get taps => _taps;

  static void tap(int tab) => _taps.value = (tab, _taps.value.$2 + 1);
}
