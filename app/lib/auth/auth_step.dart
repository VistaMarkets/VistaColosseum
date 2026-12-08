import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design_system/design_system.dart';
import 'onboarding_steps.dart';

/// The frame every sign-in and onboarding step shares: a top row (back,
/// unless [leading] replaces it, and an optional [trailing] such as
/// "1 of 3"), title, subtitle and the step's fields at the top; its button
/// and small print ([footer]), if any, at the bottom (on the keyboard while
/// it is up). The page always scrolls: when the content is taller than the
/// screen (a long page, a short phone, very large text) the button follows
/// the fields instead of overflowing. Taps outside a field and scrolls put
/// the keyboard away.
class AuthStep extends StatelessWidget {
  const AuthStep({
    super.key,
    required this.title,
    required this.subtitle,
    required this.fields,
    this.footer = const [],
    this.canPop = true,
    this.onPopBlocked,
    this.leading,
    this.trailing,
    this.pinFooter = false,
    this.art,
    this.progress,
  });

  final String title;
  final Widget subtitle;
  final List<Widget> fields;
  final List<Widget> footer;

  /// False while a request is running, so back can't strand its result,
  /// or on a first page with nothing behind it.
  final bool canPop;

  /// Called when back is blocked by [canPop] (e.g. sign out instead).
  final VoidCallback? onPopBlocked;

  /// Replaces the back chevron at the top left.
  final Widget? leading;

  /// At the top right, e.g. the onboarding step count.
  final Widget? trailing;

  /// Keeps [footer] on screen while the fields scroll under it, behind a
  /// short fade: for a long page of choices, where the button would
  /// otherwise sit below the fold.
  final bool pinFooter;

  /// An ASCII scene across the top of the screen, behind the status bar
  /// and the back chevron, with the title starting under it (as-built
  /// Figma 248:2771). The scene's frames (VistaAssets); drawn full width at
  /// [_artAspect].
  final List<String>? art;

  /// Sign-up's step (1 to [OnboardingSteps.total]): draws the dot-matrix
  /// progress bar under the top row. The "n of 4" label is [trailing].
  final int? progress;

  /// The scenes are drawn 402 wide by 324 tall.
  static const _artAspect = 402 / 324;

  static const _backRow = 52.0;

  /// The side margin: the app's gutter, which is what every onboarding
  /// frame in Figma uses (titles, fields and buttons at x 16, buttons 370
  /// wide on the 402 frame). It was a hand-set 24 until 2026-11-19, which
  /// made these pages narrower than "You're in" and the Figma rows.
  static const _side = VistaSpace.gutter;

  /// The fade a pinned footer's content scrolls under.
  static const _fade = 32.0;

  @override
  Widget build(BuildContext context) {
    final keyboardUp = MediaQuery.viewInsetsOf(context).bottom > 0;
    // Room for the scene: the title starts a section gap under it. With the
    // keyboard up the scene folds away, so the field and the button stay in
    // view (docs/KEYBOARD_BEHAVIOR.md).
    final showArt = art != null && !keyboardUp;
    final artHeight = !showArt
        ? 0.0
        : MediaQuery.sizeOf(context).width / _artAspect;
    final artSpace = !showArt
        ? 0.0
        : math.max(
            0.0,
            artHeight +
                VistaSpace.section -
                MediaQuery.paddingOf(context).top -
                _backRow -
                VistaSpace.sm,
          );
    final top = [
      SizedBox(
        height: _backRow,
        child: Row(
          children: [
            leading ??
                Transform.translate(
                  // The chevron's ink sits on the side margin.
                  offset: const Offset(-10, 0),
                  child: VistaIconButton(
                    asset: VistaAssets.back,
                    semanticLabel: 'Back',
                    iconSize: VistaSize.icon,
                    onPressed: canPop
                        ? () => Navigator.of(context).maybePop()
                        : null,
                  ),
                ),
            const Spacer(),
            ?trailing,
          ],
        ),
      ),
      if (progress case final step?) ...[
        const SizedBox(height: VistaSpace.xs),
        OnboardingDots(step),
        const SizedBox(height: VistaSpace.md),
      ],
      if (showArt) SizedBox(height: artSpace),
      const SizedBox(height: VistaSpace.sm),
      Semantics(
        header: true,
        child: Text(
          title,
          style: VistaType.hero.copyWith(color: VistaColors.textPrimary),
        ),
      ),
      const SizedBox(height: VistaSpace.sm),
      subtitle,
      const SizedBox(height: VistaSpace.sectionLg),
      ...fields,
    ];
    final bottomGap = keyboardUp ? VistaSpace.md : VistaSpace.lg;
    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onPopBlocked?.call();
      },
      child: Scaffold(
        backgroundColor: VistaColors.background,
        body: Stack(
          children: [
            if (showArt)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: artHeight,
                child: VistaAsciiScene(art!, fade: _fade * 2),
              ),
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => FocusScope.of(context).unfocus(),
                child: SafeArea(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      if (pinFooter) {
                        return Column(
                          children: [
                            Expanded(
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: SingleChildScrollView(
                                      keyboardDismissBehavior:
                                          ScrollViewKeyboardDismissBehavior
                                              .onDrag,
                                      padding: const EdgeInsets.fromLTRB(
                                        _side,
                                        0,
                                        _side,
                                        _fade,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: top,
                                      ),
                                    ),
                                  ),
                                  const Positioned(
                                    left: 0,
                                    right: 0,
                                    bottom: 0,
                                    height: _fade,
                                    child: IgnorePointer(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              // The background, see-through.
                                              Color(0x00161513),
                                              VistaColors.background,
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                _side,
                                0,
                                _side,
                                bottomGap,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: footer,
                              ),
                            ),
                          ],
                        );
                      }
                      // At least the screen's height, so the Spacer can push the
                      // footer to the bottom; taller content just scrolls.
                      return SingleChildScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.fromLTRB(
                          _side,
                          0,
                          _side,
                          bottomGap,
                        ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: math.max(0, box.maxHeight - bottomGap),
                          ),
                          child: IntrinsicHeight(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ...top,
                                if (footer.isNotEmpty) ...[
                                  const Spacer(),
                                  const SizedBox(height: VistaSpace.section),
                                  ...footer,
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A step's error, in Ember under the field it's about (red means Short and
/// loss, so errors take their own colour); read out by VoiceOver as it
/// appears.
class AuthErrorLine extends StatelessWidget {
  const AuthErrorLine(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: VistaSpace.md),
      child: Semantics(
        liveRegion: true,
        child: Text(
          message,
          style: VistaType.bodyRegular.copyWith(color: VistaColors.ember),
        ),
      ),
    );
  }
}
