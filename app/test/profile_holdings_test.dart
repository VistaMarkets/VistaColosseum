import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/profile/profile_screen.dart';
import 'package:vista_colosseum/features/profile/trader_profile.dart';

import 'trader_record_test.dart' show pumpApp;

void main() {
  final holding = find.textContaining('Holding now', skipOffstage: false);
  final seeAll = find.textContaining('See all', skipOffstage: false);

  Future<void> openTab(WidgetTester tester, String label) async {
    final tab = find.text(label, skipOffstage: false).first;
    await tester.ensureVisible(tab);
    await tester.tap(tab);
    await tester.pumpAndSettle();
  }

  testWidgets("a trader's holdings stay as the tabs change", (tester) async {
    await pumpApp(tester, home: const ProfileScreen(handle: 'lunaq'));
    expect(holding, findsOneWidget);
    for (final label in ['Calls', 'Record', 'Trades']) {
      await openTab(tester, label);
      expect(holding, findsOneWidget, reason: 'on $label');
    }
  });

  testWidgets('Holding now is the whole portfolio: every position and the '
      'cash, with no See all and no Portfolio tab', (tester) async {
    // It replaced a three-row preview whose See all opened a Portfolio
    // tab (owner, 2026-12-01).
    final p = TraderProfile.of('lunaq');
    await pumpApp(tester, home: const ProfileScreen(handle: 'lunaq'));
    await openTab(tester, 'Calls');
    expect(find.text('Holding now  ${p.holdings.length}'), findsOneWidget);
    expect(holding, findsOneWidget);
    expect(
      find.bySemanticsLabel('Cash, ${p.cashPct} of the portfolio'),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.ancestor(of: holding, matching: find.byType(Column)).first,
        matching: seeAll,
      ),
      findsNothing,
    );
    expect(find.text('Portfolio', skipOffstage: false), findsNothing);
  });
}
