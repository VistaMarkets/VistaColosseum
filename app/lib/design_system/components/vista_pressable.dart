import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../tokens/vista_motion.dart';

/// What a tap feels like: the app's one haptic rule.
enum VistaFeel {
  /// Rows, cards and links: the press shows, no haptic.
  quiet,

  /// Picking among options (tabs, chips, toggles): a selection tick.
  select,

  /// A main action (Long, Short, Post, Follow, Deposit): a light tap.
  action,
}

/// The app's one press: everything tappable shrinks a touch while held and
/// springs back on release, with the haptic its [feel] calls for. A main
/// action ([heavy]) presses further and darkens rather than fading, so the
/// buttons that matter feel weightier than a row. Nothing moves while
/// disabled, and nothing moves under reduced motion (the haptic still
/// plays).
class VistaPressable extends StatefulWidget {
  const VistaPressable({
    super.key,
    required this.onTap,
    required this.child,
    this.scale = 0.97,
    this.feel = VistaFeel.quiet,
    this.heavy = false,
  });

  final VoidCallback? onTap;
  final Widget child;
  final double scale;
  final VistaFeel feel;

  /// A main action: presses to 96% and darkens.
  final bool heavy;

  @override
  State<VistaPressable> createState() => _VistaPressableState();
}

class _VistaPressableState extends State<VistaPressable> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  void _tap() {
    switch (widget.feel) {
      case VistaFeel.quiet:
        break;
      case VistaFeel.select:
        HapticFeedback.selectionClick();
      case VistaFeel.action:
        HapticFeedback.lightImpact();
    }
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final down = enabled && _down && !still;
    final duration = down ? VistaMotion.pressIn : VistaMotion.pressOut;
    final scale = widget.heavy ? 0.96 : widget.scale;
    Widget child = widget.child;
    if (widget.heavy) {
      // Darken the button's own pixels, not a box around it.
      child = TweenAnimationBuilder<double>(
        tween: Tween(end: down ? 1 : 0),
        duration: duration,
        builder: (context, t, child) => t == 0
            ? child!
            : ColorFiltered(
                colorFilter: ColorFilter.mode(
                  Color.fromRGBO(0, 0, 0, 0.14 * t),
                  BlendMode.srcATop,
                ),
                child: child,
              ),
        child: child,
      );
    } else {
      child = AnimatedOpacity(
        opacity: down ? 0.85 : 1,
        duration: duration,
        child: child,
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? _tap : null,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      child: AnimatedScale(
        scale: down ? scale : 1,
        duration: duration,
        curve: down ? Curves.easeOut : VistaMotion.pop,
        child: child,
      ),
    );
  }
}

/// Shakes [child] sideways once each time [count] goes up: the answer to a
/// tap that can't go through (an order missing an amount, say). Pair it with
/// a heavy haptic.
class VistaShake extends StatelessWidget {
  const VistaShake({super.key, required this.count, required this.child});

  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (count == 0) return child;
    return TweenAnimationBuilder<double>(
      key: ValueKey(count),
      tween: Tween(begin: 0, end: 1),
      duration: VistaMotion.shake,
      builder: (context, t, child) => Transform.translate(
        offset: Offset(math.sin(t * math.pi * 6) * 6 * (1 - t), 0),
        child: child,
      ),
      child: child,
    );
  }
}
