import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/main.dart';

/// The row's spark chart goes before its name does: on a narrow phone at
/// large text the name read "Et…" and the side "LON…" beside a full chart.
void main() {
  Future<void> pumpRow(WidgetTester tester, double width, double scale) async {
    tester.view
      ..physicalSize = Size(width, 400) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: Size(width, 400),
          textScaler: TextScaler.linear(scale),
        ),
        child: VistaApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(VistaSpace.gutter),
              child: VistaListRow(
                leading: VistaListRow.initial('E'),
                title: 'Ethereum',
                tag: 'LONG 5x',
                tagColor: VistaColors.long,
                value: r'+$90',
                change: '+11.3%',
                valueColor: VistaColors.long,
                chart: const ColoredBox(
                  key: Key('spark'),
                  color: VistaColors.long,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a full-size phone keeps the chart', (tester) async {
    await pumpRow(tester, 402, 1);
    expect(find.byKey(const Key('spark')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('320 wide at 1.3x drops the chart so the name has the room', (
    tester,
  ) async {
    await pumpRow(tester, 320, 1.3);
    expect(find.byKey(const Key('spark')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
