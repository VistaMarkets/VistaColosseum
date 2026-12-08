import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/auth/build_your_feed.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/people/follow_state.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

Future<void> _loadFonts() async {
  // The text face and its fixed-width-digit twin for numbers.
  for (final family in ['OpenRunde', 'OpenRundeTabular']) {
    final loader = FontLoader(family);
    for (final w in ['Regular', 'Medium', 'Semibold', 'Bold']) {
      final bytes = File('assets/fonts/$family-$w.otf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

Future<void> _open(
  WidgetTester tester, {
  Size size = const Size(402, 874),
}) async {
  tester.view
    ..physicalSize = size * 3
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    const VistaApp(simulationPill: false, home: BuildYourFeedScreen()),
  );
  await tester.pumpAndSettle();
}

bool _continueOn(WidgetTester tester) =>
    tester
        .widget<Semantics>(
          find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.label == 'Continue',
          ),
        )
        .properties
        .enabled ??
    false;

Future<void> _pick(WidgetTester tester, String symbol) async {
  await tester.tap(find.bySemanticsLabel('Follow $symbol'));
  await tester.pump();
}

void main() {
  setUpAll(_loadFonts);
  tearDown(() {
    Scenario.reset();
    OnboardingProgress.reset();
  });

  testWidgets('Continue waits for three markets, counting down', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text('Build your feed'), findsOneWidget);
    expect(find.text('2 of 4'), findsOneWidget);
    expect(find.text('Pick at least 3'), findsOneWidget);
    expect(find.text('Pick 3 markets to continue'), findsOneWidget);
    expect(_continueOn(tester), isFalse);

    await _pick(tester, 'BTC');
    expect(find.text('Pick 2 more to continue'), findsOneWidget);
    await _pick(tester, 'SOL');
    await _pick(tester, 'ETH');
    expect(find.text('3 picked'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^3 markets')), findsOneWidget);
    expect(_continueOn(tester), isTrue);

    await _pick(tester, 'ETH');
    expect(_continueOn(tester), isFalse);
  });

  testWidgets('a new user starts with nothing picked or followed', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text('Following'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.toggled == true,
      ),
      findsNothing,
    );
  });

  testWidgets('followed traders count, and become the follow list', (
    tester,
  ) async {
    await _open(tester);
    final target = BuildYourFeedScreen.demoTraders.first.handle;
    for (final s in ['BTC', 'ETH', 'SOL']) {
      await _pick(tester, s);
    }
    final follow = find.descendant(
      of: find.widgetWithText(VistaPersonRow, target),
      matching: find.byType(VistaFollowButton),
    );
    await tester.ensureVisible(follow);
    await tester.tap(follow);
    await tester.pump();
    expect(find.text('3 markets and 1 trader'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Continue'));
    await tester.pumpAndSettle();
    expect(FollowState.following.value, {target});
  });

  testWidgets('Continue saves the markets as favourites and moves on', (
    tester,
  ) async {
    await _open(tester);
    for (final s in ['SOL', 'AVAX', 'BTC']) {
      await _pick(tester, s);
    }
    await tester.tap(find.bySemanticsLabel('Continue'));
    await tester.pumpAndSettle();
    expect(OnboardingProgress.feedBuilt.value, isTrue);
    // In the list's order, not the order tapped.
    expect(Scenario.favoriteAssets.value.toSet(), {'SOL', 'AVAX', 'BTC'});
  });

  testWidgets('without suggestions the traders section is left out', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const VistaApp(
        simulationPill: false,
        home: BuildYourFeedScreen(suggestedTraders: []),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Traders'), findsNothing);
  });

  for (final (size, scale) in [
    (const Size(320, 568), 1.3),
    (const Size(375, 667), 1.0),
    (const Size(440, 956), 1.3),
  ]) {
    testWidgets('fits ${size.width.round()}x${size.height.round()} at '
        '${scale}x with Continue on screen', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _open(tester, size: size);
      expect(tester.takeException(), isNull);
      final button = tester.getRect(find.bySemanticsLabel('Continue'));
      expect(button.bottom, lessThanOrEqualTo(size.height));
      expect(button.top, greaterThan(size.height / 2));
    });
  }
}
