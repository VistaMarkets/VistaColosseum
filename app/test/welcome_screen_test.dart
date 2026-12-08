import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/auth/welcome_screen.dart';

import 'trader_record_test.dart' show pumpApp;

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

void main() {
  setUpAll(_loadFonts);

  testWidgets('the welcome screen offers Apple, Google and email', (
    tester,
  ) async {
    final tapped = <String>[];
    await pumpApp(
      tester,
      home: WelcomeScreen(
        onApple: () async => tapped.add('apple'),
        onGoogle: () async => tapped.add('google'),
        onEmail: () async => tapped.add('email'),
      ),
    );
    expect(find.text('Vista Markets'), findsOneWidget);
    // Full width less the 24pt sides, whatever the label's length.
    for (final label in ['Continue with Apple', 'Continue with email']) {
      expect(tester.getSize(find.bySemanticsLabel(label)).width, 402 - 48);
    }
    for (final label in [
      'Continue with Apple',
      'Continue with Google',
      'Continue with email',
    ]) {
      await tester.tap(find.bySemanticsLabel(label));
      await tester.pump();
    }
    expect(tapped, ['apple', 'google', 'email']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('at 1.3x text on the smallest phone nothing is cut off', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(
      tester,
      size: const Size(320, 568),
      home: WelcomeScreen(
        onApple: () async {},
        onGoogle: () async {},
        onEmail: () async {},
      ),
    );
    const labels = [
      'Continue with Apple',
      'Continue with Google',
      'Continue with email',
    ];
    for (final label in [...labels, 'Vista Markets']) {
      final p = tester.renderObject<RenderParagraph>(find.text(label));
      expect(p.didExceedMaxLines, isFalse, reason: label);
    }
    // The three labels render at one size: none shrinks more than another.
    final heights = {
      for (final l in labels) tester.getRect(find.text(l)).height.round(),
    };
    expect(heights, hasLength(1), reason: '$heights');
    final title = tester.getBottomLeft(find.text('Vista Markets'));
    final apple = tester.getTopLeft(
      find.bySemanticsLabel('Continue with Apple'),
    );
    expect(title.dy, lessThan(apple.dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a short phone the title still clears the buttons', (
    tester,
  ) async {
    await pumpApp(
      tester,
      size: const Size(320, 568),
      home: WelcomeScreen(
        onApple: () async {},
        onGoogle: () async {},
        onEmail: () async {},
      ),
    );
    final title = tester.getBottomLeft(find.text('Vista Markets'));
    final apple = tester.getTopLeft(
      find.bySemanticsLabel('Continue with Apple'),
    );
    expect(title.dy, lessThan(apple.dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('while one sign-in runs it spins and the others are off', (
    tester,
  ) async {
    final apple = Completer<void>();
    var google = 0;
    await pumpApp(
      tester,
      home: WelcomeScreen(
        onApple: () => apple.future,
        onGoogle: () async => google++,
        onEmail: () async {},
      ),
    );
    await tester.tap(find.bySemanticsLabel('Continue with Apple'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Continue with Google'));
    await tester.pump();
    expect(google, 0);

    apple.complete();
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(find.bySemanticsLabel('Continue with Google'));
    await tester.pump();
    expect(google, 1);
  });

  testWidgets('the Terms line sits on screen under the buttons', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(
      tester,
      size: const Size(320, 568),
      home: WelcomeScreen(
        onApple: () async {},
        onGoogle: () async {},
        onEmail: () async {},
      ),
    );
    final terms = find.textContaining('By continuing', findRichText: true);
    expect(terms, findsOneWidget);
    final email = tester.getBottomLeft(
      find.bySemanticsLabel('Continue with email'),
    );
    expect(tester.getTopLeft(terms).dy, greaterThan(email.dy));
    expect(tester.getBottomLeft(terms).dy, lessThanOrEqualTo(568));
    final title = tester.getBottomLeft(find.text('Vista Markets'));
    expect(
      title.dy,
      lessThan(
        tester.getTopLeft(find.bySemanticsLabel('Continue with Apple')).dy,
      ),
    );
  });
}
