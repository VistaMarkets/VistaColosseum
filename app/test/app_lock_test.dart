import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vista_colosseum/core/app_activity.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/security/app_lock.dart';
import 'package:vista_colosseum/features/settings/settings_screen.dart';
import 'package:vista_colosseum/main.dart';

/// The phone's Face ID, played by hand.
class FakeBiometrics implements BiometricPort {
  FakeBiometrics({this.kind = Biometric.faceId, this.pass = true});

  Biometric kind;
  bool pass;
  final asked = <String>[];

  @override
  Future<Biometric> available() async => kind;
  @override
  Future<bool> authenticate(String reason) async {
    asked.add(reason);
    return pass;
  }
}

void main() {
  tearDown(() {
    AppLock.stop();
    AppActivity.foreground.value = true;
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(VistaApp(home: home));
    await tester.pumpAndSettle();
  }

  Future<void> start(WidgetTester tester, BiometricPort port) =>
      tester.runAsync(() => AppLock.start(port: port));

  testWidgets('off by default: the app opens as before', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await start(tester, FakeBiometrics());
    await pump(tester, const Scaffold(body: Text('Home')));
    expect(AppLock.locked.value, isFalse);
    expect(find.text('Vista is locked'), findsNothing);
  });

  testWidgets('on: opens locked, asks for Face ID at once, and passing it '
      'opens the app', (tester) async {
    SharedPreferences.setMockInitialValues({'app_lock.face_id': true});
    final face = FakeBiometrics(pass: false);
    await start(tester, face);
    await pump(tester, const Scaffold(body: Text('Home')));
    expect(find.text('Vista is locked'), findsOneWidget);
    expect(face.asked, ['Unlock Vista']);
    // Covered: the app below can't be tapped or read.
    expect(find.text('Home').hitTestable(), findsNothing);

    face.pass = true;
    await tester.tap(find.text('Unlock with Face ID'));
    await tester.pumpAndSettle();
    expect(find.text('Vista is locked'), findsNothing);
    expect(find.text('Home').hitTestable(), findsOneWidget);
  });

  testWidgets('locks again when the app leaves the screen', (tester) async {
    SharedPreferences.setMockInitialValues({'app_lock.face_id': true});
    final face = FakeBiometrics();
    await start(tester, face);
    await pump(tester, const Scaffold(body: Text('Home')));
    expect(AppLock.locked.value, isFalse); // passed on opening

    AppActivity.foreground.value = false;
    await tester.pump();
    expect(find.text('Vista is locked'), findsOneWidget);
    // Back on screen: asks again, and opens.
    AppActivity.foreground.value = true;
    await tester.pumpAndSettle();
    expect(face.asked, hasLength(2));
    expect(find.text('Vista is locked'), findsNothing);
  });

  testWidgets('Settings: Face ID in place of two-factor; turning it on asks '
      'for Face ID first and is kept', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final face = FakeBiometrics(pass: false);
    await start(tester, face);
    await pump(tester, const SettingsScreen());
    await tester.tap(find.text('Security'));
    await tester.pumpAndSettle();
    expect(find.text('Two-factor sign-in'), findsNothing);
    expect(find.text('Face ID'), findsOneWidget);
    expect(find.text('Ask for Face ID when you open Vista'), findsOneWidget);

    Future<void> flip() async {
      await tester.tap(find.bySemanticsLabel('Face ID'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
    }

    // Failing Face ID leaves it off.
    await flip();
    expect(face.asked, ['Turn on Face ID']);
    expect(AppLock.enabled.value, isFalse);

    face.pass = true;
    await flip();
    expect(AppLock.enabled.value, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('app_lock.face_id'), isTrue);

    // Off again, no check needed.
    await flip();
    expect(AppLock.enabled.value, isFalse);
    expect(face.asked, hasLength(2));
  });

  testWidgets('a phone without Face ID: the switch says to set it up, and a '
      'saved on never locks anyone out', (tester) async {
    SharedPreferences.setMockInitialValues({'app_lock.face_id': true});
    await start(tester, FakeBiometrics(kind: Biometric.none));
    expect(AppLock.locked.value, isFalse);
    await pump(tester, const SettingsScreen());
    await tester.tap(find.text('Security'));
    await tester.pumpAndSettle();
    expect(
      find.text("Set up Face ID in your phone's Settings first"),
      findsOneWidget,
    );
    expect(
      tester.widget<VistaSwitch>(find.byType(VistaSwitch).first).value,
      isFalse,
    );
  });

  testWidgets('a fingerprint phone says Fingerprint', (tester) async {
    SharedPreferences.setMockInitialValues({'app_lock.face_id': true});
    await start(
      tester,
      FakeBiometrics(kind: Biometric.fingerprint, pass: false),
    );
    await pump(tester, const Scaffold(body: Text('Home')));
    expect(find.text('Unlock with Fingerprint'), findsOneWidget);
  });
}
