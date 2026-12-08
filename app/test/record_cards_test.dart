import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/profile/receipts_screen.dart';
import 'package:vista_colosseum/features/profile/trader_profile.dart';
import 'package:vista_colosseum/features/trade/caller_thread.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'receipts_test.dart' show pumpApp;

/// A trader's record lists their calls in the same cards as a profile's
/// Calls: their words, then the call's box (owner, 2026-11-30).
void main() {
  setUp(Scenario.reset);

  testWidgets('every receipt is a call post with the shared call box', (
    tester,
  ) async {
    const handle = 'maya.eth';
    await pumpApp(
      tester,
      home: const ReceiptsScreen(handle: handle),
      size: const Size(402, 2400),
    );
    final receipts = TraderProfile.of(handle).receipts;
    expect(find.byType(ThreadPost), findsNWidgets(receipts.length));
    expect(find.byType(CallOrderBox), findsNWidgets(receipts.length));
    final first = receipts.first;
    // The call's words lead the post; where it stands sits in the box.
    expect(find.text(first.title), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(CallOrderBox).first,
        matching: find.text(first.lead),
      ),
      findsOneWidget,
    );
    // The box opens the receipt in full.
    await tester.tap(find.byType(CallOrderBox).first);
    await tester.pumpAndSettle();
    expect(find.byType(ReceiptSheet), findsOneWidget);
  });
}
