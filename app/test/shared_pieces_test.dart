// The redesign's shared pieces (rollout plan S4, S5): skeletons, the empty
// and error state, receipt rows and the verdict stamp. Layout across sizes
// is covered by phone_sizes_test ("Shared pieces"); this file checks what
// each one promises.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';

Future<void> _pump(WidgetTester t, Widget child, {double width = 402}) async {
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, child: child),
        ),
      ),
    ),
  );
}

void main() {
  group('VistaEmptyState', () {
    testWidgets('the action is the screen’s main action: a Paper pill', (
      t,
    ) async {
      var tapped = 0;
      await _pump(
        t,
        VistaEmptyState(
          message: 'No open positions',
          detail: 'Take the other side of a call to start one',
          actionLabel: 'See open challenges',
          onAction: () => tapped++,
        ),
      );
      final pill = t.widget<VistaPillButton>(find.byType(VistaPillButton));
      expect(pill.variant, VistaPillVariant.accent);
      await t.tap(find.text('See open challenges'));
      expect(tapped, 1);
    });

    testWidgets('an empty with nowhere to point has no button', (t) async {
      await _pump(
        t,
        const VistaEmptyState(
          message: 'Nothing yet',
          detail: 'Follows, replies and results show up here',
        ),
      );
      expect(find.text('Nothing yet'), findsOneWidget);
      expect(find.byType(VistaPillButton), findsNothing);
    });

    testWidgets('the error type names what failed and offers Retry', (t) async {
      var retried = 0;
      await _pump(
        t,
        VistaEmptyState.error(what: 'markets', onRetry: () => retried++),
      );
      expect(find.text('Couldn’t load markets'), findsOneWidget);
      expect(find.text('Check your connection and try again'), findsOneWidget);
      await t.tap(find.text('Retry'));
      expect(retried, 1);
    });
  });

  group('skeletons', () {
    testWidgets('each reads as one Loading, not a row of boxes', (t) async {
      final handle = t.ensureSemantics();
      await _pump(
        t,
        const SingleChildScrollView(
          child: Column(
            children: [
              VistaSkeletonList(count: 3, label: 'Loading markets'),
              VistaSkeletonCallCard(chartHeight: 120),
              VistaSkeletonProfileHeader(bannerHeight: 120),
            ],
          ),
        ),
      );
      expect(find.bySemanticsLabel('Loading markets'), findsOneWidget);
      expect(find.bySemanticsLabel('Loading calls'), findsOneWidget);
      expect(find.bySemanticsLabel('Loading profile'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('they hold still, so a screen that shows one settles', (
      t,
    ) async {
      await _pump(t, const VistaSkeletonCallCard());
      // pumpAndSettle throws if anything is still animating.
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });

    testWidgets('a list row skeleton is a real row’s height', (t) async {
      await _pump(t, const VistaSkeletonRow());
      expect(t.getSize(find.byType(VistaSkeletonRow)).height, 62);
    });
  });

  group('receipt rows', () {
    testWidgets('label, leader, value on one line when they fit', (t) async {
      await _pump(
        t,
        const VistaReceiptRow(label: 'Your side', value: 'Bull'),
        width: 331,
      );
      expect(find.text('YOUR SIDE'), findsOneWidget);
      expect(find.byType(VistaDottedLeader), findsOneWidget);
      expect(
        t.getTopLeft(find.text('Bull')).dy,
        lessThan(t.getBottomLeft(find.text('YOUR SIDE')).dy),
      );
    });

    testWidgets('a value too long for the line wraps under the label, '
        'never cut', (t) async {
      await _pump(
        t,
        const VistaReceiptRow(
          label: 'Settled at',
          value: r'$70,412.80  Thu 23:59  (Pyth, slot 312445901)',
        ),
        width: 200,
      );
      expect(t.takeException(), isNull);
      expect(find.byType(VistaDottedLeader), findsNothing);
      expect(
        t.getTopLeft(find.textContaining(r'$70,412.80')).dy,
        greaterThanOrEqualTo(t.getBottomLeft(find.text('SETTLED AT')).dy),
      );
    });

    testWidgets('reads as one fact', (t) async {
      final handle = t.ensureSemantics();
      await _pump(
        t,
        const VistaReceiptRow(label: 'Traders', value: '128 Bull / 76 Bear'),
      );
      expect(
        find.bySemanticsLabel('Traders, 128 Bull / 76 Bear'),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('widget cards', () {
    testWidgets('a pair is two equal halves, 12 apart, the same height', (
      t,
    ) async {
      await _pump(
        t,
        const VistaWidgetPair(
          left: VistaWidgetCard(
            label: 'Your calls',
            child: VistaWidgetFigure(
              value: '74%',
              unit: 'right',
              detail: '39 of 53 settled',
            ),
          ),
          right: VistaWidgetCard(
            label: 'Network',
            child: VistaWidgetFigure(value: '1,204'),
          ),
        ),
        width: 370,
      );
      final cards = find.byType(VistaWidgetCard);
      final a = t.getRect(cards.at(0)), b = t.getRect(cards.at(1));
      expect(a.width, 179);
      expect(b.width, 179);
      expect(b.left - a.right, 12);
      expect(a.height, b.height);
      expect(a.height, greaterThanOrEqualTo(VistaWidgetCard.minHeight));
      expect(find.text('YOUR CALLS'), findsOneWidget);
    });

    testWidgets('an empty widget says so and where to go, never a zero', (
      t,
    ) async {
      var opened = 0;
      await _pump(
        t,
        VistaWidgetCard.empty(
          label: 'Your calls',
          line: 'No calls yet',
          action: 'Make a call',
          onTap: () => opened++,
        ),
        width: 179,
      );
      expect(find.text('No calls yet'), findsOneWidget);
      expect(find.textContaining('0'), findsNothing);
      await t.tap(find.text('No calls yet'));
      expect(opened, 1);
    });

    testWidgets('a long figure scales down on a 146-wide card instead of '
        'overflowing', (t) async {
      await _pump(
        t,
        const VistaWidgetCard(
          label: 'Biggest market',
          child: VistaWidgetFigure(value: r'$38,204,117.50', unit: 'cap'),
        ),
        width: 146,
      );
      expect(t.takeException(), isNull);
    });
  });
}
