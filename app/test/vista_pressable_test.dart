import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';

void main() {
  final haptics = <String?>[];

  setUp(() {
    haptics.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add(call.arguments as String?);
          }
          return null;
        });
  });

  Future<void> tapWith(WidgetTester tester, VistaFeel feel, {bool on = true}) =>
      tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: VistaPressable(
              feel: feel,
              onTap: on ? () {} : null,
              child: const SizedBox(width: 80, height: 44),
            ),
          ),
        ),
      );

  testWidgets('the haptic rule: rows quiet, choices tick, actions tap', (
    tester,
  ) async {
    await tapWith(tester, VistaFeel.quiet);
    await tester.tap(find.byType(VistaPressable));
    expect(haptics, isEmpty);

    await tapWith(tester, VistaFeel.select);
    await tester.tap(find.byType(VistaPressable));
    expect(haptics, ['HapticFeedbackType.selectionClick']);

    haptics.clear();
    await tapWith(tester, VistaFeel.action);
    await tester.tap(find.byType(VistaPressable));
    expect(haptics, ['HapticFeedbackType.lightImpact']);
  });

  testWidgets('a disabled press neither moves nor buzzes', (tester) async {
    await tapWith(tester, VistaFeel.action, on: false);
    await tester.tap(find.byType(VistaPressable));
    expect(haptics, isEmpty);
  });

  testWidgets('a main action presses to 96% and darkens while held', (
    tester,
  ) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: VistaPressable(
            heavy: true,
            onTap: () {},
            child: const ColoredBox(
              color: Color(0xFFF5F3FF),
              child: SizedBox(width: 80, height: 44),
            ),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(VistaPressable)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale,
      0.96,
    );
    expect(find.byType(ColorFiltered), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    expect(find.byType(ColorFiltered), findsNothing);
  });
}
