import '../app_config.dart';

/// Which sign-in the build runs.
enum SessionKind {
  /// The demo: no sign-in, no gate.
  none,

  /// The dev build's simulator flow: every sign-in a new user, mock data.
  preview,

  /// A developer's pasted Gateway token.
  devToken,

  /// A real Privy session.
  privy,
}

/// Picks the session from build-time config. Both Privy IDs win over
/// everything else, a stray dev token included; with neither, the existing
/// dev-token and preview paths run. One ID alone never reaches here:
/// [AppConfig.releaseProblem] stops the build first.
SessionKind chooseSession({
  required AppEnv env,
  required bool hasPrivyAppId,
  required bool hasPrivyClientId,
  required bool hasDevToken,
  required bool devTools,
}) {
  if (env == AppEnv.demo) return SessionKind.none;
  if (hasPrivyAppId && hasPrivyClientId) return SessionKind.privy;
  if (devTools && !hasDevToken) return SessionKind.preview;
  return SessionKind.devToken;
}
