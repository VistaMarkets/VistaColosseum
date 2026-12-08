import 'dart:async';

import 'package:flutter/material.dart';

import '../api/gateway_client.dart';
import '../app_config.dart';
import '../app_shell.dart';
import '../design_system/design_system.dart';
import '../features/account/account_repository.dart';
import '../features/account/account_session.dart';
import '../features/settings/delete_account_sheet.dart';
import 'account_blocked.dart';
import 'add_funds.dart';
import 'auth_epoch.dart';
import 'auth_notice.dart';
import 'auth_session.dart';
import 'before_you_start.dart';
import 'build_your_feed.dart';
import 'email_screens.dart';
import 'email_sign_in.dart';
import 'onboarding_steps.dart';
import 'pick_handle.dart';
import 'privy_session.dart';
import 'preview.dart';
import 'terms_update.dart';
import 'welcome_screen.dart';
import 'youre_in.dart';

/// Account-wide answers from the Gateway, heard on every call
/// ([GatewayClient.onError]) so the gate can react wherever they come from.
abstract final class AccountGate {
  /// `TERMS_STALE`, `ACCOUNT_LOCKED`, `ACCOUNT_DELETED` or `REGION_BLOCKED`
  /// once the Gateway has said so; cleared when the account is read again cleanly.
  static final blocked = ValueNotifier<String?>(null);

  /// How many blocking answers have been heard. A screen that clears
  /// [blocked] after its own call compares this with the count it started
  /// at, so a newer block from another call is not wiped with the old one.
  static int reports = 0;

  /// Called on `401`: the session is no longer valid.
  static VoidCallback? onUnauthorized;

  static const _blocking = {
    'TERMS_STALE',
    'ACCOUNT_LOCKED',
    'ACCOUNT_DELETED',
    'REGION_BLOCKED',
  };

  /// Hook for [GatewayClient.onError].
  static void report(GatewayException e) {
    if (e.status == 401) {
      onUnauthorized?.call();
    } else if (_blocking.contains(e.error)) {
      blocked.value = e.error;
      reports++;
    }
  }

  static void clear() => blocked.value = null;
}

/// Where a signed-in or signed-out user belongs, from the session, the
/// account and the Gateway's account-wide answers. Pure, so every path is
/// testable without widgets. A new account (`ACCOUNT_MISSING`) starts at
/// "Before you start"; an account with no handle is asked for one before the
/// app.
///
/// Sign-up is exactly the Figma onboarding row (`done` 01, and
/// `docs/plans/2026-10-30-sign-in-onboarding.md` § Target flow): Before you
/// start (1 of 4), Build your feed (2), Pick a handle (3), Add funds (4), then
/// "You're in".
/// Nothing else sits between them: the Contact Email and trading-permission
/// pages were cut on 2026-11-19. A returning user with no handle only meets
/// Pick a handle.
enum GateStep {
  starting,
  sessionFailure,
  signIn,
  loading,
  accountError,
  onboarding,
  region,
  terms,
  handle,
  feed,
  addFunds,
  youreIn,
  locked,
  deleted,
  app,
}

GateStep gateStep({
  required AuthState auth,
  required Account? account,
  required GatewayException? problem,
  required String? blocked,

  /// This session created the account (a sign-up, not a returning user), and
  /// which of its pages are already behind it.
  bool newAccount = false,
  bool feedBuilt = false,
  bool fundsDone = false,
  bool welcomed = false,
}) {
  if (auth is AuthStarting) {
    return auth.failure == null ? GateStep.starting : GateStep.sessionFailure;
  }
  if (!auth.isAuthenticated) return GateStep.signIn;
  if (auth.failure != null) return GateStep.sessionFailure;
  if (blocked == 'ACCOUNT_DELETED' || problem?.error == 'ACCOUNT_DELETED') {
    return GateStep.deleted;
  }
  if (blocked == 'ACCOUNT_LOCKED' || problem?.error == 'ACCOUNT_LOCKED') {
    return GateStep.locked;
  }
  // Not offered here: a new user's refused sign-up included. An account the
  // Gateway already calls deleted or locked says that first.
  if (blocked == 'REGION_BLOCKED' &&
      account?.status != 'DELETED' &&
      account?.status != 'LOCKED') {
    return GateStep.region;
  }
  // No account yet: sign-up is onboarding.
  if (problem?.error == 'ACCOUNT_MISSING') {
    return GateStep.onboarding;
  }
  if (account == null) {
    return problem == null ? GateStep.loading : GateStep.accountError;
  }
  if (account.status == 'DELETED') return GateStep.deleted;
  if (account.status == 'LOCKED') return GateStep.locked;
  if (!account.regionAllowed) return GateStep.region;
  final step = account.onboardingStep;
  if (step != null && step != 'COMPLETE') return GateStep.onboarding;
  if (blocked == 'TERMS_STALE' || !account.termsCurrent) return GateStep.terms;
  if (newAccount && !feedBuilt) return GateStep.feed;
  if (account.handle?.isEmpty ?? true) return GateStep.handle;
  if (newAccount && !fundsDone) return GateStep.addFunds;
  if (newAccount && !welcomed) return GateStep.youreIn;
  return GateStep.app;
}

