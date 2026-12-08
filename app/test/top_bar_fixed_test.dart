import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/account/account_top_bar.dart';
import 'package:vista_colosseum/main.dart';

/// The bar at the top of each tab stays put while the page scrolls under
/// it: the account bar on Home, People and Account, the search bar on
/// Explore.
void main() {
  for (final (tab, bar) in [
    ('Home', find.byType(AccountTopBar)),
    ('Explore', find.text('Search assets and traders')),
    ('People', find.byType(AccountTopBar)),
    ('Account', find.byType(AccountTopBar)),
  ]) {
    testWidgets('$tab keeps its top bar fixed while it scrolls', (t) async {
      t.view
        ..physicalSize = const Size(402, 874) * 3
        ..devicePixelRatio = 3
        ..padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
      addTearDown(t.view.reset);
      await t.pumpWidget(const VistaApp(simulationPill: false));
      await t.pumpAndSettle();
      await t.tap(find.bySemanticsLabel(tab).first);
      await t.pumpAndSettle();
      // The bar's left edge (the avatar, or the search field's start): its
      // middle can be empty space.
      final top = bar.hitTestable(at: const Alignment(-0.9, 0));
      expect(top, findsOneWidget, reason: tab);
      final before = t.getRect(top);
      // Drag the page well past the bar.
      await t.dragFrom(const Offset(200, 600), const Offset(0, -400));
      await t.pumpAndSettle();
      expect(top, findsOneWidget, reason: tab);
      expect(t.getRect(top), before, reason: tab);
    });
  }
}
