import 'package:flutter/material.dart';

import '../tokens/vista_colors.dart';
import '../tokens/vista_metrics.dart';
import '../tokens/vista_motion.dart';
import '../tokens/vista_typography.dart';
import '../vista_assets.dart';
import 'vista_glass.dart';
import 'vista_icon.dart';
import 'vista_navigation.dart';
import 'vista_pressable.dart';

/// Top bar with a back chevron, an optional centred title, and optional
/// trailing actions. Without actions an empty 44pt slot keeps the title
/// centred.
class VistaTitleBar extends StatelessWidget {
  const VistaTitleBar({
    super.key,
    required this.onBack,
    this.title,
    this.actions = const [],
  });

  final VoidCallback onBack;
  final String? title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: VistaSpace.xs),
      child: Row(
        children: [
          VistaIconButton(
            asset: VistaAssets.back,
            semanticLabel: 'Back',
            iconSize: VistaSize.icon,
            onPressed: onBack,
          ),
          Expanded(
            child: title == null
                ? const SizedBox.shrink()
                : Text(
                    title!,
                    textAlign: TextAlign.center,
                    // 17 Bold, as the redesign's bars title (S8).
                    style: VistaType.sectionDense,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
          ),
          if (actions.isEmpty)
            const SizedBox.square(dimension: VistaSize.tapTarget)
          else
            ...actions,
        ],
      ),
    );
  }
}

/// Rounded search input with a leading magnifier.
///
/// The filled variant is Figma's "Search field" (503:5878, 503:6000): a 44
/// pill on the surface, a 22pt magnifier, the query in 17 Medium, and a
/// round clear button once there is something to clear.
class VistaSearchField extends StatelessWidget {
  const VistaSearchField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.controller,
    this.bordered = false,
    this.onSubmitted,
    this.focusNode,
    this.autofocus = false,
  });

  final String hint;

  /// Focus for a page that opens and closes its search; [autofocus] puts
  /// the keyboard up as soon as it appears.
  final FocusNode? focusNode;
  final bool autofocus;
  final ValueChanged<String> onChanged;

  /// Called on the keyboard's search action.
  final ValueChanged<String>? onSubmitted;
  final TextEditingController? controller;

  /// Top-bar variant: hairline border, 16pt icon, lighter placeholder.
  final bool bordered;

  /// The filled variant's height (Figma 44).
  static const double height = 44;

  @override
  Widget build(BuildContext context) {
    final style = bordered
        ? VistaType.subhead.copyWith(fontWeight: FontWeight.w400)
        : VistaType.tab.copyWith(fontWeight: FontWeight.w500);
    final input = TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      // Tapping anywhere else puts the keyboard away
      // (VistaKeyboardDismiss).
      style: style,
      cursorColor: VistaColors.accent,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        isCollapsed: true,
        border: InputBorder.none,
        hintText: hint,
        hintStyle: style.copyWith(
          color: bordered ? VistaColors.textMuted : VistaColors.textPlaceholder,
        ),
      ),
    );
    if (bordered) {
      // The bottom search floats like the nav: a frosted pill.
      return VistaGlass(
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: VistaSpace.xl),
          child: Row(
            children: [
              const VistaIcon(VistaAssets.search16, size: 16),
              const SizedBox(width: VistaSpace.md),
              Expanded(child: input),
            ],
          ),
        ),
      );
    }
    final c = controller;
    return Container(
      height: height,
      padding: const EdgeInsets.only(left: VistaSpace.xxl),
      decoration: BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.circular(VistaRadius.pill),
      ),
      child: Row(
        children: [
          const VistaIcon(
            VistaAssets.search,
            size: 22,
            color: VistaColors.textPrimary,
          ),
          const SizedBox(width: VistaSpace.lg),
          Expanded(child: input),
          if (c == null)
            const SizedBox(width: VistaSpace.xxl)
          else
            ValueListenableBuilder(
              valueListenable: c,
              builder: (context, value, _) => value.text.isEmpty
                  ? const SizedBox(width: VistaSpace.xxl)
                  : _ClearButton(
                      onPressed: () {
                        c.clear();
                        onChanged('');
                      },
                    ),
            ),
        ],
      ),
    );
  }
}

/// The search field's clear button: a 20pt round "×" on the raised surface,
/// in a 44 tap target. Part of the field's tap region, so clearing keeps
/// the keyboard up for the next query (docs/KEYBOARD_BEHAVIOR.md).
class _ClearButton extends StatelessWidget {
  const _ClearButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextFieldTapRegion(child: _button());

