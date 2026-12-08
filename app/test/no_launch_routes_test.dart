import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Issue #33: `MainActivity` is exported, so any app on the phone can launch
/// it, and Flutter turns the launching intent's URI, or its `route` extra,
/// into the initial route. So another app could open Vista on a route of its
/// choosing. Both platforms keep Flutter's deep linking off, and MainActivity
/// ignores the `route` extra. A future link handler gets links through a
/// plugin and checks them in Dart.
///
/// The files are read as text, so comments are stripped first: a flag inside
/// a comment is no flag, and the engine then defaults deep linking to on.
void main() {
  // `flutter test` keeps the caller's working directory. Run from anywhere
  // else, this file would read another package's files and prove nothing.
  setUpAll(() {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains(RegExp(r'^name: vista$', multiLine: true)),
    );
  });

  String xml(String path) =>
      File(path).readAsStringSync().replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');

  test('Android: MainActivity switches Flutter deep linking off', () {
    final manifest = xml('android/app/src/main/AndroidManifest.xml');
    final activity = RegExp(
      r'<activity[^>]*android:name="\.MainActivity"[\s\S]*?</activity>',
    ).firstMatch(manifest)?.group(0);
    expect(activity, isNotNull);
    expect(
      activity,
      matches(
        RegExp(
          r'<meta-data\s+android:name="flutter_deeplinking_enabled"\s+'
          r'android:value="false"\s*/>',
        ),
      ),
    );
    // A second copy, set to true, would win.
    expect('flutter_deeplinking_enabled'.allMatches(manifest), hasLength(1));
  });

  test('Android: MainActivity ignores the route extra', () {
    final source = File(
      'android/app/src/main/kotlin/xyz/vistamarkets/app/'
      'MainActivity.kt',
    ).readAsStringSync().replaceAll(RegExp(r'/\*[\s\S]*?\*/|//[^\n]*'), '');
    expect(
      source,
      matches(
        RegExp(
          r'override\s+fun\s+getInitialRoute\(\)\s*:\s*String\?\s*=\s*null',
        ),
      ),
    );
  });

  test('Android: MainActivity ignores every other launch extra (#57)', () {
    final source = File(
      'android/app/src/main/kotlin/xyz/vistamarkets/app/MainActivity.kt',
    ).readAsStringSync().replaceAll(RegExp(r'/\*[\s\S]*?\*/|//[^\n]*'), '');
    // Each override, with the value it pins regardless of the intent.
    final pinned = {
      // A cached engine or group that isn't there throws on launch.
      'getCachedEngineId': r'\(\)\s*:\s*String\?\s*=\s*null',
      'getCachedEngineGroupId': r'\(\)\s*:\s*String\?\s*=\s*null',
      // An unknown background_mode name throws in valueOf.
      'getBackgroundMode':
          r'\(\)\s*:\s*BackgroundMode\s*=\s*BackgroundMode\.opaque',
      'getDartEntrypointFunctionName': r'\(\)\s*:\s*String\s*=\s*"main"',
      'shouldDestroyEngineWithHost': r'\(\)\s*:\s*Boolean\s*=\s*true',
      // flutter run's switches count only outside release builds.
      'getDartEntrypointArgs':
          r'\(\)\s*:\s*List<String>\?\s*=\s*'
          r'if\s*\(io\.flutter\.BuildConfig\.RELEASE\)\s*null',
    };
    for (final MapEntry(key: name, value: body) in pinned.entries) {
      expect(
        source,
        matches(RegExp('override\\s+fun\\s+$name\\s*$body')),
        reason: name,
      );
    }
    // A FlutterFragmentActivity (for the Face ID prompt) builds its one
    // fragment here: a new engine, never a cached one, at home, deep links
    // off, opaque, and engine switches from extras outside release builds
    // only. That keeps the guards FlutterActivity's own overrides gave.
    expect(source, contains('class MainActivity : FlutterFragmentActivity()'));
    final fragment = RegExp(
      r'override\s+fun\s+createFlutterFragment\(\)[\s\S]*?\n    \}',
    ).firstMatch(source)?.group(0);
    expect(fragment, isNotNull);
    expect(fragment, contains('FlutterFragment.withNewEngine()'));
    expect(fragment, isNot(contains('withCachedEngine')));
    expect(fragment, isNot(contains('withNewEngineInGroup')));
    expect(fragment, contains('.initialRoute("/")'));
    expect(fragment, contains('.handleDeeplinking(false)'));
    expect(fragment, contains('TransparencyMode.opaque'));
    expect(
      fragment,
      matches(
        RegExp(
          r'if\s*\(!io\.flutter\.BuildConfig\.RELEASE\)\s*\{\s*'
          r'builder\.flutterShellArgs\(FlutterShellArgs\.fromIntent\(intent\)\)',
        ),
      ),
    );
    expect(
      'flutterShellArgs'.allMatches(fragment!),
      hasLength(1),
      reason: 'switches only in the non-release branch',
    );
  });

  test('iOS: Info.plist switches Flutter deep linking off', () {
    final plist = xml('ios/Runner/Info.plist');
    final hits = RegExp(r'<key>FlutterDeepLinkingEnabled</key>\s*<false/>')
        .allMatches(plist)
        .toList();
    expect(hits, hasLength(1));
    expect('FlutterDeepLinkingEnabled'.allMatches(plist), hasLength(1));
    // The engine reads only the top-level dict, not one nested inside it.
    final before = plist.substring(0, hits.single.start);
    expect(
      '<dict>'.allMatches(before).length - '</dict>'.allMatches(before).length,
      1,
    );
  });
}
