import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/calls/call_records.dart';
import 'package:vista_colosseum/features/home/mock_trade_idea.dart';
import 'package:vista_colosseum/features/home/trade_idea_card.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'trader_record_test.dart' show pumpApp;

/// The Home card's caller strip carries the caller's record, so the reason
/// to trust a call sits beside the button that acts on it (app review,
/// 2026-12-04). It is the shared record, never a figure of its own.
void main() {
  setUp(Scenario.reset);

  test('an established record reads with its count', () {
    final r = shownRecordOf('Zenith')!;
    expect(callerRecordLine('Zenith'), '${r.pct}% right · ${r.settled} calls');
  });

  test('a caller with nothing settled reads as new, with no figure', () {
    expect(shownRecordOf('nobody-at-all'), isNull);
    expect(callerRecordLine('nobody-at-all'), 'New caller');
  });

  testWidgets('the strip shows the record under the entry and reads it out', (
    tester,
  ) async {
    final idea = mockFeed.firstWhere((i) => i.callerHandle == 'Zenith');
    await pumpApp(tester, home: CallerStrip(idea: idea, showMore: false));
    final line = callerRecordLine('Zenith');
    expect(find.text(line), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Zenith, ${RegExp.escape(line)}, called')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('it fits a 320-wide phone at 1.3x text without overflow', (
    tester,
  ) async {
    final idea = mockFeed.firstWhere((i) => i.callerHandle == 'deltaone');
    await pumpApp(
      tester,
      size: const Size(320, 568),
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: 1.3,
        maxScaleFactor: 1.3,
        child: CallerStrip(idea: idea),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
