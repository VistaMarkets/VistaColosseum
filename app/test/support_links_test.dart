import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/settings/settings_screen.dart';
import 'package:vista_colosseum/features/settings/support_links.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'receipts_test.dart' show pumpApp;

/// Issue #47: no Help row is a dead end. Support's address, a help centre
/// and the deletion page are build settings; a build without them says so
/// or leaves the row out.
void main() {
  setUp(Scenario.reset);

  testWidgets('without its settings, Help and support has no dead ends', (
    tester,
  ) async {
    // This suite runs without --dart-define, so nothing is set.
    expect(SupportLinks.hasEmail, isFalse);
    expect(SupportLinks.web(SupportLinks.helpUrl), isNull);
    await pumpApp(tester, home: const SettingsScreen());
    await tester.ensureVisible(find.text('Help and support'));
    await tester.tap(find.text('Help and support'));
    await tester.pumpAndSettle();
    // No help centre to open: no row for it.
    expect(find.text('Help center'), findsNothing);
    // Both support rows say why they can't be used, and do nothing.
    expect(find.text('Contact support'), findsOneWidget);
    expect(find.text('Report a problem'), findsOneWidget);
    expect(
      find.text('Support email not set up in this build'),
      findsNWidgets(2),
    );
    await tester.tap(find.text('Report a problem'));
    await tester.pumpAndSettle();
    expect(find.textContaining('not in the demo yet'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });

  test('a problem report carries the version and account', () {
    final body = SupportLinks.problemReport(version: '1.2.0 (34)');
    expect(body, contains('What happened:'));
    expect(body, contains('App version: 1.2.0 (34)'));
    expect(body, contains('Account: ${Scenario.activePersona.value.handle}'));
  });

  test('only a real web address counts', () {
    expect(SupportLinks.web(''), isNull);
    expect(SupportLinks.web('vistamarkets.xyz/delete'), isNull);
    expect(
      SupportLinks.web('https://vistamarkets.xyz/delete')?.host,
      'vistamarkets.xyz',
    );
  });
}