  Widget _button() => Semantics(
    // Its own node: merged into the row, a screen reader's double tap would
    // land on the field.
    container: true,
    button: true,
    label: 'Clear search',
    excludeSemantics: true,
    child: VistaPressable(
      onTap: onPressed,
      child: SizedBox.square(
        dimension: VistaSize.tapTarget,
        child: Center(
          child: Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: VistaColors.surfaceRaised,
              shape: BoxShape.circle,
            ),
            child: Text(
              '×',
              style: VistaType.bodyDense.copyWith(
                fontWeight: FontWeight.w700,
                color: VistaColors.textSecondary,
                height: 1,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Follow / Following toggle: accent when not following, neutral when
/// following. 30 tall inside a 44 tap target.
class VistaFollowButton extends StatelessWidget {
  const VistaFollowButton({
    super.key,
    required this.following,
    required this.onPressed,
    this.expand = false,
    this.followLabel = 'Follow',
  });

  /// What it says before you follow: "Follow back" on someone who
  /// followed you first.
  final String followLabel;

  final bool following;
  final VoidCallback onPressed;

  /// Fill the available width (profile header) instead of hugging the label.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final label = following ? 'Following' : followLabel;
    return Semantics(
      button: true,
      toggled: following,
      label: label,
      excludeSemantics: true,
      child: VistaPressable(
        feel: VistaFeel.action,
        heavy: true,
        onTap: onPressed,
        child: SizedBox(
          height: VistaSize.tapTarget,
          child: Center(
            widthFactor: 1,
            child: AnimatedContainer(
              duration: VistaMotion.state,
              height: 30,
              width: expand ? double.infinity : null,
              padding: const EdgeInsets.symmetric(horizontal: VistaSpace.xxl),
              decoration: BoxDecoration(
                color: following
                    ? VistaColors.surfaceRaised
                    : VistaColors.accent,
                borderRadius: BorderRadius.circular(VistaRadius.pill),
              ),
              child: Center(
                widthFactor: 1,
                // Morphs Follow ⇄ Following, the pill easing to its width.
                child: VistaMorphLabel(
                  label,
                  style: VistaType.body.copyWith(
                    color: following
                        ? VistaColors.textPrimary
                        : VistaColors.onAccent,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small grey tag beside a name, e.g. "Follows you".
class VistaBadge extends StatelessWidget {
  const VistaBadge(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: VistaColors.surfaceRaised,
        borderRadius: BorderRadius.circular(VistaRadius.sm),
      ),
      child: Text(
        label,
        style: VistaType.micro.copyWith(color: VistaColors.textMuted),
      ),
    );
  }
}

/// 64pt person row: avatar, name with optional lock and badge, a stats line,
/// and a trailing widget (usually a [VistaFollowButton]).
class VistaPersonRow extends StatelessWidget {
  const VistaPersonRow({
    super.key,
    required this.name,
    required this.stats,
    this.emphasis,
    this.locked = false,
    this.badge,
    this.trailing,
    this.onPressed,
    this.gutter = VistaSpace.gutter,
  });

  final String name;

  /// Side padding: the page gutter, or 0 inside a page that already has
  /// its own margins (the onboarding steps' 24).
  final double gutter;

  /// Stats line, e.g. "118 calls · 1 open".
  final String stats;

  /// Optional tail of the stats line in a quieter grey, e.g. "Market $31.5M".
  final String? emphasis;
  final bool locked;
  final String? badge;
  final Widget? trailing;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final meta = VistaType.chip.copyWith(
      fontWeight: FontWeight.w500,
      color: VistaColors.textSecondary,
    );
    return VistaPressable(
      scale: 0.98,
      onTap: onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          child: Row(
            children: [
              const VistaIcon(
                VistaAssets.personAvatar,
                size: VistaSize.avatarLarge,
              ),
              const SizedBox(width: VistaSpace.xl),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            style: VistaType.subhead,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (locked) ...[
                          const SizedBox(width: VistaSpace.sm),
                          Semantics(
                            label: 'Private account',
                            child: const VistaIcon(
                              VistaAssets.lock,
                              size: 10,
                              height: 12,
                            ),
                          ),
                        ],
                        if (badge != null) ...[
                          const SizedBox(width: VistaSpace.sm),
                          // On a 320 phone at large text the name, lock and
                          // badge can outgrow the column: the badge shrinks
                          // rather than pushing past the follow button.
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: VistaBadge(badge!),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: VistaSpace.xxs),
                    Text.rich(
                      TextSpan(
                        text: stats,
                        children: [
                          if (emphasis != null)
                            TextSpan(
                              text: '   $emphasis',
                              style: meta.copyWith(
                                color: VistaColors.textMuted,
                              ),
                            ),
                        ],
                      ),
                      style: meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: VistaSpace.xl),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Divider between list rows, inset to start under the text (past a 40pt
/// avatar + 12 gap + 16 gutter).
class VistaListDivider extends StatelessWidget {
  const VistaListDivider({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 68, right: VistaSpace.gutter),
    child: Container(height: 1, color: VistaColors.hairline),
  );
}

/// Slim app top bar: avatar, bordered search/ask field, notifications bell.
class VistaSearchTopBar extends StatelessWidget {
  const VistaSearchTopBar({
    super.key,
    required this.hint,
    this.controller,
    this.onChanged,
    this.onSubmitted,
    this.onBell,
  });

  final String hint;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onBell;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        2,
        VistaSpace.xs,
        VistaSpace.xl,
      ),
      child: Row(
        children: [
          const VistaIcon(VistaAssets.topBarAvatar, size: 32),
          const SizedBox(width: VistaSpace.xl),
          Expanded(
            child: VistaSearchField(
              bordered: true,
              controller: controller,
              hint: hint,
              onChanged: onChanged ?? (_) {},
              onSubmitted: onSubmitted,
            ),
          ),
          VistaIconButton(
            asset: VistaAssets.bell,
            semanticLabel: 'Notifications',
            iconSize: 22,
            onPressed: onBell,
          ),
        ],
      ),
    );
  }
}
