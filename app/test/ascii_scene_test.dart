// VistaAsciiScene plays Figma's eight-frame loop: hold 160 ms, dissolve
// 120 ms, frame 8 back to frame 1.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';

const _ms = Duration(milliseconds: 1);

void main() {
  test('Figma timing: hold, then the next dissolves in', () {
    expect(VistaAsciiScene.frameAt(Duration.zero, 8), (0, 0.0));
    expect(VistaAsciiScene.frameAt(_ms * 160, 8), (0, 0.0));
    expect(VistaAsciiScene.frameAt(_ms * 220, 8), (0, 0.5));
    expect(VistaAsciiScene.frameAt(_ms * 280, 8), (1, 0.0));
  });

  test('frame 8 dissolves back into frame 1, every 2.24 s', () {
    final (last, _) = VistaAsciiScene.frameAt(_ms * (7 * 280 + 10), 8);
    expect(last, 7);
    expect(VistaAsciiScene.frameAt(_ms * 2240, 8), (0, 0.0));
    expect(VistaAsciiScene.frameAt(_ms * (2240 + 300), 8).$1, 1);
  });

  group('on screen', () {
    setUp(() => VistaAsciiScene.animate = true);
    tearDown(() => VistaAsciiScene.animate = false);

    Future<void> show(WidgetTester t, {bool reduceMotion = false}) =>
        t.pumpWidget(
          MediaQuery(
            data: MediaQueryData(disableAnimations: reduceMotion),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SizedBox(
                width: 402,
                height: 440,
                child: VistaAsciiScene(VistaAssets.welcomeAscii, fade: 40),
              ),
            ),
          ),
        );

    String shown(WidgetTester t) =>
        ((t.widgetList<Image>(find.byType(Image)).first.image) as AssetImage)
            .assetName;

    testWidgets('steps through the frames', (t) async {
      await show(t);
      expect(shown(t), VistaAssets.welcomeAscii[0]);
      await t.pump(_ms * 300);
      expect(shown(t), VistaAssets.welcomeAscii[1]);
      // Mid-dissolve: both frames, the next one partly in.
      await t.pump(_ms * 200);
      expect(find.byType(Image), findsNWidgets(2));
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('holds the first frame still for reduced motion', (t) async {
      await show(t, reduceMotion: true);
      await t.pump(_ms * 1000);
      expect(shown(t), VistaAssets.welcomeAscii[0]);
      expect(t.hasRunningAnimations, isFalse);
    });
  });
}
