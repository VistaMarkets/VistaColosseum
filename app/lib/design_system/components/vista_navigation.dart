import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'vista_pressable.dart';
import '../tokens/vista_colors.dart';
import '../tokens/vista_metrics.dart';
import '../tokens/vista_typography.dart';
import 'vista_glass.dart';
import 'vista_icon.dart';
import '../tokens/vista_motion.dart';

/// Slim top bar: avatar + handle on the left, icon actions on the right.
class VistaTopBar extends StatelessWidget {
  const VistaTopBar({
    super.key,
    required this.avatarAsset,
    required this.handle,
    this.actions = const [],
  });

  final String avatarAsset;
  final String handle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: VistaSize.tapTarget),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
        child: Row(
          children: [
            VistaIcon(avatarAsset, size: VistaSize.avatar),
            const SizedBox(width: VistaSpace.md),
            Expanded(
              child: Text(
                handle,
                style: VistaType.body,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            ...actions,
          ],
        ),
      ),
    );
  }
}

/// Centred text tabs with an accent underline and a hairline divider.
class VistaSegmentedTabs extends StatefulWidget {
  const VistaSegmentedTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.counts,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  /// Optional smaller figure after each label (e.g. "Followers 1,204").
  final List<String>? counts;

  @override
  State<VistaSegmentedTabs> createState() => _VistaSegmentedTabsState();
}

class _VistaSegmentedTabsState extends State<VistaSegmentedTabs> {
  /// Where each tab's underline sits; the one underline slides between.
  late List<GlobalKey> _slots = _keys();

  List<GlobalKey> _keys() => [for (final _ in widget.labels) GlobalKey()];

  List<String> get labels => widget.labels;
  int get selectedIndex => widget.selectedIndex;
  ValueChanged<int> get onChanged => widget.onChanged;
  List<String>? get counts => widget.counts;

  @override
  void didUpdateWidget(VistaSegmentedTabs old) {
    super.didUpdateWidget(old);
    if (old.labels.length != widget.labels.length) _slots = _keys();
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var i = 0; i < labels.length; i++) {
      if (i > 0) {
        children.add(
          Container(width: 1, height: 11, color: VistaColors.divider),
        );
      }
      children.add(_tab(i));
    }
    return SizedBox(
      height: VistaSize.tapTarget,
      child: Center(
        // Labels with counts ("Followers 1,204 | Following 128") outgrow a
        // 320 phone at 1.3x text: the tabs and their underline scale down
        // together rather than overflowing.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: VistaSlidingIndicator(
            slots: _slots,
            selected: selectedIndex,
            color: VistaColors.accent,
            child: Row(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      ),
    );
  }

  Widget _tab(int i) {
    final selected = i == selectedIndex;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onChanged(i);
        },
        // 14 either side of the divider, per Figma's 14px gap.
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: VistaSpace.xxl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  AnimatedDefaultTextStyle(
                    duration: VistaMotion.state,
                    curve: VistaMotion.enter,
                    style: VistaType.tab.copyWith(
                      color: selected
                          ? VistaColors.textPrimary
                          : VistaColors.textInactive,
                    ),
                    child: Text(labels[i]),
                  ),
                  if (counts != null) ...[
                    const SizedBox(width: 5),
                    Text(
                      counts![i],
                      style: VistaType.body.copyWith(
                        color: selected
                            ? VistaColors.textMuted
                            : VistaColors.textFaint,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: VistaSpace.xs),
              // The underline's slot; the one underline slides here.
              SizedBox(key: _slots[i], width: 20, height: 2),
            ],
          ),
        ),
      ),
    );
  }
}

