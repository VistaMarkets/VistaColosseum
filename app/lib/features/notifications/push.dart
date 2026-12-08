import 'dart:async';

import 'package:flutter/material.dart';

import '../../auth/auth_session.dart';
import '../../core/links/link_target.dart';
import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../links/link_router.dart';
import 'notifications_screen.dart';

/// Whether this phone will show Vista's pushes.
enum PushPermission {
  /// The person said yes.
  granted,

  /// The person said no; only the phone's own Settings can undo it.
  denied,

  /// Not asked yet.
  notAsked,

  /// No push on this build: no Firebase project yet, the web, tests.
  unavailable,
}

/// A push as it reaches the app. [data] carries what it is about (see
/// [LinkTarget.fromPush]) and its inbox kind (`kind`: positions, calls,
/// people or markets).
class PushMessage {
  const PushMessage({this.title, this.body, this.data = const {}});

  final String? title;
  final String? body;
  final Map<String, Object?> data;

  /// Where tapping it goes, if it names somewhere allowed.
  LinkTarget? get target => LinkTarget.fromPush(data);
}

/// The phone's push service, behind one seam. The real one is Firebase
/// Cloud Messaging (APNs underneath on iPhone), and lands once there is a
/// Firebase project and an Apple push key (#38); until then [NoPushPort]
/// stands in and nothing here shows or asks anything.
abstract interface class PushPort {
  Future<PushPermission> permission();

  /// The phone's own permission prompt.
  Future<PushPermission> requestPermission();

  /// This install's address for pushes, or null without one.
  Future<String?> token();
  Stream<String> get tokenRefreshes;

  /// Pushes that arrive while Vista is open (no system banner then).
  Stream<PushMessage> get foreground;

  /// Pushes tapped while Vista was in the background.
  Stream<PushMessage> get opened;

  /// The push whose tap launched Vista from closed, if one did.
  Future<PushMessage?> initialMessage();

  /// The number on the app icon.
  Future<void> setBadge(int count);
}

/// No push service: what the app runs on until Firebase is set up.
class NoPushPort implements PushPort {
  const NoPushPort();

  @override
  Future<PushPermission> permission() async => PushPermission.unavailable;
  @override
  Future<PushPermission> requestPermission() async =>
      PushPermission.unavailable;
  @override
  Future<String?> token() async => null;
  @override
  Stream<String> get tokenRefreshes => const Stream.empty();
  @override
  Stream<PushMessage> get foreground => const Stream.empty();
  @override
  Stream<PushMessage> get opened => const Stream.empty();
  @override
  Future<PushMessage?> initialMessage() async => null;
  @override
  Future<void> setBadge(int count) async {}
}

/// Where the Gateway learns which phones to push to. The endpoint isn't
/// defined yet: it is vbe#312's "device-token lifecycle".
abstract interface class DeviceTokens {
  Future<void> register(String token);
  Future<void> remove(String token);
}

/// Holds the token until the Gateway has somewhere to send it.
class PendingDeviceTokens implements DeviceTokens {
  const PendingDeviceTokens();

  @override
  Future<void> register(String token) async =>
      debugPrint('Push: no device-token endpoint yet (vbe#312)');
  @override
  Future<void> remove(String token) async {}
}

/// Vista's side of push notifications (#38): asks at a moment that says
/// why, keeps this phone's token with the Gateway while signed in, opens
/// what a tapped push is about (through the [LinkTarget] allowlist), puts
/// a push that arrives while the app is open in the inbox with a note
/// instead of a banner, and keeps the icon's number at the bell's.
abstract final class Push {
  static PushPort _port = const NoPushPort();
  static DeviceTokens _tokens = const PendingDeviceTokens();
  static GlobalKey<NavigatorState>? _navigator;
  static final _subscriptions = <StreamSubscription<Object?>>[];

  /// This phone's answer, for Settings.
  static final permission = ValueNotifier<PushPermission>(
    PushPermission.unavailable,
  );

  /// The token the Gateway has, while signed in.
  static String? _registered;
  static bool _signedIn = false;

  /// Asked this session already (the prompt shows once).
  static bool _prompted = false;
  static int _following = 0;

