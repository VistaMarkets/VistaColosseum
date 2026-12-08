import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/people/follow_state.dart';
import 'package:vista_colosseum/features/profile/profile_screen.dart';
import 'package:vista_colosseum/features/settings/settings_state.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'receipts_test.dart' show pumpApp;

/// A bell beside Following on someone's profile: their calls notify you.
Future<void> _loadFonts() async {
  for (final family in ['OpenRunde', 'OpenRundeTabular']) {
    final loader = FontLoader(family);
    for (final w in ['Regular', 'Medium', 'Semibold', 'Bold']) {
      final bytes = File('assets/fonts/$family-$w.otf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

void main() {
  setUpAll(_loadFonts);
  setUp(() {
    Scenario.reset();
    SettingsState.reset();
  });
  tearDown(SettingsState.reset);

  Finder bell(String handle) =>
      find.bySemanticsLabel('Notifications from $handle');

  testWidgets('no bell until you follow; then it sits beside Following', (
    tester,
  ) async {
    await pumpApp(tester, home: const ProfileScreen(handle: 'Orion'));
    expect(FollowState.isFollowing('Orion'), isFalse);
    expect(bell('Orion'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Follow'));
    await tester.pumpAndSettle();
    expect(bell('Orion'), findsOneWidget);
    final b = tester.getRect(bell('Orion'));
    final pill = tester.getRect(find.bySemanticsLabel('Following'));
    expect(b.right, lessThanOrEqualTo(pill.left + 1));
    expect(b.center.dy, closeTo(pill.center.dy, 2));
  });

  testWidgets('the bell turns their calls on and off, the same switch as '
      'Settings', (tester) async {
    FollowState.toggle('Orion');
    await pumpApp(tester, home: const ProfileScreen(handle: 'Orion'));
    expect(SettingsState.notifiesFrom('Orion'), isFalse);
    await tester.tap(bell('Orion'));
    await tester.pumpAndSettle();
    expect(SettingsState.notifiesFrom('Orion'), isTrue);
    expect(
      find.text("You'll be notified when Orion makes a call"),
      findsOneWidget,
    );
    await tester.tap(bell('Orion'));
    await tester.pumpAndSettle();
    expect(SettingsState.notifiesFrom('Orion'), isFalse);
  });

  testWidgets('unfollowing quiets them and hides the bell', (tester) async {
    FollowState.toggle('Orion');
    SettingsState.setNotifyFrom('Orion', true);
    await pumpApp(tester, home: const ProfileScreen(handle: 'Orion'));
    await tester.tap(find.bySemanticsLabel('Following'));
    await tester.pumpAndSettle();
    expect(FollowState.isFollowing('Orion'), isFalse);
    expect(SettingsState.notifiesFrom('Orion'), isFalse);
    expect(bell('Orion'), findsNothing);
  });

  testWidgets('private profiles have it too', (tester) async {
    FollowState.toggle('nara');
    await pumpApp(tester, home: const ProfileScreen(handle: 'nara'));
    expect(bell('nara'), findsOneWidget);
  });
}
