import 'package:flutter/widgets.dart';

import '../tokens/vista_motion.dart';

/// A list row's entrance, the first time its list ([group]) shows in a
/// session: it fades in with an 8pt rise, [index] × 30ms after the first.
/// Only the first eight rows wait; the rest, and every later showing of
/// the list (a tab switch, coming back), appear at once. Off under reduced
/// motion.
class VistaStagger extends StatefulWidget {
  const VistaStagger({
    super.key,
    required this.group,
    required this.index,
    required this.child,
  });

  /// Which list: it staggers once per session.
  final String group;
  final int index;
  final Widget child;

  /// Lists that have already made their entrance.
  static final _played = <String>{};

  /// Forgets every entrance (a demo reset, tests).
  static void reset() => _played.clear();

  @override
  State<VistaStagger> createState() => _VistaStaggerState();
}

class _VistaStaggerState extends State<VistaStagger>
    with SingleTickerProviderStateMixin {
  AnimationController? _c;

  @override
  void initState() {
    super.initState();
    final first = !VistaStagger._played.contains(widget.group);
    if (!first || widget.index >= 8) return;
    // Rows built in the same frame all see the list as new; it counts as
    // shown once that frame is done.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => VistaStagger._played.add(widget.group),
    );
    // The wait is part of the animation (an interval), not a timer.
    final wait = 30 * widget.index;
    final c = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 280 + wait),
    );
    _c = c;
    _curve = CurvedAnimation(
      parent: c,
      curve: Interval(wait / (280 + wait), 1, curve: VistaMotion.enter),
    );
    c.forward();
  }

  CurvedAnimation? _curve;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _c?.value = 1;
    }
  }

  @override
  void dispose() {
    _curve?.dispose();
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _curve;
    if (t == null) return widget.child;
    return FadeTransition(
      opacity: t,
      child: AnimatedBuilder(
        animation: t,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, 8 * (1 - t.value)),
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}
