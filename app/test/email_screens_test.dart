import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/auth/auth_widgets.dart';
import 'package:vista_colosseum/auth/email_screens.dart';
import 'package:vista_colosseum/auth/email_sign_in.dart';
import 'package:vista_colosseum/main.dart';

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

/// Records each call; [goodCode] signs in, anything else is refused.
class _FakeEmailSignIn implements EmailSignIn {
  final sent = <String>[];
  final tried = <String>[];
  String goodCode = '482913';
  Completer<void>? holdSend;

  @override
  Future<void> sendCode(String email) async {
    sent.add(email);
    await holdSend?.future;
  }

  @override
  Future<void> verify(String email, String code) async {
    tried.add(code);
    if (code != goodCode) {
      throw const EmailSignInException("That code didn't work. Try again.");
    }
  }
}

/// A home screen with the email step pushed over it, as the welcome
/// screen does.
Future<void> _open(
  WidgetTester tester,
  EmailSignIn signIn, {
  Size size = const Size(402, 874),
  double keyboard = 0,
  double top = 0,
  double bottom = 0,
}) async {
  tester.view
    ..physicalSize = size * 3
    ..devicePixelRatio = 3
    ..viewInsets = FakeViewPadding(bottom: keyboard * 3)
    // As on a phone: the home indicator's inset is under the keyboard
    // while it is up.
    ..padding = FakeViewPadding(
      top: top * 3,
      bottom: keyboard > 0 ? 0 : bottom * 3,
    );
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    VistaApp(
      simulationPill: false,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => EmailEntryScreen(signIn: signIn),
                ),
              ),
              child: const Text('home'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('home'));
  await tester.pumpAndSettle();
}

Finder _button(String label) => find.bySemanticsLabel(label);

bool _enabled(WidgetTester tester, String label) =>
    tester
        .widget<AuthButton>(
          find.byWidgetPredicate((w) => w is AuthButton && w.label == label),
        )
        .onTap !=
    null;

