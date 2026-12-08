import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/links/incoming_links.dart';
import 'package:vista_colosseum/features/links/link_router.dart';
import 'package:vista_colosseum/app_shell.dart';
import 'package:vista_colosseum/auth/auth_session.dart';
import 'package:vista_colosseum/features/moderation/moderation.dart';
import 'package:vista_colosseum/features/notifications/notifications_screen.dart';
import 'package:vista_colosseum/features/notifications/push.dart';
import 'package:vista_colosseum/features/profile/profile_screen.dart';
import 'package:vista_colosseum/features/settings/settings_screen.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

/// The phone's push service, played by hand.
class FakePushPort implements PushPort {
  FakePushPort({this.answer = PushPermission.granted, this.launch});

  PushPermission state = PushPermission.notAsked;

  /// What the phone's own prompt answers.
  final PushPermission answer;
  final PushMessage? launch;
  String? currentToken = 'token-1';
  int requests = 0;
  final badges = <int>[];

  final refreshes = StreamController<String>.broadcast();
  final arrivals = StreamController<PushMessage>.broadcast();
  final taps = StreamController<PushMessage>.broadcast();

  @override
  Future<PushPermission> permission() async => state;
  @override
  Future<PushPermission> requestPermission() async {
    requests++;
    return state = answer;
  }

  @override
  Future<String?> token() async => currentToken;
  @override
  Stream<String> get tokenRefreshes => refreshes.stream;
  @override
  Stream<PushMessage> get foreground => arrivals.stream;
  @override
  Stream<PushMessage> get opened => taps.stream;
  @override
  Future<PushMessage?> initialMessage() async => launch;
  @override
  Future<void> setBadge(int count) async => badges.add(count);
}

class FakeTokens implements DeviceTokens {
  final log = <String>[];
  @override
  Future<void> register(String token) async => log.add('+$token');
  @override
  Future<void> remove(String token) async => log.add('-$token');
}