/// The first screen of every build but the demo: signed out → sign-in;
/// signed in → the account is read, then (for a new account) onboarding, a
/// terms update, a locked or deleted account, or the app.
class AppGate extends StatefulWidget {
  const AppGate({super.key, required this.session, required this.accounts});

  final AuthSession session;

  /// The account repository for a signed-in session (the Gateway's).
  final AccountRepository Function() accounts;

  @override
  State<AppGate> createState() => _AppGateState();
}

class _AppGateState extends State<AppGate> with WidgetsBindingObserver {
  StreamSubscription<AuthState>? _auth;
  late AuthState _state = widget.session.current;

  /// The user the account was last started for; null when signed out.
  String? _lastDid;

  /// The last signed-in state, shown through a quiet restart.
  AuthState? _lastSignedIn;

  /// The state the screen is built from. A restart with no failure (an
  /// offline resume) keeps showing the signed-in screen; swapping it for a
  /// spinner would throw away its state.
  AuthState get _shown {
    final s = _state;
    final kept = _lastSignedIn;
    return s is AuthStarting && s.failure == null && kept != null ? kept : s;
  }

  /// A late 401 while signed out has nothing to sign out of. A quiet restart
  /// still has a user.
  void _handleUnauthorized() {
    if (_lastDid == null) return;
    unawaited(
      LogOut.run(
        widget.session,
        reason: AuthEpoch.accepted
            ? 'Session expired'
            : 'The Gateway rejected the sign-in',
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AccountGate.onUnauthorized = _handleUnauthorized;
    _auth = widget.session.changes.listen(_onAuth);
    if (_state.isAuthenticated) {
      _lastDid = _state.did;
      _lastSignedIn = _state;
      _startAccount();
    }
  }

  /// The first Privy call may have run offline: ask again on return.
  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.resumed && _state is AuthStarting) {
      unawaited(widget.session.retry());
    }
  }

  void _onAuth(AuthState s) {
    setState(() => _state = s);
    // Not signed in or out, only quiet (an offline resume): keep the account,
    // the progress and every pushed route as they are.
    if (s is AuthStarting) return;
    if (s.isAuthenticated) {
      _lastSignedIn = s;
      if (_lastDid == s.did) {
        // Back from a quiet restart: a Log out that failed meanwhile no longer
        // matters, and a read that failed or is still pending (no token then)
        // is asked again.
        LogOut.failed.value = false;
        if (AccountSession.account.value == null &&
            (AccountSession.problem.value?.status ?? 0) == 0) {
          unawaited(AccountSession.retry());
        }
        return;
      }
      // A different user with no signed-out step between: reset first.
      if (_lastDid != null) _resetSession();
      _lastDid = s.did;
      SignInNotice.reason.value = null;
      // Signing in or switching: whatever the last session left on top (the
      // email screens, a settings page) goes.
      _popToFirst();
      _startAccount();
    } else {
      final wasSignedIn = _lastDid != null;
      _lastDid = null;
      _lastSignedIn = null;
      _resetSession();
      // Only a real sign-out pops: not a repeated signed-out event, or the
      // code-entry screen would vanish mid-entry.
      if (wasSignedIn) _popToFirst();
    }
  }

  void _popToFirst() =>
      Navigator.of(context).popUntil((route) => route.isFirst);

  /// Forgets everything the last user had.
  void _resetSession() {
    AuthEpoch.bump();
    AccountSession.stop();
    AccountGate.clear();
    OnboardingProgress.reset();
    LogOut.failed.value = false;
  }

