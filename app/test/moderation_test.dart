import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/calls/calls_store.dart';
import 'package:vista_colosseum/features/calls/compose_take_screen.dart';
import 'package:vista_colosseum/features/markets/trader_sections.dart';
import 'package:vista_colosseum/features/moderation/blocked_accounts_screen.dart';
import 'package:vista_colosseum/features/moderation/moderation.dart';
import 'package:vista_colosseum/features/people/people_mock.dart';
import 'package:vista_colosseum/features/profile/profile_screen.dart';
import 'package:vista_colosseum/features/settings/settings_screen.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'receipts_test.dart' show pumpApp;

/// Issue #46 (Terms §9, Apple 1.2): report and block from every post and
/// profile, blocked accounts hidden everywhere, a blocked list in
/// Settings, and a filter on post text.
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
  setUp(Scenario.reset);

  testWidgets('a call\'s ••• reports it with a reason', (tester) async {
    await pumpApp(tester, home: const AssetTradeScreen(ticker: 'ETH'));
    await tester.tap(find.text('Callers').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Everyone'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.bySemanticsLabel(RegExp(r"^More options for .*'s call$")).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report call'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(ReportReason.misleading.label));
    await tester.pumpAndSettle();
    expect(Moderation.reports.value, hasLength(1));
    expect(Moderation.reports.value.single.reason, ReportReason.misleading);
    expect(Moderation.reports.value.single.what, 'call');
    expect(find.textContaining('Report sent'), findsOneWidget);
  });

  testWidgets('blocking from a profile hides them there, and Unblock '
      'brings them back', (tester) async {
    await pumpApp(tester, home: const ProfileScreen(handle: 'Nova'));
    await tester.tap(find.bySemanticsLabel('More'));
    await tester.pumpAndSettle();
    expect(find.text('Report'), findsOneWidget);
    await tester.tap(find.text('Block'));
    await tester.pumpAndSettle();
    expect(find.text('Block Nova?'), findsOneWidget);
    await tester.tap(find.text('Block'));
    await tester.pumpAndSettle();
    expect(Moderation.isBlocked('Nova'), isTrue);
    expect(find.text("You've blocked Nova"), findsOneWidget);
    await tester.tap(find.text('Unblock'));
    await tester.pumpAndSettle();
    expect(Moderation.isBlocked('Nova'), isFalse);
    expect(find.text("You've blocked Nova"), findsNothing);
  });

  test('a blocked account is gone from calls, Explore and People', () {
    bool inCalls() => CallsStore.all.value.any((t) => t.handle == 'Nova');
    bool onBoard() => exploreTraders().any((m) => m.id == 'Nova');
    expect(inCalls(), isTrue);
    expect(onBoard(), isTrue);
    expect(PeopleMock.everyone.any((t) => t.handle == 'Nova'), isTrue);

    Moderation.block('Nova');
    expect(inCalls(), isFalse);
    expect(onBoard(), isFalse);
    expect(CallsStore.callersOn('BTC').any((p) => p.handle == 'Nova'), isFalse);

    Moderation.unblock('Nova');
    expect(inCalls(), isTrue);
    expect(onBoard(), isTrue);
  });

  testWidgets('Settings lists blocked accounts, with Unblock', (tester) async {
    Moderation.block('Nova');
    await pumpApp(tester, home: const SettingsScreen());
    await tester.ensureVisible(find.text('Legal and privacy'));
    await tester.tap(find.text('Legal and privacy'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Blocked accounts'));
    expect(find.text('1 blocked'), findsOneWidget);
    await tester.tap(find.text('Blocked accounts'));
    await tester.pumpAndSettle();
    expect(find.byType(BlockedAccountsScreen), findsOneWidget);
    expect(find.text('Nova'), findsOneWidget);
    await tester.tap(find.text('Unblock'));
    await tester.pumpAndSettle();
    expect(Moderation.blocked.value, isEmpty);
    expect(find.textContaining("You haven't blocked anyone"), findsOneWidget);
  });

  testWidgets('a post with a slur doesn\'t go live', (tester) async {
    await pumpApp(
      tester,
      home: ComposeTakeScreen(position: Scenario.positions.value.first),
    );
    await tester.enterText(find.byType(TextField), 'ETH holds, you retard');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Post'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Remove "retard" to post'), findsOneWidget);
    expect(find.byType(ComposeTakeScreen), findsOneWidget);
    // Editing clears it.
    await tester.enterText(find.byType(TextField), 'ETH holds the range');
    await tester.pump();
    expect(find.textContaining('to post'), findsNothing);
  });

  test('the filter matches whole words, any case', () {
    expect(Moderation.objectionable('What the SHIT'), 'shit');
    expect(Moderation.objectionable('kys'), 'kys');
    // Inside another word is fine.
    expect(Moderation.objectionable('shiitake and Scunthorpe'), isNull);
    expect(Moderation.objectionable('ETH to 4k'), isNull);
  });
}