Future<void> _loadFonts() async {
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
  setUp(() {
    Scenario.reset();
    Notifications.reset();
    AppShell.tab.value = 0;
  });
  tearDown(Push.stop);

  Future<FakePushPort> start(
    WidgetTester tester, {
    PushPermission state = PushPermission.granted,
    PushPermission answer = PushPermission.granted,
    PushMessage? launch,
    DeviceTokens? tokens,
    Stream<AuthState>? auth,
    bool signedIn = false,
  }) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final port = FakePushPort(answer: answer, launch: launch)..state = state;
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Push.start(
        navigator: VistaApp.navigator,
        port: port,
        tokens: tokens ?? FakeTokens(),
        auth: auth,
        signedIn: signedIn,
      ),
    );
    await tester.pumpAndSettle();
    return port;
  }

  Future<void> send(
    WidgetTester tester,
    StreamController<PushMessage> to,
    PushMessage m,
  ) async {
    to.add(m);
    await tester.pumpAndSettle();
  }

  group('a tapped push opens what it is about', () {
    testWidgets('an asset, from the background', (tester) async {
      final port = await start(tester);
      await send(
        tester,
        port.taps,
        const PushMessage(data: {'type': 'asset', 'ticker': 'SOL'}),
      );
      expect(find.byType(AssetTradeScreen), findsOneWidget);
    });

    testWidgets('a profile, from closed (the launching push)', (tester) async {
      await start(
        tester,
        launch: const PushMessage(data: {'type': 'trader', 'handle': 'Orion'}),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
    });

    testWidgets('the inbox', (tester) async {
      final port = await start(tester);
      await send(tester, port.taps, const PushMessage(data: {'type': 'inbox'}));
      expect(find.byType(NotificationsScreen), findsOneWidget);
    });

    testWidgets('anything not allowed, unknown or blocked goes Home', (
      tester,
    ) async {
      final port = await start(tester);
      Moderation.block('Orion');
      for (final data in <Map<String, Object?>>[
        {'type': 'route', 'route': '/settings'},
        {'type': 'arena'},
        {'type': 'asset', 'ticker': 'NOPE'},
        {'type': 'trader', 'handle': 'Orion'},
        {'type': 'market', 'symbol': 'NOPE'},
      ]) {
        AppShell.tab.value = AppShell.people;
        await send(tester, port.taps, PushMessage(data: data));
        expect(find.byType(SettingsScreen), findsNothing);
        expect(find.byType(ProfileScreen), findsNothing);
        expect(find.byType(AssetTradeScreen), findsNothing);
        expect(AppShell.tab.value, AppShell.home, reason: '$data');
        // And it says why, rather than dropping them on Home silently.
        expect(find.text(LinkRouter.unavailable), findsOneWidget);
      }
    });
  });

  group('a Vista link the phone hands over', () {
    testWidgets('opens its page, as a push does', (tester) async {
      await start(tester);
      final opened = IncomingLinks.handle(
        VistaApp.navigator,
        Uri.parse('https://vistamarkets.xyz/a/sol'),
      );
      await tester.pumpAndSettle();
      expect(opened, isTrue);
      expect(find.byType(AssetTradeScreen), findsOneWidget);
    });

    testWidgets('anything not Vista\'s, the sign-in redirect included, is '
        'left alone', (tester) async {
      await start(tester);
      for (final uri in [
        'xyz.vistamarkets.app://oauth?code=1',
        'https://example.com/a/sol',
      ]) {
        expect(
          IncomingLinks.handle(VistaApp.navigator, Uri.parse(uri)),
          isFalse,
        );
      }
      await tester.pumpAndSettle();
      expect(find.byType(AssetTradeScreen), findsNothing);
    });
  });

  testWidgets('arriving while open: into the inbox and the bell, a note '
      'instead of a banner; View opens it', (tester) async {
    final port = await start(tester);
    final before = Notifications.unread.value;
    await send(
      tester,
      port.arrivals,
      const PushMessage(
        title: 'SOL',
        body: 'is up 5% today',
        data: {'type': 'asset', 'ticker': 'SOL', 'kind': 'markets'},
      ),
    );
    expect(Notifications.unread.value, before + 1);
    expect(Notifications.all.first.lead, 'SOL');
    expect(Notifications.all.first.kind, NoteKind.markets);
    expect(find.text('SOL  is up 5% today'), findsOneWidget);
    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    expect(find.byType(AssetTradeScreen), findsOneWidget);
  });

  testWidgets('the icon number follows the bell', (tester) async {
    final port = await start(tester);
    expect(port.badges.last, Notifications.unread.value);
    Notifications.markAllRead();
    expect(port.badges.last, 0);
  });

  group('the token', () {
    testWidgets('registered when signed in, swapped when it changes, '
        'removed on sign-out', (tester) async {
      final tokens = FakeTokens();
      final auth = StreamController<AuthState>.broadcast();
      final port = await start(
        tester,
        tokens: tokens,
        auth: auth.stream,
        signedIn: true,
      );
      expect(tokens.log, ['+token-1']);

      port.refreshes.add('token-2');
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(tokens.log, ['+token-1', '+token-2', '-token-1']);

      auth.add(const Unauthenticated());
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(tokens.log.last, '-token-2');

      auth.add(const Authenticated(did: 'did:privy:x'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(tokens.log.last, '+token-1');
    });

    testWidgets('never sent without permission', (tester) async {
      final tokens = FakeTokens();
      await start(
        tester,
        state: PushPermission.denied,
        tokens: tokens,
        signedIn: true,
      );
      expect(tokens.log, isEmpty);
    });
  });

  group('asking', () {
    testWidgets('following someone asks once, saying why; Turn on asks the '
        'phone', (tester) async {
      final tokens = FakeTokens();
      final port = await start(
        tester,
        state: PushPermission.notAsked,
        tokens: tokens,
        signedIn: true,
      );
      expect(find.text('Turn on notifications'), findsNothing);
      Scenario.toggleFollow('Orion');
      await tester.pumpAndSettle();
      expect(find.text('Turn on notifications'), findsOneWidget);
      expect(
        find.textContaining('people you follow make a call'),
        findsOneWidget,
      );
      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(port.requests, 1);
      expect(Push.permission.value, PushPermission.granted);
      expect(tokens.log, ['+token-1']);

      // Once is enough.
      Scenario.toggleFollow('Nova');
      await tester.pumpAndSettle();
      expect(find.text('Turn on notifications'), findsNothing);
    });

    testWidgets('Not now leaves the phone unasked', (tester) async {
      final port = await start(tester, state: PushPermission.notAsked);
      Scenario.toggleFollow('Orion');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(port.requests, 0);
      expect(Push.permission.value, PushPermission.notAsked);
    });

    testWidgets('never on a phone without push, or already answered', (
      tester,
    ) async {
      await start(tester, state: PushPermission.unavailable);
      Scenario.toggleFollow('Orion');
      await tester.pumpAndSettle();
      expect(find.text('Turn on notifications'), findsNothing);
    });

    testWidgets('said no: Settings says where to turn them on', (tester) async {
      await start(tester, state: PushPermission.denied);
      VistaApp.navigator.currentState!.push(
        SettingsScreen.route(notificationsOpen: true),
      );
      await tester.pumpAndSettle();
      expect(find.text('Off on this phone'), findsOneWidget);
    });
  });
}
