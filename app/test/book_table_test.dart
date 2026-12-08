import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/trade/book_panel.dart';

/// The book in Figma 1028:6650's figures: best levels first on each side.
const BookView _book = (
  bids: [
    ('2,902.60', '9.8', 0.10),
    ('2,902.50', '17.3', 0.28),
    ('2,902.30', '6.2', 0.34),
  ],
  asks: [
    ('2,902.80', '12.4', 0.13),
    ('2,902.90', '8.1', 0.21),
    ('2,903.00', '21.7', 0.43),
  ],
  spread: 'Spread 0.20',
  summary: BookSummary(
    tick: '0.10',
    mid: r'$2,902.70',
    spreadAbs: '0.20',
    spreadPct: '0.007',
  ),
);

Future<void> _pump(WidgetTester tester, {double width = 402}) async {
  tester.view
    ..physicalSize = Size(width, 900) * 3
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: BookTable(_book))),
    ),
  );
}

double _top(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text)).dy;

void main() {
  testWidgets('the book is one ladder: asks above with the best ask by the '
      'mid, bids below with the best bid by it', (tester) async {
    await _pump(tester);
    final mid = _top(tester, r'$2,902.70');
    // Asks: furthest on top, best last, all above the mid.
    expect(_top(tester, '2,903.00'), lessThan(_top(tester, '2,902.90')));
    expect(_top(tester, '2,902.90'), lessThan(_top(tester, '2,902.80')));
    expect(_top(tester, '2,902.80'), lessThan(mid));
    // Bids: best first, all below the mid.
    expect(_top(tester, '2,902.60'), greaterThan(mid));
    expect(_top(tester, '2,902.50'), greaterThan(_top(tester, '2,902.60')));
    expect(_top(tester, '2,902.30'), greaterThan(_top(tester, '2,902.50')));
  });

  testWidgets('each level shows its dollar value, price times size, and the '
      'spread sits beside the mid', (tester) async {
    await _pump(tester);
    // 2,903.00 × 21.7 = 62,995.1.
    expect(find.text(r'$63K'), findsOneWidget);
    // 2,902.60 × 9.8 = 28,445.48.
    expect(find.text(r'$28.4K'), findsOneWidget);
    expect(find.text('SPREAD'), findsOneWidget);
    expect(find.text('0.20 / 0.007%'), findsOneWidget);
    // The grouping sits right of the spread on the mid row, not in the
    // header (owner, 2026-11-30).
    final grouping = find.bySemanticsLabel('Grouping 0.10');
    expect(grouping, findsOneWidget);
    final spread = tester.getRect(find.text('0.20 / 0.007%'));
    final pill = tester.getRect(grouping);
    expect(pill.left, greaterThanOrEqualTo(spread.right));
    expect(pill.center.dy, closeTo(spread.center.dy, 2));
    for (final head in ['PRICE', 'SIZE', 'TOTAL']) {
      expect(find.text(head), findsOneWidget, reason: head);
    }
    // The Book chip names the panel; no title or dots label over it.
    expect(find.text('ORDER BOOK'), findsNothing);
    expect(find.text('DEPTH'), findsNothing);
    // No bids/asks share bar any more.
    expect(find.textContaining('BIDS'), findsNothing);
    expect(find.textContaining('ASKS'), findsNothing);
  });

  testWidgets('the ladder fits a 320 phone at 1.3x text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(tester, width: 320);
    expect(tester.takeException(), isNull);
    expect(find.text('2,902.80'), findsOneWidget);
  });

  testWidgets('five levels a side fit the panel above the trade buttons '
      'without scrolling', (tester) async {
    BookRow level(int i, {required bool bid}) =>
        ('2,90${bid ? 2 : 3}.${i}0', '1$i.0', (i + 1) / 6);
    final full = (
      bids: [for (var i = 0; i < 6; i++) level(i, bid: true)],
      asks: [for (var i = 0; i < 6; i++) level(i, bid: false)],
      spread: 'Spread 0.20',
      summary: const BookSummary(
        tick: '0.10',
        mid: r'$2,902.70',
        spreadAbs: '0.20',
        spreadPct: '0.007',
      ),
    );
    tester.view
      ..physicalSize = const Size(370, 900) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(alignment: Alignment.topCenter, child: BookTable(full)),
        ),
      ),
    );
    // Five a side, even when the book has more.
    expect(find.text('2,902.40'), findsOneWidget);
    expect(find.text('2,902.50'), findsNothing);
    // The panel on a 402 x 874 phone: 294 between the chips and the
    // buttons' rule, less its 10 top and bottom.
    expect(
      tester.getSize(find.byType(BookTable)).height,
      lessThanOrEqualTo(274),
    );
  });

  test('grouping adds levels within a step: bids down, asks up', () {
    final d = Decimal.parse;
    final bids = groupLevels(
      [(d('10.04'), d('1')), (d('10.01'), d('2')), (d('9.99'), d('3'))],
      d('0.05'),
      bid: true,
    );
    expect(bids, [(d('10.00'), d('3')), (d('9.95'), d('3'))]);
    final asks = groupLevels(
      [(d('10.06'), d('1')), (d('10.10'), d('2')), (d('10.11'), d('4'))],
      d('0.05'),
      bid: false,
    );
    expect(asks, [(d('10.10'), d('3')), (d('10.15'), d('4'))]);
  });

  testWidgets('the grouping pill opens the choices and a pick regroups', (
    tester,
  ) async {
    int? picked;
    final grouped = (
      bids: _book.bids,
      asks: _book.asks,
      spread: _book.spread,
      summary: const BookSummary(
        tick: '0.10',
        mid: r'$2,902.70',
        spreadAbs: '0.20',
        spreadPct: '0.007',
        groupings: ['0.10', '0.20', '0.50', '1.00'],
      ),
    );
    tester.view
      ..physicalSize = const Size(402, 900) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BookTable(grouped, onGroup: (i) => picked = i),
          ),
        ),
      ),
    );
    final pill = find.bySemanticsLabel('Grouping 0.10');
    // A full tap target.
    expect(tester.getSize(pill).height, greaterThanOrEqualTo(44));
    await tester.tap(pill);
    await tester.pumpAndSettle();
    expect(find.text('Price grouping'), findsOneWidget);
    for (final g in ['0.20', '0.50', '1.00']) {
      expect(find.bySemanticsLabel('Group by $g'), findsOneWidget);
    }
    await tester.tap(find.bySemanticsLabel('Group by 1.00'));
    await tester.pumpAndSettle();
    expect(picked, 3);
    expect(find.text('Price grouping'), findsNothing);
  });

  testWidgets('a book with nothing to choose has a plain pill', (tester) async {
    await _pump(tester);
    await tester.tap(find.bySemanticsLabel('Grouping 0.10'));
    await tester.pumpAndSettle();
    expect(find.text('Price grouping'), findsNothing);
  });

  testWidgets('the demo book regroups when a grouping is picked', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(402, 900) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: BookPanel(ticker: 'ETH')),
        ),
      ),
    );
    final before = tester.widget<BookTable>(find.byType(BookTable)).book;
    final groupings = before.summary!.groupings;
    expect(groupings, hasLength(bookGroupings.length));
    await tester.tap(find.bySemanticsLabel('Grouping ${groupings.first}'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Group by ${groupings.last}'));
    await tester.pumpAndSettle();
    final after = tester.widget<BookTable>(find.byType(BookTable)).book;
    expect(after.summary!.tick, groupings.last);
    expect(find.bySemanticsLabel('Grouping ${groupings.last}'), findsOneWidget);
    // Coarser steps: no more levels than before, and the spread unchanged.
    expect(after.bids.length, lessThanOrEqualTo(before.bids.length));
    expect(after.summary!.spreadAbs, before.summary!.spreadAbs);
  });
}
