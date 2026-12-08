import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../design_system/design_system.dart';
import 'auth_widgets.dart';

/// The first screen of every signed-in build (as-built Figma 250:3227,
/// "startup page"): the ASCII sunrise, the Vista mark with "Vista Markets",
/// and Continue with Apple, Google or email. One step for new and returning users alike: sign-in
/// creates the account if there isn't one, and the gate sends new users to
/// onboarding.
///
/// The Apple button is Paper with a charcoal mark (Apple's HIG allows black,
/// white or white outline; Paper reads as white), and the Terms and Privacy
/// line under the buttons is one the Terms rely on.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    super.key,
    required this.onApple,
    required this.onGoogle,
    required this.onEmail,
  });

  /// Each starts sign-in. While one runs its button spins and the others
  /// are disabled, so a second tap can't start a second sign-in.
  final Future<void> Function() onApple;
  final Future<void> Function() onGoogle;
  final Future<void> Function() onEmail;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  /// The design's frame: 402 wide, the 440pt ASCII scene starting under the
  /// 62pt status bar, the wordmark at 525.
  static const _designWidth = 402.0;
  static const _artTop = 62.0;
  static const _artHeight = 440.0;
  static const _titleTop = 525.0;

  /// The scene's bottom fades into the page over this much of the frame
  /// (the frame's 118pt fade rectangle), so the wordmark sits on charcoal.
  static const _fade = 118.0;

  /// One line of the wordmark. It never wraps: it scales down to fit.
  static const _titleLine = 44.0;

  /// The buttons and title sit 24pt in from each side (354 of 402).
  static const _side = 24.0;

  /// Three 48pt buttons, 24pt apart as designed, or 12pt on a phone too
  /// short for the illustration at a readable size ([_compactBelow]).
  static const _gap = 24.0;
  static const _compactGap = 12.0;

  /// The illustration scale under which the gaps tighten (an SE at 1x is
  /// about 0.56 with the designed gaps).
  static const _compactBelow = 0.7;

  /// The smallest the illustration goes.
  static const _minScale = 0.5;

  static const _grey = VistaColors.surfaceRaised;

  /// The button whose sign-in is running, if any.
  String? _pending;

  Future<void> _run(String id, Future<void> Function() start) async {
    if (_pending != null) return;
    setState(() => _pending = id);
    try {
      await start();
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  VoidCallback? _tap(String id, Future<void> Function() start) =>
      _pending == null ? () => _run(id, start) : null;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final safeBottom = media.padding.bottom;
    // The Terms line sits just above the home indicator, or 16pt from the
    // edge without one; the buttons sit on it, a little higher than the
    // frame's 83pt so the line fits under them.
    final bottom = safeBottom > 0 ? safeBottom + 8 : 16.0;
    return Scaffold(
      backgroundColor: VistaColors.background,
      body: LayoutBuilder(
        builder: (context, c) {
          // The illustration scales with the width, and shrinks further on
          // short phones so the title always clears the buttons.
          final textScale = MediaQuery.textScalerOf(context).scale(1);
          final titleHeight = _titleLine * textScale;
          final termsHeight =
              AuthTermsLine.lineHeight *
              textScale *
              // Two lines on every phone, up to four at enlarged text on
              // the narrowest.
              (textScale > 1.05 ? 4 : 2);
          // The block under the title: three buttons, two gaps between
          // them, and the gap down to the Terms line (16, or 12 compact).
          double blockFor(double gap) =>
              48 * 3 + gap * 2 + (gap == _gap ? 16 : _compactGap);
          double scaleFor(double gap) {
            final room =
                c.maxHeight - bottom - blockFor(gap) - termsHeight - 32;
            return math.min(
              c.maxWidth / _designWidth,
              (room - titleHeight) / _titleTop,
            );
          }

          final compact = scaleFor(_gap) < _compactBelow;
          final gap = compact ? _compactGap : _gap;
          final scale = math.max(_minScale, scaleFor(gap));
          // The title sits where the frame puts it over the illustration,
          // but rides on the buttons when that would collide with them
          // (the shortest phones at enlarged text), never closer than 16.
          final blockTop = c.maxHeight - bottom - blockFor(gap) - termsHeight;
          final titleGap = math.max(
            16.0,
            blockTop - _titleTop * scale - titleHeight,
          );
          final artW = _designWidth * scale;
          final left = (c.maxWidth - artW) / 2;
          return Stack(
            children: [
              Positioned(
                top: _artTop * scale,
                left: left,
                width: artW,
                height: _artHeight * scale,
                child: VistaAsciiScene(
                  VistaAssets.welcomeAscii,
                  fit: BoxFit.fill,
                  fade: _fade * scale,
                ),
              ),
              Positioned(
                left: _side,
                right: _side,
                bottom: bottom,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      label: 'Vista Markets',
                      excludeSemantics: true,
                      child: SizedBox(
                        height: titleHeight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SvgPicture.asset(
                                VistaAssets.logoMark,
                                width: 43,
                                height: 38,
                              ),
                              const SizedBox(width: VistaSpace.gutter),
                              Text(
                                'Vista Markets',
                                maxLines: 1,
                                style: VistaType.display.copyWith(
                                  color: VistaColors.textPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: titleGap),
                    AuthButton(
                      label: 'Continue with Apple',
                      icon: VistaAssets.socialApple,
                      color: VistaColors.paper,
                      foreground: VistaColors.ink,
                      busy: _pending == 'apple',
                      onTap: _tap('apple', widget.onApple),
                    ),
                    SizedBox(height: gap),
                    AuthButton(
                      label: 'Continue with Google',
                      icon: VistaAssets.socialGoogle,
                      color: _grey,
                      busy: _pending == 'google',
                      onTap: _tap('google', widget.onGoogle),
                    ),
                    SizedBox(height: gap),
                    AuthButton(
                      label: 'Continue with email',
                      color: _grey,
                      busy: _pending == 'email',
                      onTap: _tap('email', widget.onEmail),
                    ),
                    SizedBox(height: compact ? _compactGap : 16),
                    const AuthTermsLine(),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