  Future<void> _startAccount() async {
    AccountGate.clear();
    await AccountSession.start(widget.accounts());
  }

  /// Check again on a region or locked hold: reads the account once more and
  /// lifts the Gateway's block if it answered cleanly (a missing account is an
  /// answer), unless another call reported a block while the read was out.
  /// Whether the account itself still says locked or restricted is for the
  /// gate to decide on the new account. False when it could not ask.
  Future<bool> _checkAgain() async {
    final user = AccountSession.generation;
    final heard = AccountGate.reports;
    await AccountSession.refresh();
    if (user != AccountSession.generation) return true;
    final p = AccountSession.problem.value;
    // A 4xx with the contract's error token is the Gateway answering (a lock
    // or a region block on this very read included); a proxy's page
    // (`http_<status>`), a timeout or a rate limit is not. Only a clean read
    // or a missing account lifts the block, and not one that another call
    // reported meanwhile.
    final answered =
        p == null ||
        (p.status >= 400 &&
            p.status < 500 &&
            p.status != 408 &&
            p.status != 429 &&
            !p.error.startsWith('http_'));
    final clean = p == null || p.error == 'ACCOUNT_MISSING';
    if (clean && heard == AccountGate.reports) AccountGate.clear();
    return answered;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _auth?.cancel();
    // A newer gate may already have taken the hook.
    if (AccountGate.onUnauthorized == _handleUnauthorized) {
      AccountGate.onUnauthorized = null;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        LogOut.failed,
        SignInNotice.reason,
        AccountSession.account,
        AccountSession.problem,
        AccountGate.blocked,
        OnboardingProgress.feedBuilt,
        OnboardingProgress.fundsDone,
        OnboardingProgress.welcomed,
        AccountSession.createdThisSession,
      ]),
      builder: (context, _) {
        final step = gateStep(
          auth: _shown,
          account: AccountSession.account.value,
          problem: AccountSession.problem.value,
          blocked: AccountGate.blocked.value,
          newAccount: AccountSession.createdThisSession.value,
          feedBuilt: OnboardingProgress.feedBuilt.value,
          fundsDone: OnboardingProgress.fundsDone.value,
          welcomed: OnboardingProgress.welcomed.value,
        );
        final screen = switch (step) {
          GateStep.starting => _Starting(session: widget.session),
          GateStep.sessionFailure => _SessionFailureScreen(
            failure: _shown.failure!,
            session: widget.session,
          ),
          GateStep.signIn => SignInScreen(session: widget.session),
          GateStep.loading => const _Loading(),
          GateStep.accountError => _Holding(
            title: "Couldn't load your account",
            body: 'Check your connection and try again.',
            session: widget.session,
            onRetry: AccountSession.retry,
          ),
          // No account yet: the first onboarding page creates it.
          GateStep.onboarding
              when AccountSession.problem.value?.error == 'ACCOUNT_MISSING' =>
            BeforeYouStartScreen(
              key: ValueKey(_shown.did),
              session: widget.session,
            ),
          GateStep.onboarding when !OnboardingProgress.feedBuilt.value =>
            BuildYourFeedScreen(
              key: ValueKey(_shown.did),
              session: widget.session,
            ),
          GateStep.onboarding => _Holding(
            title: 'Finish setting up',
            body: 'Your account needs a few details before you can trade.',
            session: widget.session,
          ),
          GateStep.terms => TermsUpdateScreen(session: widget.session),
          GateStep.handle => PickHandleScreen(
            session: widget.session,
            step: AccountSession.createdThisSession.value
                ? OnboardingSteps.handle
                : null,
          ),
          GateStep.feed => BuildYourFeedScreen(
            key: ValueKey(_shown.did),
            session: widget.session,
          ),
          GateStep.addFunds => AddFundsScreen(
            session: widget.session,
            onDone: (opened) {
              OnboardingProgress.openedDeposit.value = opened;
              OnboardingProgress.fundsDone.value = true;
            },
          ),
          GateStep.youreIn => YoureInScreen(
            openedDeposit: OnboardingProgress.openedDeposit.value,
            onContinue: () => OnboardingProgress.welcomed.value = true,
          ),
          GateStep.region => AccountBlockedScreen(
            kind: BlockedKind.region,
            session: widget.session,
            onCheck: _checkAgain,
            country: AccountSession.account.value?.regionAllowed == false
                ? AccountSession.account.value?.country
                : null,
          ),
          GateStep.locked => AccountBlockedScreen(
            kind: BlockedKind.locked,
            session: widget.session,
            onCheck: _checkAgain,
          ),
          GateStep.deleted => Column(
            children: [
              const Expanded(child: AccountDeletedScreen()),
              // Live, the deleted screen has no way out of its own, and the
              // Privy session outlives the account.
              if (AccountSession.live) _LogOutBar(session: widget.session),
            ],
          ),
          GateStep.app => const AppShell(),
        };
        // Beside the screen, not over it: Log out stays tappable. Always a
        // Column, so the notice appearing does not rebuild the screen's state.
        // Keyed by user: a direct switch never carries the last user's screen
        // state over. Stretched so the bars under the screen span the full
        // width: centred, a one-line bar shrank to its text, a narrow box in
        // a black strip. The screen is a Scaffold and fills the width either
        // way.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: KeyedSubtree(key: ValueKey(_shown.did), child: screen),
            ),
            if (_state != _shown) _Reconnecting(session: widget.session),
            if (LogOut.failed.value) const _LogOutFailed(),
            if (step == GateStep.signIn && SignInNotice.reason.value != null)
              _SignInNotice(SignInNotice.reason.value!),
          ],
        );
      },
    );
  }
}

