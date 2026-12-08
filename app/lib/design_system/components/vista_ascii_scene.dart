import 'dart:async';

import 'package:flutter/widgets.dart';

import '../tokens/vista_colors.dart';

/// One of the redesign's ASCII scenes (DESIGN_LANGUAGE §2b), playing its
/// Figma loop and fading into the page at its foot so it has no edge.
///
/// Each scene is a Figma component set of eight frames (`Welcome / Sunrise
/// · ASCII loop`, `Email / Sun + palms + dune · ASCII loop`), prototyped as
/// After delay 160 ms → Dissolve 120 ms linear, frame 8 back to frame 1.
/// This plays the same: each frame holds [hold], then the next dissolves in
/// over it for [dissolve], for a 2.24 s loop. The frames are images exported
/// from Figma at 3x: at 5pt, live text would be thousands of glyphs and
/// would not survive the user's text size.
///
/// Reduced motion shows the first frame, still. So do widget tests
/// ([animate] is off in `test/flutter_test_config.dart`), since a loop never
/// lets a test settle.
///
/// Pictures only: hidden from screen readers and from taps. Welcome and the
/// email steps use it.
class VistaAsciiScene extends StatefulWidget {
  const VistaAsciiScene(
    this.frames, {
    super.key,
    this.fit = BoxFit.cover,
    this.fade = 0,
    this.fadeTo = VistaColors.background,
  }) : assert(frames.length > 0);

  /// The loop's frames, in order (`VistaAssets.welcomeAscii`). One frame is
  /// a still scene.
  final List<String> frames;
  final BoxFit fit;

  /// Height of the fade at the foot, in logical pixels. 0 for none.
  final double fade;

  /// What it fades into: the page, or a card's surface.
  final Color fadeTo;

  /// Figma's prototype timing.
  static const hold = Duration(milliseconds: 160);
  static const dissolve = Duration(milliseconds: 120);

  /// Off in widget tests, so screens that show a scene settle.
  static bool animate = true;

  /// Which frame shows and how far the next has dissolved in, at [elapsed]
  /// into the loop: (frame, next's opacity 0..1).
  static (int, double) frameAt(Duration elapsed, int count) {
    final step = (hold + dissolve).inMicroseconds;
    final us = elapsed.inMicroseconds % (step * count);
    final frame = us ~/ step;
    final into = us % step - hold.inMicroseconds;
    return (frame, into <= 0 ? 0.0 : into / dissolve.inMicroseconds);
  }

  @override
  State<VistaAsciiScene> createState() => _VistaAsciiSceneState();
}

class _VistaAsciiSceneState extends State<VistaAsciiScene>
    with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(vsync: this);
  bool _precached = false;

  Duration get _period =>
      (VistaAsciiScene.hold + VistaAsciiScene.dissolve) * widget.frames.length;

  bool get _moving =>
      VistaAsciiScene.animate &&
      widget.frames.length > 1 &&
      !MediaQuery.disableAnimationsOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_moving && !_precached) {
      // Decode every frame up front, so the first loop doesn't flash.
      _precached = true;
      for (final f in widget.frames) {
        unawaited(precacheImage(AssetImage(f), context));
      }
    }
    _sync();
  }

  @override
  void didUpdateWidget(VistaAsciiScene old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (_moving) {
      _loop.duration = _period;
      if (!_loop.isAnimating) _loop.repeat();
    } else if (_loop.isAnimating) {
      _loop.stop();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  Widget _image(String asset) => Image.asset(
    asset,
    fit: widget.fit,
    gaplessPlayback: true,
    filterQuality: FilterQuality.medium,
  );

  @override
  Widget build(BuildContext context) {
    final frames = widget.frames;
    final Widget scene = !_moving
        ? _image(frames.first)
        : AnimatedBuilder(
            animation: _loop,
            builder: (context, _) {
              final (i, next) = VistaAsciiScene.frameAt(
                _period * _loop.value,
                frames.length,
              );
              return Stack(
                fit: StackFit.expand,
                children: [
                  _image(frames[i]),
                  if (next > 0)
                    Opacity(
                      opacity: next,
                      child: _image(frames[(i + 1) % frames.length]),
                    ),
                ],
              );
            },
          );
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Stack(
          fit: StackFit.expand,
          children: [
            scene,
            if (widget.fade > 0)
              Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  height: widget.fade,
                  width: double.infinity,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          widget.fadeTo.withValues(alpha: 0),
                          widget.fadeTo,
                        ],
                      ),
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

/// A card's ASCII art fading in from its left, so the card's words sit on
/// the plain surface and never on glyphs. The Figma scenes sit at a card's
/// right, but at phone widths they reach under the title (Make a market,
/// Invite friends, Caller of the week); the art is unchanged, only its
/// left part is faded out. The art is hidden up to [start] of its width
/// (where the words are) and reaches full strength at [full].
class VistaSceneFade extends StatelessWidget {
  const VistaSceneFade({
    super.key,
    required this.child,
    this.start = 0.15,
    this.full = 0.55,
  }) : assert(start < full);

  final Widget child;
  final double start;
  final double full;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (bounds) => LinearGradient(
      colors: const [Color(0x00FFFFFF), Color(0x00FFFFFF), Color(0xFFFFFFFF)],
      stops: [0, start, full],
    ).createShader(bounds),
    child: child,
  );
}
