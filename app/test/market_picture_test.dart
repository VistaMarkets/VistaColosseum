import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/app_shell.dart';
import 'package:vista_colosseum/features/profile/edit_profile_screen.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

/// Make a market: the market's picture is your profile photo, and the
/// camera badge lets you pick another or go back to it.
void main() {
  setUp(() {
    Scenario.reset();
    ProfileEdits.reset();
    AppShell.tab.value = 0;
  });
  tearDown(ProfileEdits.reset);

  Future<void> openCreate(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Make a market'));
    await tester.pumpAndSettle();
  }

  File photo(String name) => File(
    '${Directory.systemTemp.path}/vista_$name.png',
  )..writeAsBytesSync(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);

  Finder pictureFile(String path) => find.byWidgetPredicate(
    (w) =>
        w is Image &&
        w.image is FileImage &&
        (w.image as FileImage).file.path == path,
  );

  Finder labelled(String label) => find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == label,
  );

  testWidgets('no + to add an image: a camera badge to change the picture', (
    tester,
  ) async {
    await openCreate(tester);
    expect(labelled('Change market image'), findsNothing);
    expect(labelled('Change market picture'), findsOneWidget);
    expect(find.textContaining('not in the demo yet'), findsNothing);
  });

  testWidgets('the picture is your profile photo', (tester) async {
    final mine = photo('profile');
    addTearDown(mine.deleteSync);
    ProfileEdits.photo.value = mine.path;
    await openCreate(tester);
    expect(pictureFile(mine.path), findsWidgets);
  });

  testWidgets('the badge offers a photo of your own, then your profile photo '
      'back', (tester) async {
    final mine = photo('profile2');
    final other = photo('market');
    addTearDown(mine.deleteSync);
    addTearDown(other.deleteSync);
    ProfileEdits.photo.value = mine.path;
    await openCreate(tester);

    await tester.tap(labelled('Change market picture'));
    await tester.pumpAndSettle();
    expect(find.text('Market picture'), findsOneWidget);
    expect(find.text('It starts as your profile photo.'), findsNothing);
    expect(find.text('Choose a photo'), findsOneWidget);
    // Nothing else picked yet: no way "back".
    expect(find.text('Use my profile photo'), findsNothing);
    await tester.tapAt(const Offset(200, 100));
    await tester.pumpAndSettle();

    // A market photo picked (the phone's picker sets this).
    ProfileEdits.marketPhoto.value = other.path;
    await tester.pumpAndSettle();
    expect(pictureFile(other.path), findsWidgets);
    expect(pictureFile(mine.path), findsNothing);

    await tester.tap(labelled('Change market picture'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use my profile photo'));
    await tester.pumpAndSettle();
    expect(ProfileEdits.marketPhoto.value, isNull);
    expect(pictureFile(mine.path), findsWidgets);
  });
}
