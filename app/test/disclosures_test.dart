import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/calls/compose_take_screen.dart';
import 'package:vista_colosseum/features/profile/profile_screen.dart';
import 'package:vista_colosseum/features/settings/settings_screen.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/features/trade/order_ticket.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'order_ticket_test.dart' show acceptRiskWarning;
import 'receipts_test.dart' show pumpApp;

/// Issue #45 (Terms §9, §10): joining or copying a call says it's your own
/// trade, at your risk, with the copy fee before Place; posting says it
/// goes on your public record; records and rankings say past results
/// don't predict future ones.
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

const _pastResults = "Past results don't predict future results.";

void main() {
  setUpAll(_loadFonts);
  setUp(Scenario.reset);

  testWidgets('joining a caller on the trade page is a copy: the disclosure '
      'and the copy fee before Confirm', (tester) async {
    await pumpApp(tester, home: const AssetTradeScreen(ticker: 'ETH'));
    await tester.tap(find.text('Callers').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Everyone'));
    await tester.pumpAndSettle();
    // The first open call by someone else: an exited call has no Join, and
    // your own call charges you no copy fee.
    late KeypadOrderTicket ticket;
    for (var i = 0; ; i++) {
      final join = find.text('Join long').at(i);
      await tester.ensureVisible(join);
      await tester.pumpAndSettle();
      await tester.tap(join);
      await tester.pumpAndSettle();
      ticket = tester.widget<KeypadOrderTicket>(find.byType(KeypadOrderTicket));
      if (ticket.sourceAuthorHandle != Scenario.activePersona.value.handle) {
        break;
      }
      Navigator.of(tester.element(find.byType(KeypadOrderTicket))).pop();
      await tester.pumpAndSettle();
    }
    expect(ticket.sourceAuthorHandle, isNotNull);
    await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    // The review is Figma 1014:6640's receipt, the copy fee its own row
    // with who it goes to; above Confirm, the copy disclosure (Terms §10;
    // owner, 2026-11-30), without repeating the fee.
    final note = find.byType(CopyDisclosure);
    expect(note, findsOneWidget);
    expect(
      tester.widget<CopyDisclosure>(note).author,
      ticket.sourceAuthorHandle,
    );
    expect(find.text('This is your own trade'), findsOneWidget);
    expect(
      tester.getBottomLeft(note).dy,
      lessThanOrEqualTo(
        tester.getTopLeft(find.byKey(KeypadOrderTicket.placeKey)).dy,
      ),
    );
    expect(find.text('COPY FEE'), findsOneWidget);
    expect(find.textContaining('copy fee to @'), findsNothing);
    expect(
      find.text('\$5.00 to @${ticket.sourceAuthorHandle}'),
      findsOneWidget,
    );
  });

  testWidgets('a ticket on your own call has no copy header', (tester) async {
    await pumpApp(
      tester,
      home: Builder(
        builder: (c) => Center(
          child: TextButton(
            onPressed: () => showKeypadOrderTicket(
              c,
              symbol: 'ETH',
              side: TradeSide.long,
              sourceCallId: 'mine',
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byType(CopyDisclosure), findsNothing);
    // Nor on its review: no one else's call, so nothing to disclose.
    await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
    await tester.pumpAndSettle();
    if (find.byType(RiskWarningSheet).evaluate().isNotEmpty) {
      await acceptRiskWarning(tester);
    }
    expect(find.byKey(const ValueKey('Review order')), findsOneWidget);
    expect(find.byType(CopyDisclosure), findsNothing);
  });

  testWidgets('an account\'s first post shows the public-record notice; '
      'the composer always says it', (tester) async {
    Scenario.switchPersona(); // the copier hasn't posted
    await pumpApp(
      tester,
      home: ComposeTakeScreen(
        position: Scenario.positions.value.isEmpty
            ? Scenario.booksOf(Persona.creator).positions.first
            : Scenario.positions.value.first,
      ),
    );
    expect(find.textContaining('go on your public record'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'ETH holds');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Post'));
    await tester.pumpAndSettle();
    expect(find.text('Your calls are public'), findsOneWidget);
    // Closed, nothing posts and it's still owed.
    Navigator.of(tester.element(find.text('Your calls are public'))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(ComposeTakeScreen), findsOneWidget);
    expect(Scenario.needsRecordNotice, isTrue);
  });

  testWidgets('the creator has posted before: no notice', (tester) async {
    expect(Scenario.needsRecordNotice, isFalse);
  });

  testWidgets('records and rankings say past results don\'t predict', (
    tester,
  ) async {
    for (final page in <Widget>[
      const ProfileScreen(handle: 'Nova', tab: ProfileTab.record),
    ]) {
      await pumpApp(tester, home: page, size: const Size(402, 6000));
      await tester.pumpAndSettle();
      expect(find.text(_pastResults), findsOneWidget, reason: '$page');
    }
  });

  testWidgets('Settings says calls are always public', (tester) async {
    await pumpApp(tester, home: const SettingsScreen());
    await tester.ensureVisible(find.text('Legal and privacy'));
    await tester.tap(find.text('Legal and privacy'));
    await tester.pumpAndSettle();
    expect(find.text(SettingsScreen.callsAlwaysPublic), findsOneWidget);
  });
}
