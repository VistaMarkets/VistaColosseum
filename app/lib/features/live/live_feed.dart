import '../../core/app_activity.dart';

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';

/// Live values for the demo, as money (#4): a few headline figures drift a
/// little every few seconds so the rolling digits have something to show,
/// and a Gateway price, once [set], replaces its market's drift exactly.
/// Off under `flutter test`, so tests stay deterministic and leave no
/// timers running.
class LiveFeed {
  LiveFeed._();

  static final _values = <String, ValueNotifier<Decimal>>{};
  static final _steps = <String, Decimal>{};
  static final _bases = <String, Decimal>{};
  static final _scales = <String, int>{};

  /// Each simulated value as it walks, two places finer than it is shown:
  /// a move too small to show still adds up. Only its rounding is read.
  static final _walks = <String, Decimal>{};

  /// Keys whose value comes from real data ([set]); they never drift and a
  /// caller's simulated base never overwrites them.
  static final _pinned = <String>{};
  static Timer? _timer;
  static final _random = math.Random(7);

  static bool get enabled =>
      kIsWeb || !Platform.environment.containsKey('FLUTTER_TEST');

  /// The live value for [key], starting at [base]. Each tick it moves by up
  /// to [step] either way, and reads at [scale] places. A new [base] (cash
  /// debited, demo reset) starts a fresh value there; callers rebuild with
  /// it, so no one is notified mid-build.
  static ValueListenable<Decimal> watch(
    String key,
    Decimal base,
    Decimal step, {
    int scale = 2,
  }) {
    _steps[key] = step;
    _scales[key] = scale;
    if (!_values.containsKey(key) ||
        (!_pinned.contains(key) && _bases[key] != base)) {
      _bases[key] = base;
      _walks[key] = base;
      _values[key] = ValueNotifier(base);
    }
    final v = _values[key]!;
    _run();
    return v;
  }

  /// Ticks every three seconds while the app is on screen; off screen the
  /// walk waits where it is (AppActivity).
  static void _run() {
    if (!enabled) return;
    if (!_following) {
      _following = true;
      AppActivity.foreground.addListener(_run);
    }
    if (AppActivity.foreground.value) {
      _timer ??= Timer.periodic(const Duration(seconds: 3), (_) => _tick());
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  static bool _following = false;

  /// Sets [key] to a real [value] (a Gateway price) and pins it: from now on
  /// only further [set] calls move it.
  static void set(String key, Decimal value) {
    _pinned.add(key);
    final v = _values[key];
    if (v == null) {
      _values[key] = ValueNotifier(value);
    } else {
      v.value = value;
    }
  }

  /// One tick, for a test: the timer is off under `flutter test`.
  @visibleForTesting
  static void tick() => _tick();

  static void _tick() {
    for (final MapEntry(:key, :value) in _values.entries) {
      if (_pinned.contains(key)) continue;
      final step = _steps[key] ?? Decimal.zero;
      final scale = _scales[key] ?? 2;
      // Mostly small moves, occasionally none. The random draw is the one
      // double here, and it becomes a share of the step at four places.
      final share = quantize(_random.nextDouble() * 2 - 1, scale: 4);
      final move = (step * share).round(scale: scale + 2);
      if (move.abs() < step * d('0.1')) continue;
      // Set from outside since the last tick: walk on from there.
      var walk = _walks[key] ?? value.value;
      if (walk.round(scale: scale) != value.value) walk = value.value;
      walk += move;
      _walks[key] = walk;
      value.value = walk.round(scale: scale);
    }
  }
}

/// Formats a dollar figure with thousands separators, e.g. $12,486 or
/// $67,412.50.
String formatUsd(double v, {int decimals = 0}) {
  final fixed = v.abs().toStringAsFixed(decimals);
  final parts = fixed.split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final sign = v < 0 ? '−' : '';
  return '$sign\$$whole${parts.length > 1 ? '.${parts[1]}' : ''}';
}

/// [formatUsd] for an exact figure, rounded once as a Decimal.
String formatUsdDecimal(Decimal v, {int decimals = 0}) =>
    formatUsd(toPixels(v, scale: decimals), decimals: decimals);

/// Formats int cents exactly, e.g. 36645 → $366.45. Every stored money
/// figure (order costs, receipts) is shown through this.
String formatCents(int cents) {
  final abs = cents.abs();
  final whole = (abs ~/ 100).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final sign = cents < 0 ? '−' : '';
  return '$sign\$$whole.${(abs % 100).toString().padLeft(2, '0')}';
}

/// A live dollar figure that rolls its digits as the feed moves it.
class LiveUsd extends StatelessWidget {
  const LiveUsd({
    super.key,
    required this.feedKey,
    required this.base,
    required this.step,
    required this.style,
    this.decimals = 0,
  });

  final String feedKey;
  final Decimal base;
  final Decimal step;
  final TextStyle style;
  final int decimals;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Decimal>(
      valueListenable: LiveFeed.watch(feedKey, base, step, scale: decimals),
      builder: (context, v, _) => VistaRollingNumber(
        formatUsdDecimal(v, decimals: decimals),
        style: style,
      ),
    );
  }
}
