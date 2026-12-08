// VistaKeyboardDismiss: one keyboard rule for every field in the app
// (docs/MOBILE_INTERACTIONS.md §1).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';

final _a = find.byKey(const ValueKey('a'));
final _b = find.byKey(const ValueKey('b'));
final _button = find.text('Continue');
final _blank = find.byKey(const ValueKey('blank'));

void main() {
  late int taps;

  Future<void> open(WidgetTester t) async {
    taps = 0;
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => VistaKeyboardDismiss(child: child!),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                const TextField(key: ValueKey('a')),
                const TextField(key: ValueKey('b'), maxLines: 4),
                const SizedBox(key: ValueKey('blank'), height: 200),
                TextButton(
                  onPressed: () => taps++,
                  child: const Text('Continue'),
                ),
                const SizedBox(height: 2000),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool focused(WidgetTester t, Finder f) => t
      .widget<EditableText>(
        find.descendant(of: f, matching: find.byType(EditableText)),
      )
      .focusNode
      .hasFocus;

  testWidgets('tapping a field opens the keyboard', (t) async {
    await open(t);
    await t.tap(_a);
    await t.pump();
    expect(focused(t, _a), isTrue);
    expect(t.testTextInput.isVisible, isTrue);
  });

  testWidgets('tapping blank space closes it', (t) async {
    await open(t);
    await t.tap(_a);
    await t.pump();
    await t.tap(_blank);
    await t.pump();
    expect(focused(t, _a), isFalse);
  });

  testWidgets('a button tapped with the keyboard up still gets the tap, and '
      'the keyboard goes', (t) async {
    await open(t);
    await t.tap(_a);
    await t.pump();
    await t.tap(_button);
    await t.pump();
    expect(taps, 1);
    expect(focused(t, _a), isFalse);
  });

  testWidgets('moving to another field keeps the keyboard up', (t) async {
    await open(t);
    await t.tap(_a);
    await t.pump();
    await t.tap(_b);
    await t.pump();
    expect(focused(t, _b), isTrue);
    expect(t.testTextInput.isVisible, isTrue);
  });

  testWidgets('dragging the page closes it', (t) async {
    await open(t);
    await t.tap(_a);
    await t.pump();
    await t.drag(_blank, const Offset(0, -300));
    await t.pump();
    expect(focused(t, _a), isFalse);
  });

  testWidgets('scrolling inside a field does not', (t) async {
    await open(t);
    await t.tap(_b);
    await t.pump();
    await t.enterText(_b, List.filled(20, 'line').join('\n'));
    await t.pump();
    await t.drag(_b, const Offset(0, -40));
    await t.pump();
    expect(focused(t, _b), isTrue);
  });

  testWidgets('Done closes it', (t) async {
    await open(t);
    await t.tap(_a);
    await t.pump();
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    expect(focused(t, _a), isFalse);
  });
}