void main() {
  setUpAll(_loadFonts);

  test('an address must look like one', () {
    expect(looksLikeEmail('trader@vistamarkets.xyz'), isTrue);
    expect(looksLikeEmail(' a@b.co '), isTrue);
    expect(looksLikeEmail('trader'), isFalse);
    expect(looksLikeEmail('trader@vista'), isFalse);
    expect(looksLikeEmail('tra der@vista.xyz'), isFalse);
  });

  testWidgets('Send code waits for an address, then opens the code step', (
    tester,
  ) async {
    final signIn = _FakeEmailSignIn();
    await _open(tester, signIn);
    expect(find.text("What's your email?"), findsOneWidget);
    expect(_enabled(tester, 'Send code'), isFalse);

    await tester.enterText(find.byType(TextField), 'trader@vista');
    await tester.pump();
    expect(_enabled(tester, 'Send code'), isFalse);

    await tester.enterText(find.byType(TextField), 'trader@vistamarkets.xyz');
    await tester.pump();
    expect(_enabled(tester, 'Send code'), isTrue);
    await tester.tap(_button('Send code'));
    await tester.pumpAndSettle();

    expect(signIn.sent, ['trader@vistamarkets.xyz']);
    expect(find.text('Check your email'), findsOneWidget);
    expect(
      find.textContaining('trader@vistamarkets.xyz', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('Send code spins while the code is on its way', (tester) async {
    final signIn = _FakeEmailSignIn()..holdSend = Completer<void>();
    await _open(tester, signIn);
    await tester.enterText(find.byType(TextField), 'trader@vistamarkets.xyz');
    await tester.pump();
    await tester.tap(_button('Send code'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    signIn.holdSend!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Check your email'), findsOneWidget);
  });

  testWidgets('a build without email sign-in says so', (tester) async {
    await _open(tester, const UnavailableEmailSignIn());
    await tester.enterText(find.byType(TextField), 'trader@vistamarkets.xyz');
    await tester.pump();
    await tester.tap(_button('Send code'));
    await tester.pumpAndSettle();
    expect(find.text('Email sign-in is coming next.'), findsOneWidget);
    expect(find.text('Check your email'), findsNothing);
  });

  Future<void> toCode(WidgetTester tester, _FakeEmailSignIn signIn) async {
    await _open(tester, signIn);
    await tester.enterText(find.byType(TextField), 'trader@vistamarkets.xyz');
    await tester.pump();
    await tester.tap(_button('Send code'));
    await tester.pumpAndSettle();
  }

  testWidgets('the sixth digit signs in and closes the steps', (tester) async {
    final signIn = _FakeEmailSignIn();
    await toCode(tester, signIn);
    await tester.enterText(find.byType(TextField), '4829');
    await tester.pump();
    expect(signIn.tried, isEmpty);
    expect(find.text('4'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '482913');
    await tester.pumpAndSettle();
    expect(signIn.tried, ['482913']);
    expect(find.text('home'), findsOneWidget);
    expect(find.text('Check your email'), findsNothing);
  });

  testWidgets('a wrong code says so and clears the boxes', (tester) async {
    final signIn = _FakeEmailSignIn();
    await toCode(tester, signIn);
    await tester.enterText(find.byType(TextField), '111111');
    await tester.pumpAndSettle();
    expect(find.text("That code didn't work. Try again."), findsOneWidget);
    expect(find.text('1'), findsNothing);
    expect(find.text('Check your email'), findsOneWidget);
  });

  testWidgets('only digits, and no more than six', (tester) async {
    final signIn = _FakeEmailSignIn()..goodCode = 'never';
    await toCode(tester, signIn);
    await tester.enterText(find.byType(TextField), '12a3');
    await tester.pump();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '123');
  });

  testWidgets('a new code can be asked for after 30 seconds', (tester) async {
    final signIn = _FakeEmailSignIn();
    await toCode(tester, signIn);
    expect(find.text('Resend code in 0:30'), findsOneWidget);
    expect(find.textContaining('spam'), findsNothing);
    await tester.pump(const Duration(seconds: 12));
    expect(find.text('Resend code in 0:18'), findsOneWidget);
    await tester.pump(const Duration(seconds: 18));
    expect(find.text('Resend code'), findsOneWidget);
    expect(find.text("Can't find it? Check your spam folder."), findsOneWidget);

    await tester.tap(find.text('Resend code'));
    await tester.pumpAndSettle();
    expect(signIn.sent, hasLength(2));
    expect(find.text('Resend code in 0:30'), findsOneWidget);
  });

  testWidgets('Use a different email goes back to the address', (tester) async {
    await toCode(tester, _FakeEmailSignIn());
    await tester.tap(find.text('Use a different email'));
    await tester.pumpAndSettle();
    expect(find.text("What's your email?"), findsOneWidget);
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('fits the smallest phone with the keyboard up at ${scale}x', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final signIn = _FakeEmailSignIn();
      await _open(tester, signIn, size: const Size(320, 568), keyboard: 260);
      for (final text in [
        "What's your email?",
        "We'll send you a 6-digit code to sign in.",
      ]) {
        final p = tester.renderObject<RenderParagraph>(find.text(text));
        expect(p.didExceedMaxLines, isFalse, reason: text);
      }
      // The field is on screen above the keyboard (260pt on an SE).
      final field = tester.getRect(find.byType(TextField));
      expect(field.bottom, lessThanOrEqualTo(568 - 260));
      await tester.enterText(find.byType(TextField), 'a@b.co');
      await tester.pump();
      // Send code may sit under the keyboard there; return sends too.
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(find.text('Check your email'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Send code sits at the bottom of the screen', (tester) async {
    await _open(tester, _FakeEmailSignIn(), top: 62, bottom: 34);
    final button = tester.getRect(_button('Send code'));
    // Above the Terms line and the home indicator, not mid-screen.
    expect(button.bottom, greaterThan(874 - 34 - 120));
  });

  testWidgets('with the keyboard up Send code rides on it', (tester) async {
    await _open(tester, _FakeEmailSignIn(), top: 62, bottom: 34, keyboard: 336);
    final button = tester.getRect(_button('Send code'));
    expect(button.bottom, lessThanOrEqualTo(874 - 336));
    expect(button.bottom, greaterThan(874 - 336 - 100));
  });

  for (final (size, top, bottom, keyboard) in [
    (const Size(320, 568), 20.0, 0.0, 0.0),
    (const Size(320, 568), 20.0, 0.0, 216.0),
    (const Size(375, 667), 20.0, 0.0, 260.0),
    (const Size(375, 812), 50.0, 34.0, 336.0),
    (const Size(402, 874), 62.0, 34.0, 336.0),
    (const Size(440, 956), 62.0, 34.0, 346.0),
  ]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('both steps fit ${size.width.round()}x${size.height.round()} '
          'keyboard ${keyboard.round()} at ${scale}x', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final signIn = _FakeEmailSignIn();
        await _open(
          tester,
          signIn,
          size: size,
          top: top,
          bottom: bottom,
          keyboard: keyboard,
        );
        expect(tester.takeException(), isNull);
        await tester.enterText(find.byType(TextField), 'a@b.co');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
        // A wrong code adds the error line: still no overflow.
        await tester.enterText(find.byType(TextField), '111111');
        await tester.pumpAndSettle();
        expect(find.text("That code didn't work. Try again."), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('return on an incomplete address says why', (tester) async {
    final signIn = _FakeEmailSignIn();
    await _open(tester, signIn);
    await tester.enterText(find.byType(TextField), 'trader@vista');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(
      find.text('Enter a full email address, like name@example.com.'),
      findsOneWidget,
    );
    expect(signIn.sent, isEmpty);
  });

  testWidgets('the code step has no Verify button and shows checking', (
    tester,
  ) async {
    final hold = Completer<void>();
    final signIn = _HeldVerify(hold.future);
    await _open(tester, signIn);
    await tester.enterText(find.byType(TextField), 'trader@vistamarkets.xyz');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((w) => w is AuthButton), findsNothing);
    await tester.enterText(find.byType(TextField).last, '482913');
    await tester.pump();
    expect(find.text('Checking…'), findsOneWidget);
    hold.complete();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('back waits while a code is being sent', (tester) async {
    final signIn = _FakeEmailSignIn()..holdSend = Completer<void>();
    await _open(tester, signIn);
    await tester.enterText(find.byType(TextField), 'trader@vistamarkets.xyz');
    await tester.pump();
    await tester.tap(_button('Send code'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Back'));
    // The spinner keeps running, so wait out a pop's length, not a settle.
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text("What's your email?"), findsOneWidget);
    signIn.holdSend!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Check your email'), findsOneWidget);
  });
}

/// Sends at once; holds the sign-in until [release] completes.
class _HeldVerify implements EmailSignIn {
  _HeldVerify(this.release);

  final Future<void> release;

  @override
  Future<void> sendCode(String email) async {}

  @override
  Future<void> verify(String email, String code) => release;
}
