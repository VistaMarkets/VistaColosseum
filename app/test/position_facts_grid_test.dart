import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/live/live_feed.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_mock.dart';
import 'package:vista_colosseum/features/portfolio/position_sheet.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'trader_record_test.dart' show pumpApp;

/// The position sheet's figures: Size and Margin side by side, Mark and
/// Entry price under them, then Liquidation beside Take profit / Stop
/// loss, each label over its figure.
void main() {
  setUp(Scenario.reset);

  testWidgets(
    'size, margin, mark and entry price sit two by two, liquidation and the exits under them',
    (tester) async {
      await pumpApp(
        tester,
        home: Scaffold(
          body: PositionSheet(position: PortfolioMock.positions.first),
        ),
        size: const Size(402, 1200),
      );
      expect(tester.takeException(), isNull);
      Offset at(String label) => tester.getTopLeft(find.text(label));
      final size = at('Size');
      final margin = at('Margin');
      final mark = at('Mark price');
      final entry = at('Entry price');

      // Side by side in each row, the second column to the right.
      expect(margin.dy, size.dy);
      expect(margin.dx, greaterThan(size.dx + 100));
      expect(entry.dy, mark.dy);
      expect(entry.dx, margin.dx);
      // One column under the other.
      expect(mark.dx, size.dx);
      expect(mark.dy, greaterThan(size.dy));

      // Each label over its figure, in the same column.
      final marginValue = tester.getTopLeft(
        find.text(formatCents(PortfolioMock.positions.first.marginCents)),
      );
      expect(marginValue.dx, margin.dx);
      expect(marginValue.dy, greaterThan(margin.dy));

      // The third row: Liquidation, and beside it both exits in one cell,
      // their figures under their names, with no steppers.
      final liq = at('Liquidation price');
      final exits = at('Take profit / Stop loss');
      expect(liq.dx, size.dx);
      expect(liq.dy, greaterThan(mark.dy));
      expect(exits.dy, liq.dy);
      expect(exits.dx, margin.dx);
      final figures = tester.getTopLeft(find.text(r'$2,990 / $2,845'));
      expect(figures.dx, margin.dx);
      expect(figures.dy, greaterThan(exits.dy));
      expect(find.text('EXITS'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('^(Raise|Lower) ')), findsNothing);
    },
  );
}
