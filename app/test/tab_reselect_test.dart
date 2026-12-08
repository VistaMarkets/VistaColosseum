import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_screen.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

/// Tapping the bottom tab that is already open goes back to its top
/// (docs/MOBILE_INTERACTIONS.md, re-tap to top).
void main() {
  setUp(Scenario.reset);

  testWidgets('re-tapping Account scrolls it back to the top', (tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Account').first);
    await tester.pumpAndSettle();

    final list = find
        .descendant(
          of: find.byType(PortfolioScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    double offset() => tester.state<ScrollableState>(list).position.pixels;
    await tester.drag(list, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(offset(), greaterThan(0));

    await tester.tap(find.bySemanticsLabel('Account').first);
    await tester.pumpAndSettle();
    expect(offset(), 0);
  });

  testWidgets('tapping a different tab only switches to it', (tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Account').first);
    await tester.pumpAndSettle();
    expect(find.byType(PortfolioScreen), findsOneWidget);
  });
}