/// A Log out button under a screen that has none.
class _LogOutBar extends StatelessWidget {
  const _LogOutBar({required this.session});

  final AuthSession session;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: VistaColors.background,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(VistaSpace.gutter),
          child: VistaPillButton(
            label: 'Log out',
            onPressed: () => LogOut.run(session),
          ),
        ),
      ),
    );
  }
}

/// Under the kept signed-in screen while Privy is quiet: nothing there can
/// reach the Gateway until it answers, so say so and offer the way out.
///
/// The bar is [VistaColors.surface], a step below its buttons: the neutral
/// Log out pill is [VistaColors.surfaceRaised], and on a bar of that same
/// fill it had no edge and read as a loose label beside Retry.
class _Reconnecting extends StatelessWidget {
  const _Reconnecting({required this.session});

  final AuthSession session;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: VistaColors.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(VistaSpace.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Reconnecting…',
                style: VistaType.bodyRegular,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: VistaSpace.sm),
              Row(
                children: [
                  Expanded(
                    child: _RetryButton(
                      onPressed: () => unawaited(session.retry()),
                    ),
                  ),
                  const SizedBox(width: VistaSpace.sm),
                  Expanded(
                    child: VistaPillButton(
                      label: 'Log out',
                      onPressed: () => LogOut.run(session),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Retry wherever the session or account could not be reached (the holding
/// screens and the Reconnecting bar): the way forward, so it is the accent
/// pill and Log out under or beside it stays neutral. Before, both were the
/// same grey and Retry did not read as the action to take.
///
/// The label is [VistaColors.onAccent], as on the sign-in steps'
/// `AuthButton`s: the token for text on an accent fill. The accent
/// [VistaPillButton] variant carries [VistaColors.ink], which is the same
/// colour today but a different promise, so the gate names the one it means.
class _RetryButton extends StatelessWidget {
  const _RetryButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return VistaPillButton(
      label: 'Retry',
      variant: VistaPillVariant.accent,
      foreground: VistaColors.onAccent,
      onPressed: onPressed,
    );
  }
}

/// Shown under the current screen after a Log out that did not go through.
class _LogOutFailed extends StatelessWidget {
  const _LogOutFailed();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: VistaColors.surfaceRaised,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(VistaSpace.md),
          child: Text(
            "Couldn't log out. Check your connection.",
            style: VistaType.bodyRegular,
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}

/// Under the sign-in screen after the app signed the user out itself.
class _SignInNotice extends StatelessWidget {
  const _SignInNotice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: VistaColors.surfaceRaised,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(VistaSpace.md),
          child: Text(
            text,
            style: VistaType.bodyRegular,
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}

/// Sign-in: the welcome screen (Figma 668:238) wired to the session.
/// Continue with email opens the two email steps (Figma 1755:1098,
/// 1755:1145). With a Privy session, all three sign in through Privy, and an
/// Apple or Google attempt that fails says so. Without one, the dev build
/// signs in with a developer token (Apple and Google at once, email after any
/// six digits), and other builds say it's next.
class SignInScreen extends StatelessWidget {
  const SignInScreen({super.key, required this.session});

  final AuthSession session;

  /// Email sign-in: Privy's, the dev build's stand-in when no Privy IDs are
  /// set, or a step that says it's coming next.
  EmailSignIn get _email {
    final s = session;
    if (s is PrivyAuthSession) return s.emailSignIn;
    return s is DevTokenAuthSession &&
            (s is PreviewAuthSession || AppConfig.devTools)
        ? DevEmailSignIn(s)
        : const UnavailableEmailSignIn();
  }

  Future<void> _continue(BuildContext context, SocialLogin method) async {
    final s = session;
    final name = method == SocialLogin.apple ? 'Apple' : 'Google';
    if (s is PrivyAuthSession) {
      // The SDK refuses Apple on Android before it asks anything.
      if (method == SocialLogin.apple &&
          Theme.of(context).platform == TargetPlatform.android) {
        _say(
          context,
          "Apple sign-in isn't available on Android. Use Google or email.",
        );
        return;
      }
      try {
        await s.signInWith(method);
      } on PrivyPortException {
        if (context.mounted) {
          _say(context, "Sign-in with $name didn't finish. Try again.");
        }
      }
      return;
    }
    if (s is DevTokenAuthSession &&
        (s is PreviewAuthSession || AppConfig.devTools) &&
        s.available) {
      await s.signIn(loginMethod: method.name);
      return;
    }
    _say(context, 'Sign-in with $name is coming next');
  }

  void _say(BuildContext context, String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return WelcomeScreen(
      onApple: () => _continue(context, SocialLogin.apple),
      onGoogle: () => _continue(context, SocialLogin.google),
      // Not awaited: the button would spin until the user came back.
      onEmail: () async => unawaited(
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => EmailEntryScreen(signIn: _email),
          ),
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

/// Waits for Privy's first answer. Shows Retry if it takes a few seconds,
/// since the first call may have run offline.
class _Starting extends StatefulWidget {
  const _Starting({required this.session});

  final AuthSession session;

  @override
  State<_Starting> createState() => _StartingState();
}

class _StartingState extends State<_Starting> {
  static const _patience = Duration(seconds: 4);
  late final Timer _timer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(_patience, () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_slow) return const _Loading();
    return _Holding(
      title: 'Still starting',
      body: 'This is taking longer than usual. Check your connection.',
      session: widget.session,
      onRetry: widget.session.retry,
    );
  }
}

/// The session cannot go on. Retry asks again; Log out is always there.
class _SessionFailureScreen extends StatelessWidget {
  const _SessionFailureScreen({required this.failure, required this.session});

  final SessionFailure failure;
  final AuthSession session;

  @override
  Widget build(BuildContext context) {
    return switch (failure) {
      SessionFailure.init => _Holding(
        title: "Couldn't start",
        body: 'Vista could not reach sign-in. Check your connection.',
        session: session,
        onRetry: session.retry,
      ),
      SessionFailure.loginMethod => _Holding(
        title: "Couldn't read your login",
        body: 'Log out and sign in again with email, Apple or Google.',
        session: session,
      ),
      SessionFailure.wallet => _Holding(
        title: "Couldn't set up your wallet",
        body: 'Check your connection and try again.',
        session: session,
        onRetry: session.retry,
      ),
    };
  }
}

/// A step with no screen of its own (a session or account read that failed or
/// is still pending, or onboarding with nothing to show). It always offers a
/// way out: sign out.
class _Holding extends StatelessWidget {
  const _Holding({
    required this.title,
    required this.body,
    required this.session,
    this.onRetry,
  });

  final String title;
  final String body;
  final AuthSession session;

  /// Offered above Log out when set.
  final Future<void> Function()? onRetry;

  @override
  Widget build(BuildContext context) => AuthNotice(
    title: title,
    description: body,
    actions: [
      if (onRetry != null) ...[
        _RetryButton(onPressed: onRetry),
        const SizedBox(height: VistaSpace.xl),
      ],
      VistaPillButton(label: 'Log out', onPressed: () => LogOut.run(session)),
    ],
  );
}
