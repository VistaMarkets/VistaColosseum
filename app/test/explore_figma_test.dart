import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/calls/take_post.dart';
import 'package:vista_colosseum/features/trade/caller_thread.dart'
    show CallerFace, CallOrderCard;
import 'package:vista_colosseum/charting/dot_matrix_chart.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/markets/explore_feeds.dart';
import 'package:vista_colosseum/features/markets/explore_markets.dart';
import 'package:vista_colosseum/features/markets/explore_screen.dart';
import 'package:vista_colosseum/features/markets/market_chart_card.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/features/watchlist/edit_favorites_screen.dart';
import 'package:vista_colosseum/features/watchlist/watchlist_state.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'trader_record_test.dart' show pumpApp;

/// Explore against the done section's frames: the Favorites card (120:2290),
/// search (503:5878, 503:6124) and Edit favorites (248:4277).
void main() {
  tearDown(Scenario.reset);

  testWidgets(
    'the three Figma categories share the header and open their sections',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(
        tester,
        home: const Scaffold(body: ExploreScreen()),
        size: const Size(402, 1400),
      );
      final tabs = find.byType(VistaTitleTabs);
      expect(tester.widget<VistaTitleTabs>(tabs).labels, [
        'For you',
        'Assets',
        'Traders',
      ]);
      expect(find.text('Search assets and traders'), findsOneWidget);
      expect(find.text('Most called'), findsOneWidget);
      expect(find.text('Trending assets'), findsOneWidget);
      expect(find.text('Active trader markets'), findsOneWidget);
      expect(find.text('Calls from people you follow'), findsOneWidget);
      // The followed calls are the profile's call cards, not plain rows
      // (owner, 2026-12-02).
      final followed = find.byType(ExploreFollowedCalls);
      expect(
        find.descendant(of: followed, matching: find.byType(TakePost)),
        findsWidgets,
      );
      expect(
        find.descendant(of: followed, matching: find.byType(CallOrderCard)),
        findsWidgets,
      );

      await tester.tap(find.text('View all'));
      await tester.pumpAndSettle();
      expect(tester.widget<VistaTitleTabs>(tabs).selectedIndex, 2);
      expect(find.text('By market cap'), findsOneWidget);
      expect(find.text('Most called'), findsNothing);

      await tester.tap(find.bySemanticsLabel('Assets'));
      await tester.pumpAndSettle();
      expect(find.text('Market movers'), findsOneWidget);
      expect(find.text('Open interest'), findsOneWidget);
      expect(find.text('Calls from people you follow'), findsOneWidget);

      final solana = find.byWidgetPredicate(
        (widget) => widget is ExploreAssetRow && widget.market.id == 'SOL',
      );
      await tester.tap(solana);
      await tester.pumpAndSettle();
      expect(
        tester.widget<AssetTradeScreen>(find.byType(AssetTradeScreen)).ticker,
        'SOL',
      );
      semantics.dispose();
    },
  );

  for (final width in [320.0, 402.0]) {
    testWidgets(
      'Explore’s three categories fit a ${width.toInt()}-point phone',
      (tester) async {
        final semantics = tester.ensureSemantics();
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpApp(
          tester,
          home: const Scaffold(body: ExploreScreen()),
          size: Size(width, 874),
        );
        for (final category in ['For you', 'Assets', 'Traders']) {
          await tester.tap(find.bySemanticsLabel(category));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: category);
        }
        semantics.dispose();
      },
    );
  }

  Future<void> openSearch(WidgetTester tester) async {
    await pumpApp(tester, home: const Scaffold(body: ExploreScreen()));
    await tester.tap(find.bySemanticsLabel('Search'));
    await tester.pumpAndSettle();
  }

  testWidgets('search lists every asset and trader market with its '
      'picture, name, line and price, and scrolling keeps it open', (
    tester,
  ) async {
    await openSearch(tester);
    final rows = tester
        .widgetList<ExploreSearchRow>(find.byType(ExploreSearchRow))
        .toList();
    expect(rows.where((r) => !r.trader), isNotEmpty);
    // A trader market's row, under the assets.
    final orion = find.byWidgetPredicate(
      (w) => w is ExploreSearchRow && w.trader && w.market.id == 'Orion',
    );
    await tester.scrollUntilVisible(
      orion,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    for (final what in [
      find.text('Orion'),
      find.text('Trader market'),
      find.byType(MarketLineChart),
    ]) {
      expect(find.descendant(of: orion, matching: what), findsWidgets);
    }
    // The keyboard went with the scroll; the results did not.
    expect(find.byType(ExploreSearchRow), findsWidgets);
    expect(find.text('Cancel'), findsOneWidget);
    final eth = find.byWidgetPredicate(
      (w) => w is ExploreSearchRow && w.market.id == 'ETH',
    );
    await tester.scrollUntilVisible(
      eth,
      -200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(
      find.descendant(of: eth, matching: find.text('Asset · ETH')),
      findsOneWidget,
    );
  });

  testWidgets('Market movers and the trader rows each draw the market\'s '
      'line, as Trending assets does', (tester) async {
    await pumpApp(
      tester,
      home: const Scaffold(body: ExploreScreen()),
      size: const Size(402, 2400),
    );
    Finder lineIn(Finder row) =>
        find.descendant(of: row, matching: find.byType(MarketLineChart));

    await tester.tap(find.bySemanticsLabel('Assets'));
    await tester.pumpAndSettle();
    final movers = find.byType(ExploreAssetRow);
    expect(movers, findsWidgets);
    for (var i = 0; i < tester.widgetList(movers).length; i++) {
      expect(lineIn(movers.at(i)), findsOneWidget);
    }

    await tester.tap(find.bySemanticsLabel('Traders'));
    await tester.pumpAndSettle();
    for (final sub in [r'$41.2M cap', 'Largest 24h gain']) {
      final row = find.ancestor(
        of: find.text(sub),
        matching: find.byType(VistaPressable),
      );
      expect(lineIn(row.first), findsOneWidget, reason: sub);
    }
    // Under "Standouts in the past 24h", the volume line drops its own
    // "in 24h" so it fits beside the line.
    expect(find.textContaining('traded in 24h'), findsNothing);
    expect(find.textContaining(RegExp(r'^\$[\d.]+M traded$')), findsOneWidget);
  });

  for (final width in [320.0, 402.0]) {
    testWidgets('Assets and Traders fit a ${width.toInt()}-point phone at '
        '1.3x text with their lines', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpApp(
        tester,
        home: const Scaffold(body: ExploreScreen()),
        size: Size(width, 874),
      );
      for (final tab in ['Assets', 'Traders']) {
        await tester.tap(find.bySemanticsLabel(tab));
        await tester.pumpAndSettle();
        expect(find.byType(MarketLineChart), findsWidgets);
        expect(tester.takeException(), isNull, reason: tab);
      }
    });

    testWidgets('search results fit a ${width.toInt()}-point phone at 1.3x '
        'text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpApp(
        tester,
        home: const Scaffold(body: ExploreScreen()),
        size: Size(width, 874),
      );
      await tester.tap(find.bySemanticsLabel('Search'));
      await tester.pumpAndSettle();
      expect(find.byType(ExploreSearchRow), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('search shows a clear button once there is a query, and '
      'clearing brings the rows back', (tester) async {
    final semantics = tester.ensureSemantics();
    await openSearch(tester);
    // Straight into typing: the field has the keyboard, and the results are
    // the markets themselves, with no detour to another page.
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
      isTrue,
    );
    expect(find.text('Browse all markets'), findsNothing);
    expect(find.bySemanticsLabel('Clear search'), findsNothing);
    final all = tester.widgetList(find.byType(ExploreSearchRow)).length;
    expect(all, greaterThan(0));

    await tester.enterText(find.byType(TextField), 'zzq');
    await tester.pumpAndSettle();
    expect(find.text('No matches'), findsOneWidget);
    expect(tester.widget<Text>(find.text('No matches')).style, noMatchesStyle);
    expect(find.byType(ExploreSearchRow), findsNothing);

    // Its own node, the size of its tap target.
    expect(
      tester.getSize(find.bySemanticsLabel('Clear search')),
      const Size.square(VistaSize.tapTarget),
    );
    await tester.tap(find.bySemanticsLabel('Clear search'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    expect(find.text('No matches'), findsNothing);
    expect(find.byType(ExploreSearchRow), findsNWidgets(all));
    expect(find.bySemanticsLabel('Clear search'), findsNothing);
    // The keyboard stays up for the next query.
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
      isTrue,
    );
    semantics.dispose();
  });

  testWidgets('the search field is Figma\'s 44 pill, with Cancel in Paper', (
    tester,
  ) async {
    await openSearch(tester);
    expect(
      tester.getSize(find.byType(VistaSearchField)).height,
      VistaSearchField.height,
    );
    expect(
      tester.widget<Text>(find.text('Cancel')).style!.color,
      VistaColors.textPrimary,
    );
  });

  testWidgets('Edit favorites: centred title, Paper stars, and Back at the '
      'foot that leaves', (tester) async {
    WatchlistState.assets.value = const ['BTC', 'ETH', 'SOL'];
    await pumpApp(
      tester,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () =>
                  Navigator.of(context)
                      .push(EditFavoritesScreen.route(traders: false)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(VistaTitleBar), findsOneWidget);
    expect(find.text('Favorite markets'), findsOneWidget);
    final stars = tester
        .widgetList<VistaStarButton>(find.byType(VistaStarButton))
        .toList();
    expect(stars, hasLength(3));
    expect(
      stars.map((s) => s.starredColor),
      everyElement(VistaColors.textPrimary),
    );
    // The detail line: the price, then the open interest.
    expect(find.textContaining(RegExp(r'^\$[\d,.]+ {4}OI ')), findsNWidgets(3));

    await tester.tap(find.widgetWithText(VistaPrimaryButton, 'Back'));
    await tester.pumpAndSettle();
    expect(find.byType(EditFavoritesScreen), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('Most called pins each caller on the line where they called, '
      'as the trade page does', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(
      tester,
      home: const Scaffold(body: ExploreScreen()),
      size: const Size(402, 1400),
    );
    // The window fits the calls (ETH's go back 3h), not a fixed 48h.
    expect(find.text('6h ago'), findsOneWidget);
    expect(find.text('3h ago'), findsOneWidget);

    Finder pin(String label) => find.bySemanticsLabel(label);
    final chart = find.byType(VistaDotMatrixChart).first;
    final box = tester.getRect(chart);
    final values = tester.widget<VistaDotMatrixChart>(chart).values;
    final (points, _) = DotMatrixChartPainter.layout(
      values,
      values.first,
      box.size,
      DotMatrixStyle.portfolio,
    );
    double lineAt(double x) {
      for (var i = 1; i < points.length; i++) {
        final a = points[i - 1], b = points[i];
        if (x <= b.dx) return a.dy + (b.dy - a.dy) * (x - a.dx) / (b.dx - a.dx);
      }
      return points.last.dy;
    }

    // Oldest to newest, left to right, each face on the line (to a
    // pixel; one near an edge is kept whole inside the chart).
    final order = [
      "orbit.eth's long call, 3h ago",
      "maya.eth's long call, 2h ago",
      "lunaq's long call, 40m ago",
    ];
    var lastX = -1.0;
    for (final label in order) {
      final c = tester.getCenter(pin(label)) - box.topLeft;
      expect(c.dx, greaterThan(lastX), reason: label);
      expect(c.dy, closeTo(lineAt(c.dx), 1), reason: label);
      lastX = c.dx;
    }
    // Each face wears its side's ring, as on the trade page.
    final rings = tester.widgetList<CallerFace>(find.byType(CallerFace));
    expect(rings.every((f) => f.ring), isTrue);
    expect(rings.firstWhere((f) => f.handle == 'vega').side, TradeSide.short);

    // A face opens that caller's play.
    await tester.tap(pin("orbit.eth's long call, 3h ago"));
    await tester.pumpAndSettle();
    expect(find.text("orbit.eth's call"), findsOneWidget);
    semantics.dispose();
  });
}