  static Future<void> start({
    required GlobalKey<NavigatorState> navigator,
    PushPort port = const NoPushPort(),
    DeviceTokens tokens = const PendingDeviceTokens(),
    Stream<AuthState>? auth,
    bool signedIn = false,
  }) async {
    await stop();
    _port = port;
    _tokens = tokens;
    _navigator = navigator;
    _signedIn = signedIn;
    permission.value = await port.permission();
    _subscriptions
      ..add(port.opened.listen((m) => _open(m.target)))
      ..add(port.foreground.listen(_arrived))
      ..add(port.tokenRefreshes.listen(_rotated));
    if (auth != null) _subscriptions.add(auth.listen(_authChanged));
    Notifications.unread.addListener(_badge);
    _badge();
    _following = Scenario.followed.value.length;
    Scenario.followed.addListener(_followChanged);
    if (signedIn) await _register();
    // Launched by a tap: open it once the first page is up.
    if (await port.initialMessage() case final m?) {
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => _open(m.target))
        ..scheduleFrame();
    }
  }

  static Future<void> stop() async {
    for (final s in _subscriptions) {
      await s.cancel();
    }
    _subscriptions.clear();
    Notifications.unread.removeListener(_badge);
    Scenario.followed.removeListener(_followChanged);
    _port = const NoPushPort();
    _tokens = const PendingDeviceTokens();
    _navigator = null;
    _registered = null;
    _signedIn = false;
    _prompted = false;
    permission.value = PushPermission.unavailable;
  }

  static void _open(LinkTarget? target) {
    if (_navigator?.currentState case final nav?) LinkRouter.open(nav, target);
  }

  /// Open in the app: into the inbox, lighting the bell, with a note that
  /// opens it.
  static void _arrived(PushMessage m) {
    final target = m.target;
    final route = LinkRouter.routeFor(target);
    Notifications.add(
      Note(
        kind: _kind(m.data['kind']),
        lead: m.title ?? 'Vista',
        rest: m.body == null ? '' : ' ${m.body}',
        age: 'now',
        open: route == null ? null : () => LinkRouter.routeFor(target)!,
      ),
    );
    final context = _navigator?.currentContext;
    if (context == null) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            [?m.title, ?m.body].join('  '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          action: route == null
              ? null
              : SnackBarAction(label: 'View', onPressed: () => _open(target)),
        ),
      );
  }

  static NoteKind _kind(Object? kind) => NoteKind.values.firstWhere(
    (k) => k.name == kind,
    orElse: () => NoteKind.markets,
  );

  static void _badge() {
    if (permission.value == PushPermission.granted) {
      _port.setBadge(Notifications.unread.value);
    }
  }

  static void _authChanged(AuthState state) {
    _signedIn = state.isAuthenticated;
    _signedIn ? _register() : _unregister();
  }

  static Future<void> _register() async {
    if (!_signedIn || permission.value != PushPermission.granted) return;
    final token = await _port.token();
    if (token == null || token == _registered) return;
    await _tokens.register(token);
    _registered = token;
  }

  static Future<void> _unregister() async {
    final token = _registered;
    if (token == null) return;
    _registered = null;
    await _tokens.remove(token);
  }

  /// The service gave this phone a new address: swap it with the Gateway.
  static Future<void> _rotated(String token) async {
    if (!_signedIn || permission.value != PushPermission.granted) return;
    final old = _registered;
    if (old == token) return;
    await _tokens.register(token);
    _registered = token;
    if (old != null) await _tokens.remove(old);
  }

  /// Signing out or deleting the account: this phone stops getting pushes.
  static Future<void> signedOut() async {
    _signedIn = false;
    await _unregister();
  }

  static void _followChanged() {
    final now = Scenario.followed.value.length;
    final followedSomeone = now > _following;
    _following = now;
    if (!followedSomeone) return;
    final context = _navigator?.currentState?.overlay?.context;
    if (context != null) {
      askFor(context, 'Get a note when people you follow make a call.');
    }
  }

  /// Asks to send notifications, saying [why], when it's the moment: once,
  /// and only if the phone hasn't been asked. The phone's own prompt comes
  /// after "Turn on"; "Not now" leaves it unasked for another time.
  static Future<void> askFor(BuildContext context, String why) async {
    if (_prompted || permission.value != PushPermission.notAsked) return;
    _prompted = true;
    final yes = await showVistaSheet<bool>(
      context,
      builder: (context) => _AskSheet(why: why),
    );
    if (yes != true) return;
    permission.value = await _port.requestPermission();
    _badge();
    await _register();
  }
}

/// "Turn on notifications": why, then Turn on or Not now.
class _AskSheet extends StatelessWidget {
  const _AskSheet({required this.why});

  final String why;

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context).bottom;
    return Container(
      decoration: const BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(VistaRadius.sheet),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        10,
        VistaSpace.gutter,
        VistaSpace.gutter + safe,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: VistaDragHandle()),
          const SizedBox(height: VistaSheetSpace.handleToTitle),
          Text('Turn on notifications', style: VistaType.sectionCalm),
          const SizedBox(height: VistaSheetSpace.titleToNote),
          Text(
            '$why You choose which kinds in Settings.',
            style: VistaType.bodyRegular.copyWith(
              color: VistaColors.textSecondary,
            ),
          ),
          const SizedBox(height: VistaSheetSpace.noteToBody),
          VistaPrimaryButton(
            label: 'Turn on',
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: VistaSpace.md),
          Semantics(
            button: true,
            child: VistaPressable(
              onTap: () => Navigator.of(context).pop(false),
              child: SizedBox(
                height: VistaSize.tapTarget,
                child: Center(
                  child: Text(
                    'Not now',
                    style: VistaType.body.copyWith(
                      color: VistaColors.textMuted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
