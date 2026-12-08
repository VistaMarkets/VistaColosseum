import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/charting/charting.dart';
import 'package:vista_colosseum/features/home/home_feed.dart';
import 'package:vista_colosseum/features/home/home_screen.dart';
import 'package:vista_colosseum/features/home/signal_replay_chart.dart';
import 'package:vista_colosseum/features/home/trade_idea_card.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'receipts_test.dart' show pumpApp;

/// Tapping a feed card's chart zooms out to the market's history with the
/// call pinned on it; a thumb sliding across steps through the timeframes;
/// tapping again returns to the replay. Nothing else on the card moves
/// (owner, 2026-12-02).
void main() {
  setUp(Scenario.reset);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Finder showMacro() =>
      find.bySemanticsLabel(RegExp("^Show the market's history"));

  testWidgets(
    'tap the chart for its history, slide through timeframes, tap back; a swipe resets it',
    (tester) async {
      await pumpApp(
        tester,
        home: const Scaffold(body: HomeScreen()),
        size: const Size(402, 874),
      );
      final idea = HomeFeed.ideaOf(homeFeed.first);
      Finder replay() => find.byType(SignalReplayChart).first;
      final question = find.text(idea.question);
      final chartBox = tester.getRect(replay());
      final questionBox = tester.getRect(question);
      expect(find.byType(MacroChart), findsNothing);
      expect(showMacro(), findsOneWidget);
      // The replay carries prices down its right, and the timeframe ladder
      // stands over it with the replay's own rung first.
      expect(
        find.descendant(of: replay(), matching: find.byType(Text)),
        findsAtLeastNWidgets(3),
      );
      // And times along its foot: the demo's clock, the call 5h before its
      // now (14:45), so on the hour from 10:00.
      expect(
        find.descendant(
          of: replay(),
          matching: find.textContaining(RegExp(r'^\d\d:00$')),
        ),
        findsAtLeastNWidgets(2),
      );
      // The ladder is there but out of sight until a thumb slides.
      double ladder() => tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: find.text('CALL'),
                  matching: find.byType(AnimatedOpacity),
                )
                .first,
          )
          .opacity;
      for (final label in ['CALL', for (final s in MacroChart.spans) s.label]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(ladder(), 0);
      // At the chart's top-left corner.
      expect(
        tester.getTopLeft(find.text('CALL')).dx,
        lessThan(chartBox.center.dx),
      );

      await tester.tapAt(chartBox.center);
      await settle(tester);
      // The bigger picture in the chart's own room: a daily candle a day,
      // the caller pinned at their entry, under a label saying so.
      final macro = find.byType(MacroChart);
      expect(macro, findsOneWidget);
      expect(tester.getRect(macro), chartBox);
      final chart = tester.widget<PriceChart>(
        find.descendant(of: macro, matching: find.byType(PriceChart)),
      );
      expect(chart.candles, hasLength(30));
      expect(chart.period, const Duration(days: 1));
      expect(chart.pins, hasLength(1));
      // It grew out of the replay's candles, as one timeframe grows out of
      // the last, rather than fading in.
      expect(chart.morphFrom?.bars, isNotEmpty);
      // The card itself doesn't move.
      expect(tester.getRect(question), questionBox);
      expect(
        find.bySemanticsLabel(RegExp('^Back to the call')),
        findsOneWidget,
      );

      // A slide left steps out to 3 months, then a year, and stops there; a
      // slide right comes back in to a week.
      PriceChart shown() => tester.widget<PriceChart>(
        find.descendant(of: macro, matching: find.byType(PriceChart)),
      );
      // A tap leaves the ladder down; a slide brings it up, and it goes a
      // moment after the thumb lifts.
      expect(ladder(), 0);
      final gesture = await tester.startGesture(chartBox.center);
      // Past the touch slop, then one step's worth.
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(-50, 0));
      await tester.pump();
      expect(ladder(), 1);
      await gesture.up();
      await settle(tester);
      expect(shown().period, const Duration(days: 3));
      await tester.pump(const Duration(milliseconds: 1200));
      await settle(tester);
      expect(ladder(), 0);
      await tester.dragFrom(chartBox.center, const Offset(-400, 0));
      await settle(tester);
      expect(shown().period, const Duration(days: 7));
      expect(shown().candles, hasLength(52));
      await tester.dragFrom(chartBox.center, const Offset(150, 0));
      await settle(tester);
      expect(shown().period, const Duration(hours: 4));
      expect(tester.getRect(question), questionBox);

      await tester.tapAt(chartBox.center);
      await settle(tester);
      final hidden = tester.widget<Visibility>(
        find.ancestor(of: macro, matching: find.byType(Visibility)).first,
      );
      expect(hidden.visible, isFalse);
      expect(showMacro(), findsOneWidget);
      // And the replay grew back out of the history's candles.
      expect(
        tester.widget<SignalReplayChart>(replay()).morphFrom?.bars,
        isNotEmpty,
      );

      // Back in, it opens on the month again.
      await tester.tapAt(chartBox.center);
      await settle(tester);
      expect(shown().period, const Duration(days: 1));
      await tester.tapAt(chartBox.center);
      await settle(tester);

      // A slide on the replay steps out to the day; a slide right steps back
      // in to the replay.
      await tester.dragFrom(chartBox.center, const Offset(-70, 0));
      await settle(tester);
      expect(
        find.bySemanticsLabel(RegExp('^Back to the call')),
        findsOneWidget,
      );
      expect(shown().period, const Duration(hours: 1));
      await tester.dragFrom(chartBox.center, const Offset(70, 0));
      await settle(tester);
      expect(showMacro(), findsOneWidget);
      await tester.dragFrom(chartBox.center, const Offset(-70, 0));
      await settle(tester);

      // The past month, then swiped to the next card and back: the replay.
      await tester.tapAt(chartBox.center);
      await settle(tester);
      final pager = find.byType(PageView);
      await tester.fling(pager, const Offset(0, -500), 1500);
      await settle(tester);
      await tester.fling(pager, const Offset(0, 500), 1500);
      await settle(tester);
      expect(showMacro(), findsOneWidget);
    },
  );
}
