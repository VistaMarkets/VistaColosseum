import 'package:flutter/foundation.dart';

/// Which build this is, chosen at build time with
/// `--dart-define-from-file=config/env/<env>.json`:
///
/// - [demo]: the simulated demo, no sign-in, no backend (the default, and
///   what `flutter run` gives with no file). For TestFlight and showing.
/// - [dev]: sign-in and a developer's Gateway, debug tools allowed.
/// - [staging]: the staging Gateway, release-like.
/// - [prod]: the store build. Never runs the demo.
enum AppEnv { demo, dev, staging, prod }

/// The build's environment and the IDs it signs in and connects with. All
/// values are public identifiers (Privy app and client IDs ship inside every
/// app); secrets never go here.
abstract final class AppConfig {
  static const _env = String.fromEnvironment('ENV', defaultValue: 'demo');

  /// Privy's app and client IDs for this environment (Privy dashboard).
  static const privyAppId = String.fromEnvironment('PRIVY_APP_ID');
  static const privyClientId = String.fromEnvironment('PRIVY_CLIENT_ID');

  static AppEnv get env => AppEnv.values.firstWhere(
    (e) => e.name == _env,
    orElse: () => throw StateError('Unknown ENV "$_env"'),
  );

  /// Every build but the demo signs in and talks to a Gateway.
  static bool get signInRequired => env != AppEnv.demo;

  /// Why this build must not start, or null. In any mode, one Privy ID
  /// without the other is a startup error (a half-set config would silently
  /// fall back to the dev-token session). A store build (release mode) must
  /// be [AppEnv.prod] or [AppEnv.staging], have a Gateway on https, carry no
  /// developer token, and have both Privy IDs.
  static String? releaseProblem({
    required bool releaseMode,
    required String gatewayUrl,
    required bool hasDevToken,
    required bool hasPrivyAppId,
    required bool hasPrivyClientId,
    AppEnv? env,
  }) {
    final e = env ?? AppConfig.env;
    if (e == AppEnv.demo) return null;
    if (hasPrivyAppId != hasPrivyClientId) {
      return 'PRIVY_APP_ID and PRIVY_CLIENT_ID go together; one is set';
    }
    if (!releaseMode || e == AppEnv.dev) return null;
    if (gatewayUrl.isEmpty || !gatewayUrl.startsWith('https://')) {
      return '${e.name} needs GATEWAY_URL on https';
    }
    if (hasDevToken) return '${e.name} must not carry GATEWAY_TOKEN';
    if (!hasPrivyAppId) {
      return '${e.name} needs PRIVY_APP_ID and PRIVY_CLIENT_ID';
    }
    return null;
  }

  /// Whether to show developer-only affordances (the dev-token sign-in).
  static bool get devTools => !kReleaseMode && env == AppEnv.dev;
}
