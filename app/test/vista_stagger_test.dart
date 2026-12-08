import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';

void main() {
  setUp(VistaStagger.reset);

  Widget list() => Directionality(
    textDirection: TextDirection.ltr,
    child: Column(
      children: [
        for (var i = 0; i < 3; i++)
          VistaStagger(
            group: 'test-list',
            index: i,
            child: SizedBox(height: 20, child: Text('row $i')),
          ),
      ],
    ),
  );

  double opacityOf(WidgetTester tester, int i) => tester
      .widget<FadeTransition>(
        find.ancestor(
          of: find.text('row $i'),
          matching: find.byType(FadeTransition),
        ),
      )
      .opacity
      .value;

  testWidgets('a list staggers in once, then shows at once', (tester) async {
    await tester.pumpWidget(list());
    await tester.pump(const Duration(milliseconds: 40));
    // The first row is on its way; the third still waits its turn.
    expect(opacityOf(tester, 0), greaterThan(0));
    expect(opacityOf(tester, 2), 0);
    await tester.pumpAndSettle();
    expect(opacityOf(tester, 2), 1);

    // Shown again (a tab switch, coming back): no entrance.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(list());
    expect(find.byType(FadeTransition), findsNothing);
  });
}