/// A sideways row of pill choices, such as People’s sorts:
/// the picked one an off-white pill with dark text (the main-action colour),
/// the rest grey; 34 tall in a 44pt target, scrolling sideways when the
/// phone is too narrow for them all.
class VistaPillChoices extends StatelessWidget {
  const VistaPillChoices({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) const SizedBox(width: VistaSpace.md),
            _pill(i),
          ],
        ],
      ),
    );
  }

  Widget _pill(int i) {
    final on = i == selectedIndex;
    return Semantics(
      button: true,
      selected: on,
      child: VistaPressable(
        onTap: () {
          if (!on) HapticFeedback.selectionClick();
          onChanged(i);
        },
        child: SizedBox(
          height: VistaSize.tapTarget,
          child: Center(
            child: AnimatedContainer(
              duration: VistaMotion.state,
              curve: VistaMotion.enter,
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 15),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? VistaColors.action : VistaColors.surface,
                borderRadius: BorderRadius.circular(17),
              ),
              child: Text(
                labels[i],
                style: VistaType.subhead.copyWith(
                  color: on ? VistaColors.onAction : VistaColors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class VistaNavItem {
  const VistaNavItem({required this.label, required this.asset});

  final String label;
  final String asset;
}

/// Floating capsule bottom navigation: equal slots, each an icon over its
/// label.
///
/// One pill slides from the old slot to the new one, and icon and label
/// colours blend across with it. A tap part-way through carries on from
/// wherever the pill is. Taps press the slot in slightly and give a
/// selection haptic.
class VistaBottomNav extends StatefulWidget {
  const VistaBottomNav({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onChanged,
  });

  final List<VistaNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  State<VistaBottomNav> createState() => _VistaBottomNavState();
}

class _VistaBottomNavState extends State<VistaBottomNav>
    with SingleTickerProviderStateMixin {
  /// Material's emphasized easing: quick to leave, long gentle settle.
  static const Curve _curve = Cubic(0.2, 0, 0, 1);

  late final AnimationController _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
    value: 1,
  );

  /// Each slot's share of the pill when the current move began.
  late List<double> _from = _oneHot(widget.selectedIndex);

  int? _pressed;

  List<double> _oneHot(int index) => [
    for (var i = 0; i < widget.items.length; i++) i == index ? 1 : 0,
  ];

  /// How much of the pill each slot holds right now (they always sum to 1).
  List<double> _selection(int target) {
    final c = _curve.transform(_move.value);
    return [
      for (var i = 0; i < _from.length; i++)
        _from[i] + ((i == target ? 1 : 0) - _from[i]) * c,
    ];
  }

  @override
  void didUpdateWidget(VistaBottomNav old) {
    super.didUpdateWidget(old);
    if (old.selectedIndex != widget.selectedIndex) {
      _from = _selection(old.selectedIndex);
      _move.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  void _tap(int i) {
    if (i != widget.selectedIndex) HapticFeedback.selectionClick();
    widget.onChanged(i);
  }

  @override
  Widget build(BuildContext context) {
    // A floating frosted pill holding every tab (the same on every tab),
    // with the selected tab's pill inside it.
    return VistaGlass(
      height: VistaSize.navBar,
      padding: const EdgeInsets.all(VistaSpace.md),
      child: LayoutBuilder(
        builder: (context, constraints) => AnimatedBuilder(
          animation: _move,
          builder: (context, _) {
            final e = _selection(widget.selectedIndex);
            final slot = constraints.maxWidth / e.length;
            var pillLeft = 0.0;
            for (var i = 0; i < e.length; i++) {
              pillLeft += e[i] * i * slot;
            }
            return Stack(
              children: [
                Positioned(
                  left: pillLeft,
                  width: slot,
                  top: 0,
                  bottom: 0,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      color: VistaColors.surfaceSelected,
                      borderRadius: BorderRadius.all(
                        Radius.circular(VistaRadius.pill),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < e.length; i++)
                      Expanded(child: _item(i, e[i])),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _item(int i, double e) {
    final item = widget.items[i];
    final color = Color.lerp(VistaColors.textMuted, VistaColors.onAccent, e);
    return Semantics(
      button: true,
      selected: i == widget.selectedIndex,
      label: item.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = i),
        onTapUp: (_) => setState(() => _pressed = null),
        onTapCancel: () => setState(() => _pressed = null),
        onTap: () => _tap(i),
        child: AnimatedScale(
          scale: _pressed == i ? 0.92 : 1,
          duration: VistaMotion.pressIn,
          curve: Curves.easeOut,
          // Large text shrinks the pair to fit rather than spilling out.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: VistaSpace.xs),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  VistaIcon(item.asset, size: VistaSize.icon, color: color),
                  const SizedBox(height: 3),
                  Text(
                    item.label,
                    maxLines: 1,
                    softWrap: false,
                    style: VistaType.navLabel.copyWith(
                      color: color,
                      fontWeight: FontWeight.lerp(
                        FontWeight.w600,
                        FontWeight.w700,
                        e,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One underline that slides between tabs, the way the bottom nav's pill
/// does, rather than each tab fading its own in and out. Each tab keeps a
/// transparent slot where its underline sits ([slots], one key per tab);
/// the indicator is measured onto the [selected] slot and glides to the
/// next. Placed without motion the first time, and under reduced motion.
class VistaSlidingIndicator extends StatefulWidget {
  const VistaSlidingIndicator({
    super.key,
    required this.slots,
    required this.selected,
    required this.color,
    required this.child,
  });

  final List<GlobalKey> slots;
  final int selected;
  final Color color;
  final Widget child;

  @override
  State<VistaSlidingIndicator> createState() => _VistaSlidingIndicatorState();
}

class _VistaSlidingIndicatorState extends State<VistaSlidingIndicator> {
  final _stack = GlobalKey();
  Rect? _rect;
  bool _placed = false;

  void _measure() {
    if (!mounted || widget.selected >= widget.slots.length) return;
    final slot =
        widget.slots[widget.selected].currentContext?.findRenderObject()
            as RenderBox?;
    final stack = _stack.currentContext?.findRenderObject() as RenderBox?;
    if (slot == null || stack == null || !slot.hasSize) return;
    final rect = slot.localToGlobal(Offset.zero, ancestor: stack) & slot.size;
    if (rect == _rect) return;
    setState(() {
      _placed = _rect != null;
      _rect = rect;
    });
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final r = _rect;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Stack(
      key: _stack,
      clipBehavior: Clip.none,
      children: [
        widget.child,
        if (r != null)
          AnimatedPositioned(
            duration: _placed && !still ? VistaMotion.settle : Duration.zero,
            curve: const Cubic(0.2, 0, 0, 1),
            left: r.left,
            top: r.top,
            width: r.width,
            height: r.height,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: widget.color,
                  borderRadius: BorderRadius.circular(VistaRadius.pill),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A tab's content, cross-faded on a switch with a small shift the way the
/// tabs moved: the new page eases in from the side of the tab picked, the
/// old one eases out the other way. Instant under reduced motion.
class VistaTabContent extends StatefulWidget {
  const VistaTabContent({super.key, required this.index, required this.child});

  /// The picked tab; a change runs the switch.
  final int index;
  final Widget child;

  @override
  State<VistaTabContent> createState() => _VistaTabContentState();
}

class _VistaTabContentState extends State<VistaTabContent> {
  bool _forward = true;

  @override
  void didUpdateWidget(VistaTabContent old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) _forward = widget.index > old.index;
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final current = ValueKey(widget.index);
    return AnimatedSwitcher(
      duration: still ? Duration.zero : VistaMotion.swap,
      switchInCurve: VistaMotion.enter,
      switchOutCurve: VistaMotion.exit,
      // Top-aligned, so pages of different heights don't jump.
      layoutBuilder: (child, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, ?child],
      ),
      transitionBuilder: (child, animation) {
        final incoming = child.key == current;
        // A sixteenth of the way: a shift, not a slide.
        final dx = (incoming == _forward ? 1 : -1) * 0.06;
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: Offset(dx, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: KeyedSubtree(key: current, child: widget.child),
    );
  }
}

/// [child] as a shared element when [tag] is set: it flies from the list
/// that opened a page into the same picture on that page. Each list passes
/// its own tag (a section and an id), so a trader shown twice on one
/// screen never shares one.
Widget vistaHero(String? tag, Widget child) =>
    tag == null ? child : Hero(tag: tag, child: child);

/// A button label that morphs when it changes ("Follow" to "Following"):
/// the pill eases to its new width while the old word fades and shrinks
/// out and the new one fades and grows in. Instant under reduced motion.
class VistaMorphLabel extends StatelessWidget {
  const VistaMorphLabel(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    const d = VistaMotion.swap;
    return AnimatedSize(
      duration: still ? Duration.zero : d,
      curve: VistaMotion.enter,
      child: AnimatedSwitcher(
        duration: still ? Duration.zero : d,
        switchInCurve: VistaMotion.enter,
        switchOutCurve: VistaMotion.exit,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween(begin: 0.85, end: 1.0).animate(animation),
            child: child,
          ),
        ),
        layoutBuilder: (child, previous) =>
            Stack(alignment: Alignment.center, children: [...previous, ?child]),
        child: Text(text, key: ValueKey(text), style: style, maxLines: 1),
      ),
    );
  }
}
