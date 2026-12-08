import 'package:flutter/widgets.dart';

import '../tokens/vista_colors.dart';
import '../tokens/vista_metrics.dart';
import '../tokens/vista_motion.dart';
import '../tokens/vista_typography.dart';
import 'vista_pressable.dart';

/// A page's top-level views as words, the redesign's tab style (Figma
/// "Feed tabs" on Home 424:11509, "Tabs" on Explore 120:2290 / 668:5876):
/// each label 20 Bold, Paper when selected and dim when not, left aligned.
/// No underline and no pill: the colour is the whole signal. 44pt tall.
///
/// Lifted from Home's feed tabs when Explore took the same header
/// (2026-11-20), so the two can't drift. On a 320 phone at 1.3x text the
/// words scale down as a group rather than overflow, so whatever sits at
/// the row's end keeps its size.
class VistaTitleTabs extends StatelessWidget {
  const VistaTitleTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.gap = VistaSpace.gutter,
    this.counts,
  });

  final List<String> labels;
  final List<String>? counts;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  /// Between the words: 16 on Home, 18 on Explore, as Figma spaces them.
  final double gap;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, label) in labels.indexed) ...[
            if (i > 0) SizedBox(width: gap),
            _Tab(
              label,
              count: counts?[i],
              selected: i == selectedIndex,
              onTap: () {
                if (i != selectedIndex) onChanged(i);
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab(
    this.label, {
    this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: count == null ? label : '$label $count',
      excludeSemantics: true,
      child: VistaPressable(
        onTap: onTap,
        child: SizedBox(
          height: VistaSize.tapTarget,
          child: Center(
            child: AnimatedDefaultTextStyle(
              duration: VistaMotion.state,
              style: VistaType.titleDense.copyWith(
                color: selected ? VistaColors.textPrimary : VistaColors.textDim,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label),
                  if (count case final value?) ...[
                    const SizedBox(width: VistaSpace.xs),
                    Text(
                      value,
                      style: VistaType.secondary.copyWith(
                        color: selected
                            ? VistaColors.textSecondary
                            : VistaColors.textDim,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
