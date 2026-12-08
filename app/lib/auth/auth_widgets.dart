import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../design_system/design_system.dart';
import '../features/settings/legal_screen.dart';

/// The sign-in screens' 48pt pill (Figma 668:238, 1755:1098): optional 24pt
/// mark, 12pt gap, the label in the app's button type ([VistaType.headline],
/// sentence case, as [VistaPillButton] and Apple's "Continue with Apple").
/// Busy, it shows a spinner in place of both; with no [onTap] it greys out
/// (another sign-in is running, or the form isn't complete).
///
/// Its own widget rather than [VistaPillButton] because it carries a brand
/// mark and every sign-in button needs the busy state.
class AuthButton extends StatelessWidget {
  const AuthButton({
    super.key,
    required this.label,
    required this.color,
    required this.onTap,
    this.foreground = VistaColors.textPrimary,
    this.busy = false,
    this.busyLabel = 'Signing in',
    this.icon,
  });

  final String label;
  final String? icon;
  final Color color;
  final Color foreground;
  final bool busy;

  /// What a screen reader says while [busy].
  final String busyLabel;
  final VoidCallback? onTap;

  /// The most a label follows the system text size.
  static const labelMaxScale = 1.15;

  /// Not ready yet (the form is incomplete, or another sign-in is running).
  static const disabledFill = VistaColors.surfaceRaised;
  static const disabledForeground = VistaColors.textMuted;

  @override
  Widget build(BuildContext context) {
    // Disabled is its own solid palette, not the button faded: a faded
    // accent read as muddy navy with an illegible label.
    final disabled = onTap == null && !busy;
    final fill = disabled ? disabledFill : color;
    final fg = disabled ? disabledForeground : foreground;
    return Semantics(
      // Its own node, so text beside it (a summary line) isn't read into
      // the button's label.
      container: true,
      button: true,
      enabled: onTap != null,
      label: label,
      value: busy ? busyLabel : null,
      liveRegion: busy,
      excludeSemantics: true,
      child: VistaPressable(
        scale: 0.97,
        onTap: onTap,
        child: AnimatedContainer(
          duration: VistaMotion.state,
          height: 48,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(48),
          ),
          padding: const EdgeInsets.symmetric(horizontal: VistaSpace.xxl),
          // Labels follow larger text up to 1.15x, where the longest
          // ("Continue with Google") still fits a 320pt phone, so the
          // three always render at one size. Past that the 48pt pill is
          // the limit; the FittedBox only guards against a cut-off label.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: labelMaxScale,
            child: busy
                ? Center(
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: fg,
                      ),
                    ),
                  )
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[
                          SvgPicture.asset(
                            icon!,
                            width: 24,
                            height: 24,
                            colorFilter: ColorFilter.mode(fg, BlendMode.srcIn),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Text(
                          label,
                          maxLines: 1,
                          style: VistaType.headline.copyWith(color: fg),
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

/// "By continuing, you agree to the Terms of Service and Privacy Policy."
/// Under every way into an account, each name opening its document.
class AuthTermsLine extends StatefulWidget {
  const AuthTermsLine({super.key});

  /// The line's height at 1x, a line at a time (it wraps to two on every
  /// phone): for layouts that reserve room for it.
  static const lineHeight = 18.0;

  @override
  State<AuthTermsLine> createState() => _AuthTermsLineState();
}

class _AuthTermsLineState extends State<AuthTermsLine> {
  late final _terms = TapGestureRecognizer()
    ..onTap = () => showLegalDoc(context, LegalDoc.terms);
  late final _privacy = TapGestureRecognizer()
    ..onTap = () => showLegalDoc(context, LegalDoc.privacy);

  static final _link = VistaType.bodyRegular.copyWith(
    color: VistaColors.textPrimary,
    fontWeight: FontWeight.w600,
  );

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        text: 'By continuing, you agree to the ',
        children: [
          TextSpan(text: 'Terms of Service', style: _link, recognizer: _terms),
          const TextSpan(text: ' and '),
          TextSpan(text: 'Privacy Policy', style: _link, recognizer: _privacy),
          const TextSpan(text: '.'),
        ],
      ),
      textAlign: TextAlign.center,
      style: VistaType.bodyRegular.copyWith(height: 1.38),
    );
  }
}

/// A 48pt rounded field, ringed in the accent while it has focus.
class AuthFieldBox extends StatelessWidget {
  const AuthFieldBox({super.key, required this.focused, required this.child});

  final bool focused;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: VistaMotion.state,
      height: 48,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.circular(48),
        border: Border.all(
          color: focused ? VistaColors.accent : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: child,
    );
  }
}

/// Focuses [focus] once the page has slid in, so the keyboard doesn't rise
/// during the push and the two animations don't fight.
void focusAfterTransition(State state, FocusNode focus) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!state.mounted) return;
    final animation = ModalRoute.of(state.context)?.animation;
    if (animation == null || animation.isCompleted) {
      focus.requestFocus();
      return;
    }
    void listener(AnimationStatus status) {
      if (status != AnimationStatus.completed) return;
      animation.removeStatusListener(listener);
      if (state.mounted) focus.requestFocus();
    }

    animation.addStatusListener(listener);
  });
}

/// Under a step's title.
final authSubtitle = VistaType.rowRegular.copyWith(
  color: VistaColors.textSecondary,
  height: 1.35,
);

/// The input as Edit Profile sets it.
final authInput = VistaType.subheadMuted.copyWith(
  fontWeight: FontWeight.w400,
  color: VistaColors.textPrimary,
);

/// A text link for the top row (e.g. "Log out"), 44pt tall.
class AuthTopLink extends StatelessWidget {
  const AuthTopLink(this.label, {super.key, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: VistaPressable(
        onTap: onTap,
        child: SizedBox(
          height: 44,
          child: Center(
            child: Text(
              label,
              style: VistaType.subhead.copyWith(
                color: onTap == null
                    ? VistaColors.textMuted
                    : VistaColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
