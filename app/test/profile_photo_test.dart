import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/account/account_top_bar.dart';
import 'package:vista_colosseum/features/profile/edit_profile_screen.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'receipts_test.dart' show pumpApp;

/// Your photo: picked in Edit profile next to the banner, and shown
/// wherever your face is.
void main() {
  setUp(() {
    Scenario.reset();
    ProfileEdits.reset();
  });
  tearDown(ProfileEdits.reset);

  testWidgets('Edit profile offers a photo, not "uploads come later"', (
    tester,
  ) async {
    await pumpApp(tester, home: const EditProfileScreen());
    expect(find.text('Photo uploads come later'), findsNothing);
    expect(find.bySemanticsLabel('Add photo'), findsOneWidget);
    expect(find.text('Add photo'), findsOneWidget);
    expect(find.bySemanticsLabel('Add banner'), findsOneWidget);
  });

  testWidgets('a picked photo replaces your avatar in the top bar, and '
      'removing it brings the default back', (tester) async {
    final file = File('${Directory.systemTemp.path}/vista_photo_test.png')
      ..writeAsBytesSync(const [
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
      ]);
    addTearDown(() {
      if (file.existsSync()) file.deleteSync();
    });
    await pumpApp(tester, home: const Scaffold(body: AccountTopBar()));
    Finder photo() => find.descendant(
      of: find.byType(OwnAvatar),
      matching: find.byType(Image),
    );
    expect(photo(), findsNothing);
    expect(
      find.descendant(
        of: find.byType(OwnAvatar),
        matching: find.byType(VistaIcon),
      ),
      findsOneWidget,
    );

    ProfileEdits.photo.value = file.path;
    await tester.pump();
    expect(photo(), findsOneWidget);

    ProfileEdits.photo.value = null;
    await tester.pump();
    expect(photo(), findsNothing);
  });
}
