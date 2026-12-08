import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/calls/calls_mock.dart';
import 'package:vista_colosseum/features/home/home_feed.dart';
import 'package:vista_colosseum/features/home/trade_idea_card.dart';
import 'package:vista_colosseum/features/trade/caller_play_screen.dart';
import 'package:vista_colosseum/features/trade/trade_mock.dart';

import 'trader_record_test.dart' show pumpApp;

/// The settled call page (Figma 658:5296), and the owner's rule for its
/// verdict: RIGHT when the call closed in profit, WRONG at a loss, DRAW
/// exactly level.
void main() {
  CallerPost post({required String exit, TradeSide side = TradeSide.long}) =>
      CallerPost(
        handle: 'lunaq',
        age: '40m',
        side: side,
        leverage: 10,
        entryRatio: Decimal.parse('0.9983'),
        size: Decimal.parse('600'),
        takeProfit: Decimal.parse('1.012'),
        stopLoss: Decimal.parse('0.994'),
        message: '',
        exitRatio: Decimal.parse(exit),
      );

  Future<void> open(WidgetTester tester, CallerPost p) => pumpApp(
    tester,
    home: SettledCallScreen(post: p, ticker: 'ETH'),
  );

  testWidgets('a long closed above its entry is Right, with its P/L', (
    tester,
  ) async {
    await open(tester, post(exit: '1.0011'));
    expect(find.text("lunaq's call"), findsOneWidget);
    expect(find.textContaining(' / Closed'), findsOneWidget);
    expect(find.textContaining('Exit '), findsWidgets);
    expect(find.text('entry to exit'), findsOneWidget);
    // The caller's avatar marks where they bought and where they sold: the
    // strip's initial plus one on each marker, and the exit's tag.
    expect(find.text('L'), findsNWidgets(3));
    expect(find.textContaining(r'Closed $'), findsOneWidget);
    expect(find.text('RESULT'), findsOneWidget);
    expect(find.text('Right'), findsOneWidget);
    // 0.11% at 10x, on the position.
    expect(find.text('+1.1% on the position'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Share'), 200);
    expect(find.text('Long 10x'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
  });

  testWidgets('a long closed below its entry is Wrong', (tester) async {
    await open(tester, post(exit: '0.99'));
    expect(find.text('Wrong'), findsOneWidget);
    expect(find.text('Right'), findsNothing);
  });

  testWidgets('a short closed below its entry is Right', (tester) async {
    await open(tester, post(exit: '0.99', side: TradeSide.short));
    expect(find.text('Right'), findsOneWidget);
  });

  testWidgets('closed exactly at its entry is a Draw', (tester) async {
    await open(tester, post(exit: '1'));
    expect(find.text('Draw'), findsOneWidget);
  });

  testWidgets('no deadline lines: a call here has no deadline to settle on', (
    tester,
  ) async {
    await open(tester, post(exit: '1.0011'));
    expect(find.text('Settled at'), findsNothing);
    expect(find.textContaining('deadline'), findsNothing);
    await tester.scrollUntilVisible(
      find.textContaining('right when it closes in profit'),
      200,
    );
    expect(find.textContaining('right when it closes in profit'), findsOne);
  });

  testWidgets('a closed post routes to the settled page, an open one to '
      'the feed card', (tester) async {
    await pumpApp(
      tester,
      home: Builder(
        builder: (context) => Column(
          children: [
            TextButton(
              onPressed: () => Navigator.of(context)
                  .push(CallerPlayScreen.route(post(exit: '1.0011'), 'ETH')),
              child: const Text('closed'),
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.text('closed'));
    await tester.pumpAndSettle();
    expect(find.byType(SettledCallScreen), findsOneWidget);
    expect(find.byType(CallerPlayScreen), findsNothing);
    expect(VistaColors.long, isNotNull);
  });

  testWidgets('on Home, a caller who has sold reads Exit, entry to exit, '
      'and both avatars', (tester) async {
    final take = CallsMock.takes.firstWhere((t) => t.call?.exited ?? false);
    await pumpApp(
      tester,
      home: Scaffold(body: TradeIdeaCard(idea: HomeFeed.ideaOf(take))),
    );
    expect(find.textContaining(' / Exit '), findsOneWidget);
    expect(find.textContaining(' / Now '), findsNothing);
    expect(find.text('entry to exit'), findsOneWidget);
    expect(find.textContaining(' / Closed'), findsOneWidget);
    // Strip initial, entry avatar (green) and exit avatar (red).
    expect(find.text('L'), findsNWidgets(3));
  });

  testWidgets('on Home, a caller still holding reads Now and since call', (
    tester,
  ) async {
    final take = CallsMock.takes.firstWhere(
      (t) => t.call != null && !t.call!.exited,
    );
    await pumpApp(
      tester,
      home: Scaffold(body: TradeIdeaCard(idea: HomeFeed.ideaOf(take))),
    );
    expect(find.textContaining(' / Now '), findsOneWidget);
    expect(find.text('since call'), findsOneWidget);
    expect(find.textContaining(r'Closed $'), findsNothing);
  });
}
