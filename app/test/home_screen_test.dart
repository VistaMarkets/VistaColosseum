import 'dart:async';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/app_shell.dart';
import 'package:vista_colosseum/features/share/share_market_card.dart';
import 'package:vista_colosseum/features/trade/caller_thread.dart';
import 'package:vista_colosseum/features/notifications/notifications_screen.dart';
import 'package:vista_colosseum/features/profile/edit_profile_screen.dart';
import 'package:vista_colosseum/charting/charting.dart';
import 'package:vista_colosseum/core/numeric/decimal_ops.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/account/account_state.dart';
import 'package:vista_colosseum/features/account/account_top_bar.dart';
import 'package:vista_colosseum/features/home/home_screen.dart';
import 'package:vista_colosseum/features/home/mock_trade_idea.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_pager.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_screen.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_widgets.dart';
import 'package:vista_colosseum/features/calls/calls_store.dart';
import 'package:vista_colosseum/features/calls/call_card.dart';
import 'package:vista_colosseum/features/calls/call_position_preview.dart';
import 'package:vista_colosseum/features/calls/take.dart';
import 'package:vista_colosseum/features/home/home_feed.dart';
import 'package:vista_colosseum/features/live/live_feed.dart';
import 'package:vista_colosseum/features/profile/profile_screen.dart';
import 'package:vista_colosseum/features/profile/trader_profile.dart';
import 'package:vista_colosseum/features/portfolio/trade_history.dart';
import 'package:vista_colosseum/features/invite/invite_sheet.dart';
import 'package:vista_colosseum/features/profile/receipts_screen.dart';
import 'package:vista_colosseum/features/portfolio/position_sheet.dart';
import 'package:vista_colosseum/features/portfolio/positions_state.dart';
import 'package:vista_colosseum/features/people/follow_state.dart';
import 'package:vista_colosseum/features/people/people_screen.dart';
import 'package:vista_colosseum/features/settings/settings_screen.dart';
import 'package:vista_colosseum/features/settings/settings_state.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/features/trade/candle_chart.dart';
import 'package:vista_colosseum/features/live/market_prices.dart';
import 'package:vista_colosseum/features/home/replay_script.dart';
import 'package:vista_colosseum/features/markets/markets_mock.dart';
import 'package:vista_colosseum/features/market/trader_market_screen.dart';
import 'package:vista_colosseum/features/markets/explore_feeds.dart';
import 'package:vista_colosseum/features/markets/explore_screen.dart';
import 'package:vista_colosseum/features/markets/trader_standing.dart';
import 'package:vista_colosseum/features/trade/trade_mock.dart';
import 'package:vista_colosseum/features/trade/order_ticket.dart';
import 'package:vista_colosseum/features/trade/caller_play_screen.dart';
import 'package:vista_colosseum/features/home/trade_idea_card.dart';
import 'package:vista_colosseum/features/share/share_call_card.dart';
import 'package:vista_colosseum/features/market/your_market_screen.dart';
import 'package:vista_colosseum/features/simulation/simulation_indicator.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/features/trade/order_filled_sheet.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'share_capture.dart';

/// Portfolio balance in the swipeable pager (the top bar repeats it).
Finder get pagerBalance => find.descendant(
  of: find.byType(PortfolioPager),
  matching: find.text(r'$12,480.00'),
);

/// Scrolls Portfolio until [f] is built and on screen: its lower widgets
/// aren't built until they near the screen.
Future<void> revealOnPortfolio(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(
    f,
    200,
    scrollable: find
        .descendant(
          of: find.byType(PortfolioScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}

/// Portfolio's Network card (Figma done 103:2042), which opens Followers.
Future<void> tapNetwork(WidgetTester tester) async {
  final card = find.bySemanticsLabel(RegExp(r'^Network\.'));
  await revealOnPortfolio(tester, card);
  await tester.tap(card);
}

/// Portfolio's live market card, which opens Your market.
final Finder yourMarketCard = find.bySemanticsLabel(RegExp(r'^Your market,'));

/// Settings, pushed from Portfolio. The way there, Notifications' gear,
/// has its own test.
Future<void> pushSettings(WidgetTester tester) async {
  unawaited(
    Navigator.of(tester.element(find.byType(PortfolioScreen)))
        .push(SettingsScreen.route()),
  );
  await tester.pumpAndSettle();
}

/// Every position, order and closed trade: Positions' "See all ›".
Future<void> openLists(WidgetTester tester, String tab) async {
  // Positions' See all; Pending orders has its own under it.
  final all = find.bySemanticsLabel('See all').first;
  await revealOnPortfolio(tester, all);
  await tester.tap(all);
  await tester.pumpAndSettle();
  await tester.tap(find.text(tab).last);
  await tester.pumpAndSettle();
}

/// The breakout label is the last event the trace reaches.
Finder get breakoutLabel => find.text(r'Broke $2,950');

/// Phone sizes (logical px) and safe-area insets the Home screen must fit.
const phones = <String, (Size, EdgeInsets)>{
  'small Android 360x640': (Size(360, 640), EdgeInsets.only(top: 24)),
  'iPhone SE 375x667': (Size(375, 667), EdgeInsets.only(top: 20)),
  'iPhone 15 393x852': (Size(393, 852), EdgeInsets.only(top: 59, bottom: 34)),
  'Pixel 7 412x915': (Size(412, 915), EdgeInsets.only(top: 24, bottom: 24)),
  'iPhone 15 Pro Max 430x932': (
    Size(430, 932),
    EdgeInsets.only(top: 59, bottom: 34),
  ),
};

/// A profile's Follow / Following pill (beside the name).
Finder profileFollow() => find.byWidgetPredicate(
  (w) =>
      w is Semantics &&
      w.properties.toggled != null &&
      (w.properties.label == 'Follow' || w.properties.label == 'Following'),
);

Future<void> _loadFonts() async {
  // The text face and its fixed-width-digit twin for numbers.
  for (final family in ['OpenRunde', 'OpenRundeTabular']) {
    final loader = FontLoader(family);
    for (final w in ['Regular', 'Medium', 'Semibold', 'Bold']) {
      final bytes = File('assets/fonts/$family-$w.otf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

/// Fields outlined in red (a refused order pointing at them) inside [of].
Finder redFields(Type of) => find.descendant(
  of: find.byType(of),
  matching: find.byWidgetPredicate(
    (w) =>
        w is AnimatedContainer &&
        w.decoration is BoxDecoration &&
        ((w.decoration! as BoxDecoration).border as Border?)?.top.color ==
            VistaColors.short,
  ),
);

/// Opens Explore's search (the bar on Explore) and taps [ticker]'s result.
Future<void> openFromExploreSearch(WidgetTester tester, String ticker) async {
  await tester.tap(find.bySemanticsLabel('Search'));
  await tester.pumpAndSettle();
  await tester.tap(exploreSearchRow(ticker));
  await tester.pumpAndSettle();
}

/// [ticker]'s row in Explore's search results.
Finder exploreSearchRow(String ticker) => find.byWidgetPredicate(
  (w) => w is ExploreSearchRow && w.market.id == ticker,
);

/// The simulated pill's label.
final pill = RegExp(r'^Simulated · fixture-v1');

/// The pill is on screen, on top, and covers none of [targets].
void expectPillClear(WidgetTester tester, Finder targets) {
  final badge = find.bySemanticsLabel(pill);
  expect(badge.hitTestable(), findsOneWidget);
  expect(targets, findsWidgets);
  final rect = tester.getRect(badge);
  for (var i = 0; i < targets.evaluate().length; i++) {
    final target = tester.getRect(targets.at(i));
    expect(rect.overlaps(target), isFalse, reason: '$rect covers $target');
  }
}

void main() {
  setUpAll(_loadFonts);
  // Most screens assume the user already has a market; the make-a-market
  // group below starts without one.
  // Scenario.reset() puts back the follows, positions, orders, likes and
  // watchlist, and with a market lists the seeded $MAYA (with its cap
  // history); the stores outside Scenario reset here.
  setUp(() {
    Scenario.reset(withMarket: true);
    TakeLikes.reset();
    CallsStore.reset();
    SettingsState.reset();
    ProfileEdits.reset();
    Notifications.reset();
    TradeHistory.reset();
  });

  for (final MapEntry(key: name, value: (size, padding)) in phones.entries) {
    testWidgets('Home renders without overflow on $name', (tester) async {
      tester.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3
        ..padding = FakeViewPadding(
          top: padding.top * 3,
          bottom: padding.bottom * 3,
        );
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();

      // Layout overflows surface as exceptions in widget tests.
      expect(tester.takeException(), isNull);
      expect(find.text('Following'), findsOneWidget);
      expect(find.text('Details'), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);
    });
  }

  for (final MapEntry(key: name, value: (size, padding)) in phones.entries) {
    testWidgets('Portfolio renders without overflow on $name', (tester) async {
      tester.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3
        ..padding = FakeViewPadding(
          top: padding.top * 3,
          bottom: padding.bottom * 3,
        );
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Account'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(pagerBalance, findsOneWidget);
      // Last position is reachable by scrolling on short phones.
      await tester.ensureVisible(find.text('0xreal'));
      await tester.pumpAndSettle();
      expect(find.text('0xreal').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('Portfolio survives 1.3x text scaling on the smallest phone', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 640) * 3
      ..devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0; // clamped to 1.3
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Account'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('Home survives 1.3x text scaling on the smallest phone', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 640) * 3
      ..devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0; // clamped to 1.3
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  group('chart replay', () {
    Future<void> pumpPhone(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(402, 874) * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
    }

    testWidgets('traces on open, then holds the finished design', (
      tester,
    ) async {
      await pumpPhone(tester);
      await tester.pump(const Duration(milliseconds: 300));
      expect(breakoutLabel, findsNothing); // tip hasn't reached it yet

      await tester.pumpAndSettle();
      expect(breakoutLabel, findsOneWidget);
      expect(find.text('Funding flipped +'), findsOneWidget);
    });

    testWidgets('replays when the next card is swiped into view', (
      tester,
    ) async {
      await pumpPhone(tester);
      await tester.pumpAndSettle();

      await tester.fling(
        find.text('Details').first,
        const Offset(0, -600),
        2000,
      );
      final feed = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      // Step frames until the swipe comes to rest on the next card.
      await tester.pump();
      while (feed.isScrollingNotifier.value) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(milliseconds: 16));
      expect(feed.pixels, closeTo(feed.viewportDimension, 1));
      // The next card is another market, with its own replay story.
      // Home opens on For You.
      final next = HomeFeed.ideaOf(homeFeed[1]);
      expect(next.ticker, isNot(HomeFeed.ideaOf(homeFeed.first).ticker));
      final payoff = find.text(next.script.events.last.label);
      // Swipe has settled; the new card has only just started tracing.
      expect(payoff.hitTestable(), findsNothing);

      await tester.pumpAndSettle();
      expect(payoff.hitTestable(), findsOneWidget);
    });

    testWidgets('reduced motion shows the finished chart immediately', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await pumpPhone(tester);
      await tester.pump();
      expect(breakoutLabel, findsOneWidget);
    });
  });

  group('home tabs', () {
    Future<void> openHome(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(402, 874) * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
    }

    /// Home's feed pager and the number of pages it holds.
    PageView feed(WidgetTester tester) => tester.widget<PageView>(
      find
          .descendant(
            of: find.byType(HomeScreen),
            matching: find.byType(PageView),
          )
          .first,
    );
    int? pages(WidgetTester tester) =>
        (feed(tester).childrenDelegate as SliverChildBuilderDelegate)
            .childCount;

    /// Home's Following calls: the followed traders' calls, ranked.
    List<Take> following() => HomeFeed.following(homeFeed);

    /// Every call card built on Home.
    Iterable<String> builtCallers(WidgetTester tester) => tester
        .widgetList<TradeIdeaCard>(
          find.descendant(
            of: find.byType(HomeScreen),
            matching: find.byType(TradeIdeaCard),
          ),
        )
        .map((c) => c.idea.callerHandle);

    /// The call card on screen; the pager builds only the settled page.
    TradeIdeaCard onScreen(WidgetTester tester) => tester.widget<TradeIdeaCard>(
      find.descendant(
        of: find.byType(HomeScreen),
        matching: find.byType(TradeIdeaCard),
      ),
    );

    testWidgets('Following shows only calls from followed traders; For You '
        'shows the full feed', (tester) async {
      await openHome(tester);
      // Home opens on For You, the full feed: For You is the selected tab.
      expect(
        tester.getSemantics(find.bySemanticsLabel('For you')),
        isSemantics(isSelected: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Following')),
        isSemantics(isSelected: false),
      );
      expect(pages(tester), homeFeed.length);
      // Leave For You scrolled, so the switch has a page to reset.
      feed(tester).controller!.jumpToPage(3);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Following'));
      await tester.pumpAndSettle();
      final followed = Scenario.followed.value;
      final calls = following();
      // Every trader the seed follows has Home calls, and only theirs show.
      expect(calls.map((c) => c.handle).toSet(), followed);
      expect(pages(tester), calls.length);
      expect(builtCallers(tester), isNotEmpty);
      expect(builtCallers(tester).every(followed.contains), isTrue);
      expect(feed(tester).controller!.page, 0);
      expect(onScreen(tester).idea, HomeFeed.ideaOf(calls.first));
      expect(onScreen(tester).active, isTrue);

      feed(tester).controller!.jumpToPage(2);
      await tester.pumpAndSettle();
      await tester.tap(find.text('For you'));
      await tester.pumpAndSettle();
      expect(pages(tester), homeFeed.length);
      expect(feed(tester).controller!.page, 0);
      expect(onScreen(tester).idea, HomeFeed.ideaOf(homeFeed.first));
      expect(onScreen(tester).active, isTrue);
    });

    testWidgets('unfollowing everyone empties Following into the empty '
        'state', (tester) async {
      await openHome(tester);
      await tester.tap(find.text('Following'));
      await tester.pumpAndSettle();
      for (final h in Scenario.followed.value.toList()) {
        Scenario.toggleFollow(h);
      }
      await tester.pumpAndSettle();
      // Figma 506:6091: Following's own empty state, leading to People.
      expect(find.text('You’re not following anyone'), findsOneWidget);
      expect(
        find.text('Follow callers to see their calls here'),
        findsOneWidget,
      );
      await tester.tap(find.text('Find people'));
      await tester.pumpAndSettle();
      expect(AppShell.tab.value, AppShell.people);
      AppShell.tab.value = 0;
      await tester.pumpAndSettle();

      await tester.tap(find.text('For you'));
      await tester.pumpAndSettle();
      expect(find.text('You’re not following anyone'), findsNothing);
      expect(pages(tester), homeFeed.length);
    });

    testWidgets('unfollowing the caller on screen leaves a live card in '
        'Following', (tester) async {
      await openHome(tester);
      await tester.tap(find.text('Following'));
      await tester.pumpAndSettle();
      // Unfollow the last call's caller from their profile.
      final last = following().last;
      feed(tester).controller!.jumpToPage(following().length - 1);
      await tester.pumpAndSettle();
      expect(onScreen(tester).idea.callerHandle, last.handle);
      await tester.tap(find.text(last.handle).first);
      await tester.pumpAndSettle();
      await tester.tap(profileFollow());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();

      final calls = following();
      expect(calls.map((c) => c.handle), isNot(contains(last.handle)));
      expect(pages(tester), calls.length);
      expect(feed(tester).controller!.page, 0);
      expect(onScreen(tester).idea, HomeFeed.ideaOf(calls.first));
      expect(onScreen(tester).active, isTrue);
    });

    testWidgets('a follow made elsewhere appears in Following', (tester) async {
      await openHome(tester);
      await tester.tap(find.text('Following'));
      await tester.pumpAndSettle();
      expect(builtCallers(tester), isNot(contains('kaito.eth')));
      feed(tester).controller!.jumpToPage(1);
      await tester.pumpAndSettle();

      // Follow kaito.eth from their profile, the page a caller name opens.
      Navigator.of(tester.element(find.byType(HomeScreen)))
          .push(ProfileScreen.route('kaito.eth'));
      await tester.pumpAndSettle();
      await tester.tap(profileFollow());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();

      final calls = following();
      expect(calls.map((c) => c.handle), contains('kaito.eth'));
      expect(pages(tester), calls.length);
      // Following starts again at its first card, kaito.eth's, and plays it.
      expect(calls.first.handle, 'kaito.eth');
      expect(feed(tester).controller!.page, 0);
      expect(onScreen(tester).idea, HomeFeed.ideaOf(calls.first));
      expect(onScreen(tester).active, isTrue);
    });

    testWidgets('a follow made from For You leaves its card playing', (
      tester,
    ) async {
      await openHome(tester);
      // For You, on the first later card by someone the seed does not
      // follow.
      final page = [
        for (final (i, item) in homeFeed.indexed)
          if (i > 0 && !Scenario.followed.value.contains(item.handle)) i,
      ].first;
      final card = HomeFeed.ideaOf(homeFeed[page]);
      feed(tester).controller!.jumpToPage(page);
      await tester.pumpAndSettle();
      expect(onScreen(tester).idea, card);

      // Follow them from their profile, the page the caller name opens.
      await tester.tap(find.text(card.callerHandle).first);
      await tester.pumpAndSettle();
      await tester.tap(profileFollow());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();

      expect(Scenario.followed.value, contains(card.callerHandle));
      // For You ignores follows: the same card stays on screen and plays.
      expect(feed(tester).controller!.page, page);
      expect(onScreen(tester).idea, card);
      expect(onScreen(tester).active, isTrue);
    });
  });

  group('portfolio pager', () {
    Future<void> openWallet(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(402, 874) * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Account'));
      await tester.pumpAndSettle();
    }

    double opacityOf(WidgetTester tester, String text) => tester
        .widget<Opacity>(
          find
              .ancestor(of: find.text(text), matching: find.byType(Opacity))
              .first,
        )
        .opacity;

    const portfolio = r'$12,480.00';
    const market = r'$44.0M';

    testWidgets('swiping the chart moves to the market cap and back', (
      tester,
    ) async {
      await openWallet(tester);
      expect(opacityOf(tester, portfolio), 1);
      expect(opacityOf(tester, market), 0);
      expect(find.text(r'$MAYA MARKET CAP'), findsOneWidget);

      // Mid-drag: both pages partly visible, following the finger.
      final chart = tester.getCenter(pagerBalance) + const Offset(0, 150);
      final gesture = await tester.startGesture(chart);
      await gesture.moveBy(const Offset(-40, 0));
      await gesture.moveBy(const Offset(-100, 0));
      await tester.pump();
      expect(opacityOf(tester, portfolio), inExclusiveRange(0, 1));
      expect(opacityOf(tester, market), inExclusiveRange(0, 1));

      // Released past halfway: settles on the market.
      await gesture.moveBy(const Offset(-120, 0));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(opacityOf(tester, portfolio), 0);
      expect(opacityOf(tester, market), 1);

      // Swipe back.
      await tester.flingFrom(chart, const Offset(200, 0), 1000);
      await tester.pumpAndSettle();
      expect(opacityOf(tester, portfolio), 1);
      expect(opacityOf(tester, market), 0);
    });

    testWidgets('a short drag snaps back to where it started', (tester) async {
      await openWallet(tester);
      final chart = tester.getCenter(pagerBalance) + const Offset(0, 150);
      final gesture = await tester.startGesture(chart);
      await gesture.moveBy(const Offset(-30, 0));
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump(const Duration(milliseconds: 500));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(opacityOf(tester, portfolio), 1);
    });

    testWidgets('a reset that unlists the market returns to My portfolio', (
      tester,
    ) async {
      await openWallet(tester);
      final chart = tester.getCenter(pagerBalance) + const Offset(0, 150);
      await tester.flingFrom(chart, const Offset(-200, 0), 1000);
      await tester.pumpAndSettle();
      expect(opacityOf(tester, market), 1);

      Scenario.reset(withMarket: false); // the fixture starts without one
      await tester.pumpAndSettle();
      expect(opacityOf(tester, portfolio), 1);
      expect(find.bySemanticsLabel('Make a market'), findsOneWidget);
    });

    testWidgets('a change from a zero start shows no percentage', (
      tester,
    ) async {
      Scenario.cashCents.value = 9100; // $91, so the day's +$91 began at 0
      await openWallet(tester);
      expect(find.textContaining('Infinity'), findsNothing);
      expect(find.text(r'▲ $91.00'), findsOneWidget);
    });
  });

  group('your market', () {
    Future<void> openMarket(
      WidgetTester tester,
      Size size,
      EdgeInsets pad,
    ) async {
      tester.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3
        ..padding = FakeViewPadding(top: pad.top * 3, bottom: pad.bottom * 3);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Account'));
      await tester.pumpAndSettle();
      await revealOnPortfolio(tester, yourMarketCard);
      await tester.tap(yourMarketCard);
      await tester.pumpAndSettle();
    }

    testWidgets('opens from Portfolio and goes back', (tester) async {
      await openMarket(tester, const Size(402, 874), EdgeInsets.zero);
      expect(find.text('Market cap'), findsOneWidget);
      expect(find.text('Make a call'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Market cap'), findsNothing);
      expect(find.byType(PortfolioScreen), findsOneWidget);
    });

    for (final MapEntry(key: name, value: (size, padding)) in phones.entries) {
      testWidgets('renders without overflow on $name', (tester) async {
        await openMarket(tester, size, padding);
        expect(tester.takeException(), isNull);
        final scrollable = find
            .descendant(
              of: find.byType(YourMarketScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        final calls = find.text('Calls');
        await tester.scrollUntilVisible(calls, 200, scrollable: scrollable);
        await tester.pumpAndSettle();
        await tester.tap(calls);
        await tester.pumpAndSettle();
        // Last record entry is reachable in Calls.
        final last = find.text(r'ETH reaches $4,000 by Oct 10');
        await tester.scrollUntilVisible(last, 200, scrollable: scrollable);
        await tester.ensureVisible(last);
        await tester.pumpAndSettle();
        expect(
          find.text(r'ETH reaches $4,000 by Oct 10').hitTestable(),
          findsOneWidget,
        );
      });
    }
  });

  group('follow list', () {
    Future<void> openWallet(
      WidgetTester tester, [
      Size size = const Size(402, 874),
      EdgeInsets pad = EdgeInsets.zero,
    ]) async {
      tester.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3
        ..padding = FakeViewPadding(top: pad.top * 3, bottom: pad.bottom * 3);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Account'));
      await tester.pumpAndSettle();
    }

    testWidgets('Followers chip opens Followers; tabs, search, follow', (
      tester,
    ) async {
      await openWallet(tester);
      await tapNetwork(tester);
      await tester.pumpAndSettle();
      expect(find.text('Search followers'), findsOneWidget);
      expect(find.text('sam.sol'), findsOneWidget);

      // Follow toggles locally.
      final zeroReal = find.ancestor(
        of: find.text('0xreal'),
        matching: find.byType(VistaPersonRow),
      );
      await tester.tap(
        find.descendant(of: zeroReal, matching: find.byType(VistaFollowButton)),
      );
      await tester.pump();
      expect(
        tester
            .widget<VistaFollowButton>(
              find.descendant(
                of: zeroReal,
                matching: find.byType(VistaFollowButton),
              ),
            )
            .following,
        isTrue,
      );

      // Search filters by handle.
      await tester.enterText(find.byType(TextField), 'kai');
      await tester.pump();
      expect(find.text('kaito.eth'), findsOneWidget);
      expect(find.text('lunaq'), findsNothing);

      // Switching tab clears the search and shows Following.
      await tester.tap(find.text('Following').first);
      await tester.pumpAndSettle();
      expect(find.text('Search following'), findsOneWidget);
      expect(find.text('orbit.eth'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(PortfolioScreen), findsOneWidget);
    });

    testWidgets('Network opens Followers; its Following tab is one tap on', (
      tester,
    ) async {
      await openWallet(tester);
      await tapNetwork(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Following').first);
      await tester.pumpAndSettle();
      expect(find.text('Search following'), findsOneWidget);
    });

    for (final MapEntry(key: name, value: (size, padding)) in phones.entries) {
      testWidgets('renders without overflow on $name', (tester) async {
        await openWallet(tester, size, padding);
        await tapNetwork(tester);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('profile', () {
    Future<void> setView(
      WidgetTester tester, [
      Size size = const Size(402, 874),
      EdgeInsets pad = EdgeInsets.zero,
    ]) async {
      tester.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3
        ..padding = FakeViewPadding(top: pad.top * 3, bottom: pad.bottom * 3);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
    }

    Future<void> openFromFollowers(WidgetTester tester, String handle) async {
      await tester.tap(find.bySemanticsLabel('Account'));
      await tester.pumpAndSettle();
      await tapNetwork(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text(handle));
      await tester.pumpAndSettle();
    }

    Finder profileList() => find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first;

    Future<void> openTab(WidgetTester tester, String tab) async {
      final label = find.text(tab);
      await tester.scrollUntilVisible(label, 180, scrollable: profileList());
      await tester.pumpAndSettle();
      await tester.tap(label.hitTestable());
      await tester.pumpAndSettle();
    }

    testWidgets('opens from a follower row with their handle', (tester) async {
      await setView(tester);
      await openFromFollowers(tester, 'lunaq');
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.text('@lunaq'), findsOneWidget);
      expect(find.text('L'), findsOneWidget); // avatar initial
      // lunaq is on your Following list, so their profile says so.
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.label == 'Following' &&
              w.properties.toggled == true,
        ),
        findsOneWidget,
      );
      // Their market is one tap away.
      final market = TraderProfile.of('lunaq').market!;
      expect(find.text('Go to \$${market.symbol}'), findsOneWidget);
      expect(find.text(r'BTC reclaims $66,000 by Tue'), findsNothing);

      // What they hold, above the tabs on every one, with their cash
      // (there is no Portfolio tab).
      expect(find.text('Portfolio'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Cash'),
        180,
        scrollable: profileList(),
      );
      expect(
        find.text('Holding now  ${TraderProfile.of('lunaq').holdings.length}'),
        findsOneWidget,
      );

      // Calls: lunaq's own calls, as posts in their thread.
      await openTab(tester, 'Calls');
      final own = CallsStore.all.value.where((t) => t.handle == 'lunaq');
      expect(own, isNotEmpty);
      await tester.scrollUntilVisible(
        find.text(own.last.body),
        200,
        scrollable: profileList(),
      );
      expect(find.byType(ThreadPost), findsWidgets);
      expect(find.text(r'SOL loses $190 by Sep 15'), findsNothing);
    });

    testWidgets('a private account without a market opens the private layout', (
      tester,
    ) async {
      await setView(tester);
      // mirin makes calls and has no market, so is private (owner,
      // 2026-12-01: private or a market, nothing between).
      await openFromFollowers(tester, 'mirin');
      // The same page as anyone's, with Calls only: no market, no Record.
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.text('Private account'), findsOneWidget);
      expect(find.text('Positions are private'), findsOneWidget);
      for (final tab in ['Trades', 'Record', 'Portfolio']) {
        expect(find.text(tab), findsNothing, reason: tab);
      }
      expect(find.textContaining('Holding now'), findsNothing);
      expect(find.textContaining(r'Go to $'), findsNothing);
      expect(find.text('Calls'), findsOneWidget);
      expect(find.text('Make a market'), findsNothing); // only on yours
    });

    testWidgets('nara, who has a market, is public and her Record grades '
        'every call', (tester) async {
      await setView(tester);
      await openFromFollowers(tester, 'nara');
      expect(find.text('Private account'), findsNothing);
      expect(find.text('Positions are private'), findsNothing);
      expect(find.text(r'Go to $NARA'), findsOneWidget);
      // Public: her holdings and the full set of tabs.
      expect(find.textContaining('Holding now'), findsOneWidget);
      await openTab(tester, 'Record');
      expect(find.text('Trades'), findsOneWidget);
      await tester.pumpAndSettle();
      // Her record, from the store: the header counts what it holds.
      final m = Scenario.record('nara');
      expect(m.settled, greaterThan(0));
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is VistaCountStat &&
              w.label == 'Settled' &&
              w.value == '${m.settled}',
        ),
        findsOneWidget,
      );
    });

    for (final MapEntry(key: name, value: (size, padding)) in phones.entries) {
      testWidgets('private profile renders without overflow on $name', (
        tester,
      ) async {
        await setView(tester, size, padding);
        await openFromFollowers(tester, 'mirin');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('Home caller name opens their profile: private, as they '
        'make calls without a market', (tester) async {
      await setView(tester);
      await tester.tap(find.text('kaito.eth'));
      await tester.pumpAndSettle();
      expect(find.text('Private account'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ProfileScreen),
          matching: find.text('kaito.eth'),
        ),
        findsWidgets,
      );
      expect(find.textContaining(r'Go to $'), findsNothing);
    });

    for (final MapEntry(key: name, value: (size, padding)) in phones.entries) {
      testWidgets('renders without overflow on $name', (tester) async {
        await setView(tester, size, padding);
        await openFromFollowers(tester, 'lunaq');
        expect(tester.takeException(), isNull);
        for (final tab in ['Record', 'Calls']) {
          await openTab(tester, tab);
          expect(tester.takeException(), isNull, reason: tab);
        }
        final last = find.text(
          CallsStore.all.value.where((t) => t.handle == 'lunaq').last.body,
        );
        await tester.scrollUntilVisible(last, 200, scrollable: profileList());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(last.hitTestable(), findsOneWidget);
      });
    }
  });

  group('trader market', () {
    Future<void> openMarket(
      WidgetTester tester, [
      Size size = const Size(402, 874),
      EdgeInsets pad = EdgeInsets.zero,
    ]) async {
      tester.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3
        ..padding = FakeViewPadding(top: pad.top * 3, bottom: pad.bottom * 3);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      // A trader's profile → their market.
      Navigator.of(tester.element(find.byType(Scaffold).first))
          .push(ProfileScreen.route('0xreal'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(r'Go to $'));
      await tester.pumpAndSettle();
    }

    Finder visible(String text) => find.text(text).hitTestable();

    testWidgets(
      'opens on the Market panel, then Activity, Callers and Position',
      (tester) async {
        await openMarket(tester);
        expect(visible('OPEN INTEREST'), findsOneWidget);

        // Activity: your 0xreal position's card.
        for (final next in ['Share P/L', 'Top callers', 'Portfolio']) {
          await tester.fling(
            find.byType(PageView),
            const Offset(-300, 0),
            1500,
          );
          await tester.pumpAndSettle();
          expect(visible(next), findsWidgets);
        }
        // No Holders panel after Position.
        await tester.fling(find.byType(PageView), const Offset(-300, 0), 1500);
        await tester.pumpAndSettle();
        expect(find.text('Holders'), findsNothing);
      },
    );

    testWidgets('dragging the handle down opens the chart, up brings panels', (
      tester,
    ) async {
      await openMarket(tester);
      await tester.fling(
        find.byType(VistaDragHandle),
        const Offset(0, 400),
        1500,
      );
      await tester.pumpAndSettle();
      expect(visible('OPEN INTEREST'), findsNothing);
      expect(visible('Market cap'), findsOneWidget);

      await tester.fling(
        find.byType(VistaDragHandle),
        const Offset(0, -400),
        1500,
      );
      await tester.pumpAndSettle();
      expect(visible('OPEN INTEREST'), findsOneWidget);
    });

    for (final MapEntry(key: name, value: (size, padding)) in phones.entries) {
      testWidgets('renders without overflow on $name', (tester) async {
        await openMarket(tester, size, padding);
        expect(tester.takeException(), isNull);
        await tester.fling(
          find.byType(VistaDragHandle),
          const Offset(0, 400),
          1500,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('call cards: no TP/SL; the exit and its P/L once closed', (
    tester,
  ) async {
    CallerPost post({Decimal? exit}) => CallerPost(
      handle: 'lunaq',
      age: '40m',
      side: TradeSide.long,
      leverage: 10,
      entryRatio: d('1'),
      size: d('600'),
      takeProfit: d('1.012'),
      stopLoss: d('0.994'),
      message: '',
      exitRatio: exit,
    );
    Future<void> pump(CallerPost p) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BackedPositionCard(post: p, ticker: 'ETH'),
        ),
      ),
    );
    await pump(post());
    expect(find.textContaining('TP'), findsNothing);
    expect(find.textContaining('SL'), findsNothing);
    expect(find.textContaining('Exit'), findsNothing);
    // Closed 1% up at 10x: +10.0%, fixed, with the exit price.
    await pump(post(exit: d('1.01')));
    expect(find.text('Exited +10.0%'), findsOneWidget);
    expect(find.textContaining('   Exit '), findsOneWidget);
    expect(find.textContaining('TP'), findsNothing);
  });

  testWidgets('Wallet History: closing a position lists it with its P/L', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Account'));
    await tester.pumpAndSettle();
    await openLists(tester, 'History');
    final wallet = find
        .descendant(
          of: find.byType(PortfolioListsScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    final seeded = TradeHistory.closed.value.length;
    expect(find.byType(VistaListRow), findsNWidgets(seeded));
    // Close the ETH long from Positions; it heads History.
    final eth = PositionsState.open.value.firstWhere(
      (p) => p.detail.symbol == 'ETH',
    );
    PositionsState.remove(eth);
    TradeHistory.add(ClosedTrade.from(eth));
    await tester.pumpAndSettle();
    expect(find.byType(VistaListRow), findsNWidgets(seeded + 1));
    expect(TradeHistory.closed.value.first.symbol, 'ETH');
    // The new close heads the list; the seed has older ETH trades below.
    await tester.scrollUntilVisible(
      find.text('Ethereum').first,
      200,
      scrollable: wallet,
    );
    await tester.tap(find.text('Ethereum').first);
    await tester.pumpAndSettle();
    expect(find.byType(ReceiptSheet), findsOneWidget);
    expect(find.text('Closed at'), findsOneWidget);
  });

  testWidgets('Invite: opens from the cards in Portfolio and Settings', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Account'));
    await tester.pumpAndSettle();
    final invite = find.bySemanticsLabel(RegExp(r'^Invite friends'));
    await revealOnPortfolio(tester, invite);
    await tester.tap(invite);
    await tester.pumpAndSettle();
    expect(find.byType(InviteSheet), findsOneWidget);
    expect(find.text('vistamarkets.xyz/maya'), findsOneWidget);
    expect(find.textContaining('Claim'), findsNothing);
    Navigator.of(tester.element(find.byType(InviteSheet))).pop();
    await tester.pumpAndSettle();
    await pushSettings(tester);
    expect(find.text('INVITE FRIENDS'), findsOneWidget);
    await tester.tap(invite);
    await tester.pumpAndSettle();
    expect(find.byType(InviteSheet), findsOneWidget);
  });

  for (final tab in ['Home', 'Account']) {
    testWidgets('$tab top bar: handle over balance; search and the bell, '
        'Settings behind Notifications', (tester) async {
      tester.view
        ..physicalSize = const Size(402, 874) * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel(tab));
      await tester.pumpAndSettle();

      final portfolio = tab == 'Account';
      final bar = find.descendant(
        of: find.byType(portfolio ? PortfolioScreen : HomeScreen),
        matching: find.byType(AccountTopBar),
      );
      Finder inBar(String text) =>
          find.descendant(of: bar, matching: find.text(text));
      final handle = tester.getRect(inBar('maya.eth'));
      final balance = tester.getRect(inBar(r'$12,480.00'));
      expect(balance.top, greaterThanOrEqualTo(handle.bottom - 1));
      expect(balance.left, closeTo(handle.left, 1));

      // Figma's bar on both (99:2526, 424:11509): no Deposit and no gift
      // (Deposit is on the cash line, Invite a card); Portfolio adds
      // search before the bell.
      expect(inBar('Deposit'), findsNothing);
      expect(
        find.descendant(
          of: bar,
          matching: find.bySemanticsLabel(RegExp(r'^Invite friends')),
        ),
        findsNothing,
      );
      final icons = find.descendant(
        of: bar,
        matching: find.byType(VistaIconButton),
      );
      // Account adds a Settings gear after the bell: Settings was only on
      // the avatar and the bell's gear, and nobody found it there.
      expect(icons, findsNWidgets(portfolio ? 3 : 1));
      final bell = portfolio ? icons.at(1) : icons.last;
      if (portfolio) {
        expect(
          tester.widget<VistaIconButton>(icons.last).semanticLabel,
          'Settings',
        );
      }
      expect(
        tester.widget<VistaIconButton>(bell).semanticLabel,
        startsWith('Notifications'),
      );
      if (portfolio) {
        expect(
          tester.widget<VistaIconButton>(icons.first).semanticLabel,
          'Search',
        );
      }
      // Settings is on Notifications' gear, where Figma puts it.
      await tester.tap(bell);
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Notification settings'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
    });
  }

  for (final tab in ['Home', 'Explore', 'People', 'Account']) {
    testWidgets('$tab: your avatar opens Settings', (tester) async {
      tester.view
        ..physicalSize = const Size(402, 874) * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel(tab));
      await tester.pumpAndSettle();
      // The avatar in the bar, the one on screen.
      final avatar = find.byType(OwnAvatar).hitTestable();
      expect(avatar, findsWidgets);
      await tester.tap(avatar.first);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
    });
  }

  group('asset trade', () {
    Future<void> launch(
      WidgetTester tester, [
      Size size = const Size(402, 874),
      EdgeInsets pad = EdgeInsets.zero,
    ]) async {
      tester.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3
        ..padding = FakeViewPadding(top: pad.top * 3, bottom: pad.bottom * 3);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
    }

    Finder visible(String text) => find.text(text).hitTestable();

    testWidgets('Home Details opens the asset on the Market panel', (
      tester,
    ) async {
      await launch(tester);
      await tester.tap(find.text('Details').first);
      await tester.pumpAndSettle();
      expect(find.byType(AssetTradeScreen), findsOneWidget);
      expect(visible('Ethereum'), findsOneWidget); // the card is ETH
      // ETH's own funding (−0.004%, as Explore shows): shorts pay.
      expect(visible('Shorts pay longs'), findsOneWidget);

      // One tap to any panel: Figma's chips, Activity (1070:6755) second.
      Future<void> panel(String name) async {
        await tester.tap(find.widgetWithText(VistaFilterChip, name));
        await tester.pumpAndSettle();
      }

      final tabs = tester
          .widgetList<VistaFilterChip>(find.byType(VistaFilterChip))
          .map((c) => c.label)
          .toList();
      expect(tabs, ['Market', 'Activity', 'Callers', 'Book']);
      // Holding ETH, Activity's bar is Manage position (Figma 1070:6755);
      // the other tabs keep Long and Short.
      await panel('Activity');
      expect(find.text('Manage position'), findsOneWidget);
      expect(find.widgetWithText(VistaPillButton, 'Long'), findsNothing);
      await tester.tap(find.text('Manage position'));
      await tester.pumpAndSettle();
      expect(find.byType(PositionSheet), findsOneWidget);
      await tester.tapAt(const Offset(200, 80));
      await tester.pumpAndSettle();
      await panel('Market');
      expect(find.text('Manage position'), findsNothing);
      await panel('Book');
      expect(find.textContaining('0.02 / '), findsOneWidget);
      expect(find.text('SPREAD'), findsOneWidget);
      // Just the book: no Trades tab, no market-buy slippage line.
      expect(find.text('Trades'), findsNothing);
      expect(find.text(r'Market buy $10,000'), findsNothing);
      expect(find.textContaining('Bids 11.58'), findsNothing);
      // ETH's own book, around its live price.
      expect(find.text('2,968.40'), findsOneWidget);
      expect(find.text('2,968.42'), findsOneWidget);
      expect(find.text('TOTAL'), findsOneWidget);
      expect(find.text('67,412.0'), findsNothing);
      await panel('Callers');
      expect(visible('Everyone'), findsOneWidget);
      expect(find.text('Callers in ETH'), findsNothing);
      // No long/short tally or split bar over the thread.
      expect(find.text('8 long'), findsNothing);
      expect(find.text('4 short'), findsNothing);

      // Callers are a post thread: why they traded, over their order, in
      // this market's own prices; no like, repost or share.
      expect(
        find.textContaining('Big bids stacked just under price'),
        findsOneWidget,
      ); // lunaq, followed in the fixture
      expect(
        find.descendant(
          of: find.byType(AssetTradeScreen),
          matching: find.bySemanticsLabel(RegExp('Like|Repost|Share')),
        ),
        findsNothing,
      );

      // Following shows people the user follows; Everyone adds the rest.
      expect(find.text('vega'), findsNothing);
      await tester.tap(find.text('Everyone'));
      await tester.pumpAndSettle();
      expect(find.text('vega'), findsOneWidget); // newest, first
      // maya.eth is not followed, so shows only here; at ETH's prices.
      expect(find.textContaining('Reclaimed the range high'), findsOneWidget);
      expect(find.text(r'Entry $2,946'), findsOneWidget); // ETH, not BTC
      expect(
        find.textContaining('Third tap of the same ceiling'),
        findsOneWidget,
      );
      await tester.tap(find.text('Following'));
      await tester.pumpAndSettle();
      expect(find.text('vega'), findsNothing);
      // The Market panel has no funding bars or liquidation levels now.
      expect(find.text('Nearest liquidations'), findsNothing);

      // Tapping a caller's order card opens their play. lunaq has sold,
      // so it opens settled (Figma 658:5296), not as a live trade card.
      await tester.tap(find.bySemanticsLabel("Open lunaq's play"));
      await tester.pumpAndSettle();
      expect(find.byType(SettledCallScreen), findsOneWidget);
      expect(find.text("lunaq's call"), findsOneWidget);
      expect(find.textContaining('Does ETH reach'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Back').last);
      await tester.pumpAndSettle();
      expect(find.byType(SettledCallScreen), findsNothing);

      // A caller opens their profile.
      await tester.dragUntilVisible(
        find.text('lunaq'),
        find.text('Everyone'),
        const Offset(0, -150),
      );
      await tester.pumpAndSettle();
      await tester.tap(visible('lunaq'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.text('@lunaq'), findsOneWidget);
    });

    testWidgets('the callers Following filter reads the follows in Scenario', (
      tester,
    ) async {
      Scenario.followed.value = const {'vega'};
      await launch(tester);
      await tester.tap(find.text('Details').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(VistaFilterChip, 'Callers'));
      await tester.pumpAndSettle();
      expect(visible('Everyone'), findsOneWidget);
      expect(find.text('vega'), findsOneWidget);

      // Unfollowing updates the filter.
      Scenario.toggleFollow('vega');
      await tester.pumpAndSettle();
      expect(find.text('vega'), findsNothing);
    });

    testWidgets('Explore asset row opens it; handle opens the chart', (
      tester,
    ) async {
      await launch(tester);
      await tester.tap(find.bySemanticsLabel('Explore'));
      await tester.pumpAndSettle();
      await openFromExploreSearch(tester, 'SOL');
      expect(visible('Solana'), findsOneWidget);

      await tester.fling(
        find.byType(VistaDragHandle),
        const Offset(0, 400),
        1500,
      );
      await tester.pumpAndSettle();
      expect(visible('Open interest'), findsNothing);
      expect(find.byType(CandleChart), findsOneWidget);
      // Generated SOL history ends on the quoted price.
      expect(find.text('214.90'), findsOneWidget);
      PlotMode mode() =>
          tester.widget<PriceChart>(find.byType(PriceChart)).mode;
      expect(mode(), PlotMode.candles);

      // Figma's segmented control: the Paper pill on the type that is on.
      final toggle = find.bySemanticsLabel('Chart type');
      await tester.tap(toggle);
      await tester.pump();
      expect(mode(), PlotMode.line);
      await tester.tap(toggle);
      await tester.pump();
      expect(mode(), PlotMode.candles);

      await tester.tap(find.text('1D'));
      await tester.pump();
      expect(
        tester.widget<PriceChart>(find.byType(PriceChart)).period,
        const Duration(days: 1),
      );
      expect(tester.takeException(), isNull);
    });

    for (final MapEntry(key: name, value: (size, padding)) in phones.entries) {
      testWidgets('renders without overflow on $name', (tester) async {
        await launch(tester, size, padding);
        await tester.tap(find.text('Details').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (var i = 0; i < 2; i++) {
          await tester.fling(
            find.byType(PageView),
            const Offset(-300, 0),
            1500,
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        await tester.fling(
          find.byType(VistaDragHandle),
          const Offset(0, 400),
          1500,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('position sheet', () {
    Finder inSheet(Finder f) =>
        find.descendant(of: find.byType(PositionSheet), matching: f);

    Future<void> openPosition(
      WidgetTester tester,
      String title, [
      Size size = const Size(402, 874),
      EdgeInsets pad = EdgeInsets.zero,
    ]) async {
      tester.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3
        ..padding = FakeViewPadding(top: pad.top * 3, bottom: pad.bottom * 3);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Account'));
      await tester.pumpAndSettle();
      // A position's row, not a pending order's on the same market.
      final row = find.descendant(
        of: find.byType(PortfolioPositionRow),
        matching: find.text(title),
      );
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
    }

    testWidgets('tapping a position slides its sheet up', (tester) async {
      await openPosition(tester, 'Ethereum');
      expect(find.byType(PositionSheet), findsOneWidget);
      expect(find.text('Unrealised P/L'), findsNothing);
      expect(inSheet(find.text(r'+$90.00')), findsOneWidget);
      // The mark, live, in the app's own type (no mono receipt rows).
      expect(find.text('Mark price'), findsOneWidget);
      expect(find.text('MARK'), findsNothing);
      expect(inSheet(find.text(r'$2,968.40')), findsOneWidget);
      // The exits are figures beside Liquidation, set on the order, with
      // no steppers on the sheet and no EXITS section.
      expect(find.text('Take profit / Stop loss'), findsOneWidget);
      expect(find.text(r'$2,990 / $2,845'), findsOneWidget);
      expect(find.text('EXITS'), findsNothing);
      expect(find.bySemanticsLabel('Raise Take profit'), findsNothing);
      // No chart on the sheet (Figma done 248:3362).
      expect(find.textContaining('TP '), findsNothing);

      // Close asks first (Figma done 662:5525, its rows in the sheet's own
      // style), then dismisses the sheet
      // and closes the position (simulated).
      await tester.tap(find.bySemanticsLabel('Close position'));
      await tester.pumpAndSettle();
      expect(find.text('Close position?'), findsOneWidget);
      expect(find.text('You get back'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Close position').last);
      await tester.pumpAndSettle();
      expect(find.byType(PositionSheet), findsNothing);
      expect(find.bySemanticsLabel('Position closed'), findsOneWidget);
    });

    testWidgets('a short puts stop-loss above entry', (tester) async {
      await openPosition(tester, 'Solana');
      expect(inSheet(find.text(r'−$30.00')), findsOneWidget);
      // Stop loss above entry, take profit below it.
      expect(find.text(r'$210.77 / $217.90'), findsOneWidget);
      expect(find.text(r'$213.62'), findsOneWidget); // entry
    });

    for (final MapEntry(key: name, value: (size, padding)) in phones.entries) {
      testWidgets('renders without overflow on $name', (tester) async {
        await openPosition(tester, 'Ethereum', size, padding);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('make a market', () {
    setUp(() => Scenario.reset(withMarket: false));

    Future<void> openWallet(
      WidgetTester tester, [
      Size size = const Size(402, 874),
      EdgeInsets pad = EdgeInsets.zero,
    ]) async {
      tester.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3
        ..padding = FakeViewPadding(top: pad.top * 3, bottom: pad.bottom * 3);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Account'));
      await tester.pumpAndSettle();
    }

    testWidgets('the span drives the portfolio chart and its change', (
      tester,
    ) async {
      await openWallet(tester);
      expect(find.text(r'▲ $91.00 (0.73%)'), findsOneWidget);
      // The balance page covers the chosen span (no market, no cap page).
      expect(find.text('past 24 hours'), findsOneWidget);
      Finder chart() => find.descendant(
        of: find.byType(PortfolioPager),
        matching: find.byType(VistaDotMatrixChart),
      );
      final day = tester.widget<VistaDotMatrixChart>(chart()).values;
      await tester.tap(find.text('1W'));
      await tester.pumpAndSettle();
      expect(find.text(r'▲ $412.00 (3.41%)'), findsOneWidget);
      expect(find.text('past week'), findsOneWidget);
      final week = tester.widget<VistaDotMatrixChart>(chart()).values;
      // A different window, ending at the same balance.
      expect(week.first, isNot(day.first));
      expect(week.last, closeTo(12480, 0.01));
    });

    testWidgets('without a market Portfolio offers Make a market', (
      tester,
    ) async {
      await openWallet(tester);
      expect(find.bySemanticsLabel('Make a market'), findsOneWidget);
      expect(yourMarketCard, findsNothing);
      // One chart, the portfolio's: no market line to cross-fade to.
      expect(
        find.descendant(
          of: find.byType(PortfolioPager),
          matching: find.byType(VistaDotMatrixChart),
        ),
        findsOneWidget,
      );
      // No market-cap page to swipe to.
      final under = tester.getCenter(pagerBalance) + const Offset(0, 150);
      await tester.flingFrom(under, const Offset(-250, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text(r'$MAYA MARKET CAP').hitTestable(), findsNothing);
    });

    testWidgets('the ticker field starts from the store\'s ticker', (
      tester,
    ) async {
      Scenario.ticker.value = 'ZED';
      await openWallet(tester);
      await tester.tap(find.bySemanticsLabel('Make a market'));
      await tester.pumpAndSettle();
      expect(find.text(r'Continue with $ZED'), findsOneWidget);
    });

    testWidgets('create → consent → live lists the market', (tester) async {
      await openWallet(tester);
      await tester.tap(find.bySemanticsLabel('Make a market'));
      await tester.pumpAndSettle();

      // 1 · Create: taken tickers block Continue; a suggestion fixes it.
      expect(find.text('✓ Available'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'btc');
      await tester.pump();
      expect(find.text('× Taken'), findsOneWidget);
      expect(find.text(r'$BTC'), findsOneWidget); // uppercased
      await tester.tap(find.text(r'Continue with $BTC'));
      await tester.pump();
      expect(find.text('Before you list'), findsNothing);

      await tester.tap(find.bySemanticsLabel(r'Use $MACRO'));
      await tester.pump();
      await tester.tap(find.text(r'Continue with $MACRO'));
      await tester.pumpAndSettle();

      // 2 · Consent: every box is required.
      expect(find.text('Your market has two sides'), findsOneWidget);
      expect(find.text(r'Some will short $MACRO'), findsOneWidget);
      await tester.tap(find.text(r'Create $MACRO'));
      await tester.pump();
      expect(find.text('Your market is open'), findsNothing);
      for (var i = 0; i < 4; i++) {
        final box = find.byType(VistaCheckRow).at(i);
        await tester.tap(box);
        await tester.pump();
      }
      await tester.tap(find.text(r'Create $MACRO'));
      await tester.pumpAndSettle();

      // 3 · Live, with a check stamped on the market.
      expect(find.text('Your market is open'), findsOneWidget);
      expect(find.text(r'$10,000'), findsOneWidget);
      expect(AccountState.hasMarket.value, isTrue);

      // Back on Portfolio: fees row and the new market-cap page.
      await tester.tap(find.bySemanticsLabel('Close'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Make a market'), findsNothing);
      expect(yourMarketCard, findsOneWidget);
      expect(find.text(r'$MACRO MARKET CAP'), findsOneWidget);
    });

    testWidgets('the listing success step\'s Portfolio closes the flow '
        'onto Portfolio', (tester) async {
      await openWallet(tester);
      await tester.tap(find.bySemanticsLabel('Make a market'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'zed');
      await tester.pump();
      await tester.tap(find.text(r'Continue with $ZED'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 4; i++) {
        final box = find.byType(VistaCheckRow).at(i);
        await tester.ensureVisible(box);
        await tester.tap(box);
        await tester.pump();
      }
      await tester.tap(find.text(r'Create $ZED'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Back to account'));
      await tester.pumpAndSettle();
      expect(find.text('Your market is open'), findsNothing);
      expect(AppShell.tab.value, AppShell.portfolio);
      expect(pagerBalance, findsOneWidget);
    });

    testWidgets('the listing success step opens Your market for the new '
        'listing', (tester) async {
      await openWallet(tester);
      await tester.tap(find.bySemanticsLabel('Make a market'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'zed');
      await tester.pump();
      await tester.tap(find.text(r'Continue with $ZED'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 4; i++) {
        final box = find.byType(VistaCheckRow).at(i);
        await tester.ensureVisible(box);
        await tester.tap(box);
        await tester.pump();
      }
      await tester.tap(find.text(r'Create $ZED'));
      await tester.pumpAndSettle();

      // No first call here: Share hands the market to the phone's share
      // sheet, its card and link.
      expect(find.text('Make your first call'), findsNothing);
      final shared = captureShares();
      await tester.tap(find.text(r'Share $ZED'));
      await tester.pumpAndSettle();
      expect(shared.single.text, endsWith('https://vistamarkets.xyz/m/zed'));
      expect((shared.single.card! as ShareMarketCard).title, r'$ZED');
      expect(find.text('Your market is open'), findsOneWidget);

      tester.semantics.tap(find.semantics.byLabel(r'Open $ZED'));
      await tester.pumpAndSettle();
      expect(find.byType(YourMarketScreen), findsOneWidget);
      expect(find.text('ZED'), findsOneWidget); // the header's ticker
      expect(find.text(r'$10,000'), findsOneWidget);
      expect(find.text('Your market is open'), findsNothing);

      // Back returns to the Wallet, not the finished flow.
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(YourMarketScreen), findsNothing);
      expect(find.text('Your market is open'), findsNothing);
      expect(pagerBalance, findsOneWidget);
    });

    testWidgets('the fading consent step can neither list twice nor leave '
        'the live step', (tester) async {
      await openWallet(tester);
      await tester.tap(find.bySemanticsLabel('Make a market'));
      await tester.pumpAndSettle();
      // The create step stays mounted through its own fade.
      await tester.tap(find.text(r'Continue with $MAYA'));
      await tester.pump(const Duration(milliseconds: 16));
      for (var i = 0; i < 4; i++) {
        final box = find.byType(VistaCheckRow).at(i);
        await tester.ensureVisible(box);
        await tester.tap(box);
        await tester.pump();
      }
      // The consent step's controls stay tappable through the 250 ms fade.
      await tester.tap(find.text(r'Create $MAYA'));
      await tester.pump(const Duration(milliseconds: 16));
      // The live step covers it, so call the fading Create directly.
      final create = find.widgetWithText(VistaPrimaryButton, r'Create $MAYA');
      tester.widget<VistaPrimaryButton>(create).onPressed();
      await tester.pump(const Duration(milliseconds: 16));
      // Likewise the fading Back, so the call cannot miss.
      final back = find.byWidgetPredicate(
        (w) => w is VistaIconButton && w.semanticLabel == 'Back',
      );
      tester.widget<VistaIconButton>(back).onPressed!();
      await tester.pump(const Duration(milliseconds: 16));
      // And the fading create step's Continue.
      final next = find.widgetWithText(
        VistaPrimaryButton,
        r'Continue with $MAYA',
      );
      tester.widget<VistaPrimaryButton>(next).onPressed();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Your market is open'), findsOneWidget);
    });

    testWidgets('a system back in the same frame as Create keeps the live '
        'step', (tester) async {
      await openWallet(tester);
      await tester.tap(find.bySemanticsLabel('Make a market'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(r'Continue with $MAYA'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 4; i++) {
        final box = find.byType(VistaCheckRow).at(i);
        await tester.ensureVisible(box);
        await tester.tap(box);
        await tester.pump();
      }
      // No pump between: PopScope still holds the consent step's canPop.
      await tester.tap(find.text(r'Create $MAYA'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Your market is open'), findsOneWidget);
    });

    for (final MapEntry(key: name, value: (size, padding)) in phones.entries) {
      testWidgets('flow renders without overflow on $name', (tester) async {
        await openWallet(tester, size, padding);
        expect(tester.takeException(), isNull);
        await tester.tap(find.bySemanticsLabel('Make a market'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text(r'Continue with $MAYA'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (var i = 0; i < 4; i++) {
          final box = find.byType(VistaCheckRow).at(i);
          await tester.ensureVisible(box);
          await tester.tap(box);
          await tester.pump();
        }
        await tester.tap(find.text(r'Create $MAYA'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the live step survives 1.3x text scaling on the smallest '
        'phone', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0; // clamped
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openWallet(
        tester,
        const Size(360, 640),
        const EdgeInsets.only(top: 24),
      );
      await tester.tap(find.bySemanticsLabel('Make a market'));
      await tester.pumpAndSettle();
      // The create step fits at this scale too (its preview card grows).
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(r'Continue with $MAYA'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 4; i++) {
        final box = find.byType(VistaCheckRow).at(i);
        await tester.ensureVisible(box);
        await tester.tap(box);
        await tester.pump();
      }
      await tester.tap(find.text(r'Create $MAYA'));
      await tester.pumpAndSettle();
      expect(find.text('Your market is open'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the live step keeps an 8-character ticker on one line per '
        'pill at 1.3x on the smallest phone', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0; // clamped
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openWallet(
        tester,
        const Size(360, 640),
        const EdgeInsets.only(top: 24),
      );
      await tester.tap(find.bySemanticsLabel('Make a market'));
      await tester.pumpAndSettle();
      // The create step fits at this scale too (its preview card grows).
      expect(tester.takeException(), isNull);
      // The longest ticker, in the widest letter.
      await tester.enterText(find.byType(TextField).first, 'wwwwwwww');
      await tester.pump();
      await tester.tap(find.text(r'Continue with $WWWWWWWW'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 4; i++) {
        final box = find.byType(VistaCheckRow).at(i);
        await tester.ensureVisible(box);
        await tester.tap(box);
        await tester.pump();
      }
      await tester.tap(find.text(r'Create $WWWWWWWW'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final label in [r'Open $WWWWWWWW', r'Share $WWWWWWWW']) {
        final text = tester.renderObject<RenderParagraph>(find.text(label));
        // The label's last character sits on its first line.
        final end = text.getOffsetForCaret(
          TextPosition(offset: label.length),
          Rect.zero,
        );
        expect(end.dy, 0, reason: label);
      }
    });
  });

  group('settings', () {
    Future<void> openSettings(
      WidgetTester tester, [
      Size size = const Size(402, 874),
      EdgeInsets pad = EdgeInsets.zero,
    ]) async {
      tester.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3
        ..padding = FakeViewPadding(top: pad.top * 3, bottom: pad.bottom * 3);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Account'));
      await tester.pumpAndSettle();
      await pushSettings(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);
    }

    Future<void> open(WidgetTester tester, String section) async {
      final row = find.text(section);
      await tester.scrollUntilVisible(
        row,
        120,
        scrollable: find
            .descendant(
              of: find.byType(SettingsScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
    }

    testWidgets('notification switches update summary', (tester) async {
      await openSettings(tester);
      expect(find.text('maya.eth'), findsOneWidget);
      expect(find.text('All on'), findsOneWidget);
      expect(find.text('Calls'), findsNothing);

      await open(tester, 'Notifications');
      expect(find.text('Calls'), findsOneWidget);
      expect(find.text('WHO NOTIFIES YOU'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Calls notifications'));
      await tester.pumpAndSettle();
      expect(SettingsState.notify.value['calls'], isFalse);
      expect(find.text('3 of 4 on'), findsOneWidget);
      expect(SettingsState.notifyFrom.value['0xreal'], isFalse);
    });

    testWidgets('Deposit and Withdraw sit under the wallet (simulated)', (
      tester,
    ) async {
      await openSettings(tester);
      for (final label in ['Deposit', 'Withdraw']) {
        expect(find.widgetWithText(VistaPillButton, label), findsOneWidget);
      }
      await tester.tap(find.widgetWithText(VistaPillButton, 'Withdraw'));
      await tester.pumpAndSettle();
      // The demo offers both ways out: cash out, or send to a wallet.
      expect(find.text('Cash out to card or bank'), findsOneWidget);
      expect(find.text('Send to a wallet'), findsOneWidget);
    });

    testWidgets('Display settings change the charts and the Long side', (
      tester,
    ) async {
      await openSettings(tester);
      await open(tester, 'Display');
      await tester.tap(find.text('Line'));
      await tester.tap(find.text('Right'));
      await tester.pumpAndSettle();
      expect(DisplayPrefs.chartMode.value, PlotMode.line);
      expect(DisplayPrefs.longOnRight.value, isTrue);

      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Home'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Details').first);
      await tester.pumpAndSettle();
      await tester.fling(
        find.byType(VistaDragHandle),
        const Offset(0, 400),
        1500,
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<PriceChart>(find.byType(PriceChart)).mode,
        PlotMode.line,
      );
      // Long now sits to the right of Short.
      final long = tester.getCenter(find.text('Long').last);
      final short = tester.getCenter(find.text('Short').last);
      expect(long.dx, greaterThan(short.dx));
    });

    for (final MapEntry(key: name, value: (size, padding)) in phones.entries) {
      testWidgets('renders every section without overflow on $name', (
        tester,
      ) async {
        await openSettings(tester, size, padding);
        for (final section in [
          'Notifications',
          'Display',
          'Security',
          'Legal and privacy',
          'Help and support',
        ]) {
          await open(tester, section);
          expect(tester.takeException(), isNull);
        }
        await tester.scrollUntilVisible(
          find.text('Log out'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('home card replay follows the Candles / Line setting', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Finder painted(String name) => find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter.runtimeType.toString() == name,
    );
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    expect(DisplayPrefs.chartMode.value, PlotMode.candles);
    expect(painted('_ReplayCandles'), findsWidgets);

    DisplayPrefs.chartMode.value = PlotMode.line;
    await tester.pumpAndSettle();
    expect(painted('_ReplayCandles'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('replay moves the header price with the chart, plays without '
      'haptics, and it lands on the live figures', (tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final haptics = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await tester.pumpWidget(const VistaApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    // Mid-replay: replayed figures, not the live ones, and no events yet.
    expect(find.textContaining('replaying 5h'), findsWidgets);
    expect(find.text('Whale long \$4.2M'), findsNothing);
    expect(haptics, isEmpty);

    // The user is only watching: no buzz on an event or on the payoff.
    await tester.pump(const Duration(milliseconds: 700)); // past funding
    expect(haptics, isEmpty);
    await tester.pump(const Duration(milliseconds: 1600)); // past breakout
    expect(haptics, isEmpty);

    await tester.pumpAndSettle();
    expect(find.textContaining('replaying'), findsNothing);
    // The move is the market row's hero figure, over its caption.
    expect(find.text('+5.97%'), findsWidgets);
    expect(find.text('since call'), findsWidgets);
    expect(find.text('Broke \$2,950'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  group('open orders', () {
    Future<void> openOrders(
      WidgetTester tester, [
      Size size = const Size(402, 874),
      EdgeInsets pad = EdgeInsets.zero,
    ]) async {
      tester.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3
        ..padding = FakeViewPadding(top: pad.top * 3, bottom: pad.bottom * 3);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Account'));
      await tester.pumpAndSettle();
      await openLists(tester, 'Orders');
    }

    Future<void> reveal(WidgetTester tester, Finder f) =>
        tester.scrollUntilVisible(
          f,
          150,
          scrollable: find
              .descendant(
                of: find.byType(PortfolioListsScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        );

    testWidgets('orders are the app\'s list cards; one opens its receipt, '
        'where Cancel order removes it and Undo restores it', (tester) async {
      await openOrders(tester);
      Finder rich(String text) => find.textContaining(text, findRichText: true);
      expect(find.byType(VistaListRow), findsNWidgets(3));
      expect(find.text(r'$2,850.00'), findsOneWidget);
      expect(find.textContaining('% below'), findsOneWidget);
      expect(rich('part filled'), findsOneWidget);
      // No Cancel on the card: it lives on the receipt.
      expect(find.text('Cancel'), findsNothing);

      await tester.tap(find.text(r'$222.50'));
      await tester.pumpAndSettle();
      expect(find.text('ORDER RECEIPT'), findsOneWidget);
      expect(find.text(r'$1,001 / 4.5 SOL'), findsOneWidget);
      expect(find.text('1.2 / 4.5 SOL'), findsOneWidget);
      expect(find.text(r'$205.00'), findsOneWidget);
      expect(find.text('Edit price ›'), findsOneWidget);

      await tester.tap(find.text('Cancel order'));
      await tester.pumpAndSettle();
      expect(find.byType(VistaListRow), findsNWidgets(2));
      expect(find.text(r'$222.50'), findsNothing);
      expect(
        find.text('SOL limit order cancelled (simulated)'),
        findsOneWidget,
      );

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.byType(VistaListRow), findsNWidgets(3));
      expect(find.text(r'$222.50'), findsOneWidget);
    });

    for (final MapEntry(key: name, value: (size, padding)) in phones.entries) {
      testWidgets('renders without overflow on $name', (tester) async {
        await openOrders(tester, size, padding);
        expect(tester.takeException(), isNull);
        await reveal(
          tester,
          find.textContaining('reduce only', findRichText: true),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('markets everywhere', () {
    tearDown(() {
      final eth = MarketPrices.of('ETH') as ValueNotifier<Decimal>;
      eth.value = MarketPrices.base('ETH');
    });

    testWidgets('one ETH price on Home, Explore and the trade page', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(402, 874) * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      // Home: the ETH card's market row, "Entry … / Now $2,968.40".
      expect(find.textContaining(r'Now $2,968.40'), findsWidgets);

      // Move the one ETH price; every screen follows it.
      (MarketPrices.of('ETH') as ValueNotifier<Decimal>).value = d('3001.25');
      await tester.pumpAndSettle();
      expect(find.textContaining(r'Now $3,001.25'), findsWidgets);

      await tester.tap(find.bySemanticsLabel('Explore'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Search'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: exploreSearchRow('ETH'),
          matching: find.textContaining(r'$3,001'),
        ),
        findsOneWidget,
      ); // in its search result
      await tester.tap(exploreSearchRow('ETH'));
      await tester.pumpAndSettle();
      expect(find.text(r'$3,001.25'), findsOneWidget);
    });

    test('the feed has one call on every market Explore offers', () {
      // Markets opened in the last two weeks have no call yet.
      final markets = [
        for (final m in [...MarketsMock.assets, ...MarketsMock.traders])
          if ((MarketsMock.traderCards[m.id]?.days ?? 999) > 14) m.id,
      ];
      expect(
        [for (final i in mockFeed) i.ticker],
        markets.toList()
          ..remove('ETH')
          ..insert(0, 'ETH'),
      );
      for (final i in mockFeed) {
        expect(
          i.traderMarket,
          MarketsMock.traders.any((m) => m.id == i.ticker),
        );
        expect(MarketPrices.base(i.ticker), greaterThan(Decimal.zero));
      }
    });

    test('generated replays are repeatable and fit the frame', () {
      for (final idea in mockFeed.skip(1)) {
        final s = idea.script;
        expect(s.path.length, 48);
        expect(s.entryY, inInclusiveRange(70, 330));
        for (final p in s.path) {
          expect(p.dy, inInclusiveRange(23.9, 379.1));
        }
        // Up to the whale the path stays below the live-activity rows.
        for (final p in s.path.take(37)) {
          expect(p.dy, greaterThanOrEqualTo(149.9));
        }
        expect(s.events.map((e) => e.vertex), [20, 33, 44]);
        final again = ReplayScript.generate(
          seed: idea.ticker,
          callPrice: toPixels(idea.callPrice),
          nowPrice: toPixels(MarketPrices.base(idea.ticker)),
          side: idea.side,
          age: idea.age,
          whale: r'$1M',
        );
        expect(again.path, s.path);
      }
    });

    testWidgets('a trader-market card opens that trader market', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(402, 874) * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      final feed = tester.widget<PageView>(find.byType(PageView).first);
      // Home's default tab (For You), in its ranked order.
      final index = homeFeed.indexWhere((i) => HomeFeed.ideaOf(i).traderMarket);
      feed.controller!.jumpToPage(index);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Details').hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(TraderMarketScreen), findsOneWidget);
      expect(find.text(HomeFeed.ideaOf(homeFeed[index]).ticker), findsWidgets);
    });
  });

  group('home feed', () {
    test('Following is only people you follow; For You is everyone', () {
      final calls = CallsStore.all.value;
      final following = HomeFeed.following(calls);
      expect(
        following.every((t) => HomeFeed.followed.contains(t.handle)),
        isTrue,
      );
      final forYou = HomeFeed.forYou(calls);
      expect(forYou.length, calls.length);
      expect(forYou.any((t) => !HomeFeed.followed.contains(t.handle)), isTrue);
    });

    test('popularity and freshness rank; following boosts For You', () {
      const big = Take(
        handle: 'x',
        side: TradeSide.long,
        accuracy: '',
        age: '5h',
        ticker: 'BTC',
        body: '',
        likes: 4000,
        joined: 1000,
      );
      const small = Take(
        handle: 'y',
        side: TradeSide.long,
        accuracy: '',
        age: '5h',
        ticker: 'BTC',
        body: '',
        likes: 40,
      );
      const stale = Take(
        handle: 'x',
        side: TradeSide.long,
        accuracy: '',
        age: '3d',
        ticker: 'BTC',
        body: '',
        likes: 4000,
        joined: 1000,
      );
      expect(HomeFeed.score(big), greaterThan(HomeFeed.score(small)));
      expect(HomeFeed.score(big), greaterThan(HomeFeed.score(stale)));
      final followed = HomeFeed.followed.first;
      const base = Take(
        handle: 'nobody',
        side: TradeSide.long,
        accuracy: '',
        age: '1h',
        ticker: 'BTC',
        body: '',
        likes: 100,
      );
      final mine = Take(
        handle: followed,
        side: TradeSide.long,
        accuracy: '',
        age: '1h',
        ticker: 'BTC',
        body: '',
        likes: 100,
      );
      expect(HomeFeed.score(mine), closeTo(HomeFeed.score(base) * 1.5, 1e-9));
    });

    testWidgets('a call posted after a fill is the first card on Home', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(402, 874) * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      final position = Scenario.positions.value.first;
      showOrderFilled(
        tester.element(find.byType(HomeScreen)),
        position: position,
        paid: d('200'),
        liquidation: d('2400'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Post a call'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Fading the unlock.');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.bySemanticsLabel('Post'));
      await tester.pumpAndSettle();
      final first = tester.widget<TradeIdeaCard>(
        find.byType(TradeIdeaCard).first,
      );
      expect(first.idea.callerHandle, 'maya.eth');
      expect(first.idea.ticker, position.detail.symbol);
      expect(first.idea.question, 'Fading the unlock.');
      // For You leads with it too.
      await tester.tap(find.text('For you'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TradeIdeaCard>(find.byType(TradeIdeaCard).first)
            .idea
            .callerHandle,
        'maya.eth',
      );
    });

    testWidgets('cards show the market cap (or nothing) before the age', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(402, 874) * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      // Home's + makes a call (make_call_test).
      expect(find.bySemanticsLabel('Make a call'), findsOneWidget);
      // kaito.eth has no market: no measure, just "kaito.eth › · 5h".
      final card = find.byType(TradeIdeaCard).first;
      final handle = tester.widget<TradeIdeaCard>(card).idea.callerHandle;
      expect(TraderStanding.of(handle), isNull);
      expect(
        find.descendant(of: card, matching: find.textContaining('% right')),
        findsNothing,
      );
      // A trader with a market shows its cap: "MAYA $44.0M".
      expect(TraderStanding.of('maya.eth')?.cap, r'$44.0M');
    });

    testWidgets('the tabs switch feeds and start at the top', (tester) async {
      tester.view
        ..physicalSize = const Size(402, 874) * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      String firstHandle() => tester
          .widget<TradeIdeaCard>(find.byType(TradeIdeaCard).first)
          .idea
          .callerHandle;
      // Home opens on For You.
      expect(firstHandle(), HomeFeed.forYou(CallsStore.all.value).first.handle);
      await tester.tap(find.text('Following'));
      await tester.pumpAndSettle();
      expect(
        firstHandle(),
        HomeFeed.following(CallsStore.all.value).first.handle,
      );
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('trade page Callers: Join opens the ticket on their side', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: VistaTheme.dark(),
        home: const AssetTradeScreen(ticker: 'ETH'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(VistaFilterChip, 'Callers').first);
    await tester.pumpAndSettle();
    // The callers you follow here have exited, and an exited call has no
    // Join; everyone's list has open ones.
    expect(find.byType(VistaJoinPill), findsNothing);
    await tester.tap(find.text('Everyone').first);
    await tester.pumpAndSettle();
    final join = find.byType(VistaJoinPill).first;
    await tester.ensureVisible(join);
    await tester.pumpAndSettle();
    final side = tester.widget<VistaJoinPill>(join).side;
    await tester.tap(join);
    await tester.pumpAndSettle();
    expect(find.text(side.label.toUpperCase()), findsOneWidget);
  });

  group('positions', () {
    Future<void> launch(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(402, 874) * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
    }

    testWidgets('a market order from Home lands in Portfolio', (tester) async {
      await launch(tester);
      await tester.tap(find.widgetWithText(VistaPillButton, 'Long').first);
      await tester.pumpAndSettle();
      // A market order is reviewed, then fills on Confirm.
      // The review's Confirm arms after a tap's length.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('Review order')), findsOneWidget);
      await tester.ensureVisible(find.byKey(KeypadOrderTicket.placeKey));
      await tester.pumpAndSettle();
      // The review's Confirm arms after a tap's length.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(KeypadOrderTicket.placeKey));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Order filled'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Order filled'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Account'));
      await tester.pumpAndSettle();
      expect(PositionsState.open.value, hasLength(4));
      // The new one first: the card's market, long at 2x.
      final first = PositionsState.open.value.first;
      expect(first.tag, 'LONG 2x');
      expect(first.detail.opened, 'just now');
    });

    testWidgets(
      'Close removes the position, prints its receipt, and stays closed',
      (tester) async {
        await launch(tester);
        await tester.tap(find.bySemanticsLabel('Account'));
        await tester.pumpAndSettle();
        final row = find.descendant(
          of: find.byType(PortfolioPositionRow),
          matching: find.text('Ethereum'),
        );
        await tester.ensureVisible(row);
        await tester.pumpAndSettle();
        await tester.tap(row);
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Close position'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Close position').last);
        await tester.pumpAndSettle();
        expect(
          PositionsState.open.value.map((p) => p.title),
          isNot(contains('Ethereum')),
        );
        expect(find.bySemanticsLabel('Position closed'), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp(r'^Realised [+−]\$')),
          findsOneWidget,
        );
        // A trade can't be undone.
        expect(find.text('Undo'), findsNothing);
        await tester.tap(find.bySemanticsLabel('Done'));
        await tester.pumpAndSettle();
        expect(
          PositionsState.open.value.map((p) => p.title),
          isNot(contains('Ethereum')),
        );
      },
    );
  });

  group('order ticket', () {
    testWidgets('Home Long opens the back-a-call keypad on that side', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(402, 874) * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();

      // Home’s Long opens the new call ticket.
      await tester.tap(find.widgetWithText(VistaPillButton, 'Long').first);
      await tester.pumpAndSettle();
      expect(find.byType(KeypadOrderTicket), findsOneWidget);
      expect(find.text('Open ETH long'), findsOneWidget);
      Navigator.of(tester.element(find.byType(KeypadOrderTicket))).pop();
      await tester.pumpAndSettle();
    });
  });

  group('share call', () {
    Future<void> openShare(
      WidgetTester tester, [
      Size size = const Size(402, 874),
      EdgeInsets pad = EdgeInsets.zero,
    ]) async {
      tester.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3
        ..padding = FakeViewPadding(top: pad.top * 3, bottom: pad.bottom * 3);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      // Share lives in the card's ••• menu since the side rail went.
      await tester.tap(
        find
            .bySemanticsLabel(RegExp("^More options for kaito.eth's call"))
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share call'));
      await tester.pumpAndSettle();
    }

    testWidgets("Share hands the phone the call's card and link", (
      tester,
    ) async {
      final shared = captureShares();
      await openShare(tester);
      final p = shared.single;
      expect(p.card, isA<ShareCallCard>());
      // And the same call as a 9:16 story, for story editors.
      expect(p.story, isA<ShareCallStory>());
      final lines = p.text.split('\n');
      expect(lines.first, "kaito.eth's ETH long is up 5.97% since the call");
      expect(lines.last, startsWith('https://vistamarkets.xyz/c/'));
      // No sheet of our own: straight to the phone's.
      expect(find.text("WHAT THEY'LL SEE"), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('trade page: alerts are the bell\'s, not a panel (Figma done '
      '186:2462, 637:5185)', (tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const VistaApp(home: AssetTradeScreen(ticker: 'ETH')),
    );
    await tester.pumpAndSettle();
    // Four chips under the chart (Activity is 1070:6755); no Alerts panel.
    expect(
      tester
          .widgetList<VistaFilterChip>(find.byType(VistaFilterChip))
          .map((c) => c.label),
      ['Market', 'Activity', 'Callers', 'Book'],
    );
    expect(find.widgetWithText(VistaFilterChip, 'Alerts'), findsNothing);
    // The bell opens Figma's alert sheet.
    await tester.tap(find.bySemanticsLabel('Alert me on ETH'));
    await tester.pumpAndSettle();
    expect(find.text('Alert me on ETH'), findsOneWidget);
    expect(find.text('ALERT PRICE'), findsOneWidget);
    expect(find.text('Once'), findsOneWidget);
    expect(find.text('Every time'), findsOneWidget);
    expect(find.bySemanticsLabel('Enter a price'), findsOneWidget);
    expect(
      find.text('Alerts live in Settings › Notifications.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('numbers use the fixed-width digit face', (tester) async {
    // Every digit is as wide as every other, so a ticking price keeps its
    // width: $1,111.11 sets as wide as $8,888.88.
    double widthOf(String text) {
      final p = TextPainter(
        text: TextSpan(text: text, style: VistaType.display),
        textDirection: TextDirection.ltr,
      )..layout();
      return p.width;
    }

    expect(VistaType.display.fontFamily, VistaType.numberFamily);
    expect(widthOf(r'$1,111.11'), closeTo(widthOf(r'$8,888.88'), 0.01));
    expect(widthOf(r'$2,968.40'), closeTo(widthOf(r'$2,971.15'), 0.01));
  });

  testWidgets('the trade page puts the 24h change on a line under the price', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: VistaTheme.dark(),
        home: const AssetTradeScreen(ticker: 'ETH'),
      ),
    );
    await tester.pumpAndSettle();
    // ETH is down 0.40% on the day: $11.92 below its 24h open.
    expect(
      find.bySemanticsLabel(r'Down $11.92, 0.40%, Past 24 hours'),
      findsOneWidget,
    );
    final price = tester.getBottomLeft(find.byType(LiveUsd).first);
    final change = tester.getTopLeft(find.byType(VistaChangeLine));
    expect(change.dy, greaterThan(price.dy)); // under, not beside
    expect(tester.takeException(), isNull);
  });

  test('a new caller\'s backed call is boosted and seen early', () {
    expect(HomeFeed.isNewCaller('vega'), isTrue);
    expect(HomeFeed.isNewCaller('maya.eth'), isFalse);
    final ranked = HomeFeed.forYou(CallsStore.all.value);
    final i = ranked.indexWhere((t) => t.handle == 'vega' && t.backed);
    expect(i, lessThanOrEqualTo(HomeFeed.newCallerSlot));
  });

  testWidgets('Settings › Edit: change name and bio; your profile shows them', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Account'));
    await tester.pumpAndSettle();
    await pushSettings(tester);
    await tester.tap(find.text('Edit').first);
    await tester.pumpAndSettle();
    expect(find.byType(EditProfileScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Nothing changed yet: Save waits.
    await tester.tap(find.bySemanticsLabel('Save'));
    await tester.pumpAndSettle();
    expect(find.byType(EditProfileScreen), findsOneWidget);
    // Bios stop at 60 characters.
    await tester.enterText(find.byType(TextField).last, 'x' * 80);
    await tester.pump();
    expect(find.text('60/60'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Maya');
    await tester.enterText(
      find.byType(TextField).last,
      'Swing trades, receipts.',
    );
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Save'));
    await tester.pumpAndSettle();
    expect(find.byType(EditProfileScreen), findsNothing);
    expect(find.text('Profile updated'), findsOneWidget);
    expect(find.text('Swing trades, receipts.'), findsOneWidget); // settings
    // Your profile shows the name over the handle, and the bio.
    await tester.pumpWidget(
      MaterialApp(
        theme: VistaTheme.dark(),
        home: const ProfileScreen(handle: 'maya.eth'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Maya'), findsOneWidget);
    expect(find.text('Swing trades, receipts.'), findsOneWidget);
  });

  testWidgets('the bell: a dot while new, filters, a note opens and reads', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Notifications, 4 new'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Notifications, 4 new'));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.text('TODAY'), findsOneWidget);
    // Looking is reading: the bell clears, the new ones keep a dot for
    // this visit, and there's no Mark all read.
    expect(Notifications.unread.value, 0);
    expect(find.text('Mark all read'), findsNothing);
    expect(find.bySemanticsLabel(RegExp(r'^Unread\.')), findsWidgets);
    // People: follows, with Follow back, under your follows' new calls.
    await tester.tap(find.widgetWithText(VistaFilterChip, 'People'));
    await tester.pumpAndSettle();
    final followed = find.textContaining(
      'started following you',
      findRichText: true,
    );
    await tester.scrollUntilVisible(
      find.byType(VistaFollowButton),
      200,
      scrollable: find
          .descendant(
            of: find.byType(NotificationsScreen),
            matching: find.byType(Scrollable),
          )
          .last,
    );
    expect(followed, findsWidgets);
    expect(find.byType(VistaFollowButton), findsOneWidget);
    // Someone who followed you first gets a Follow back.
    expect(find.text('Follow back'), findsOneWidget);
    await tester.tap(find.byType(VistaFollowButton));
    await tester.pumpAndSettle();
    expect(FollowState.isFollowing('sam.sol'), isTrue);
    expect(find.text('Follow back'), findsNothing);
    // Markets: your market's move opens it.
    await tester.tap(find.widgetWithText(VistaFilterChip, 'Markets'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.textContaining('MAYA ▲4.3% today', findRichText: true),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TraderMarketScreen), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back').last);
    await tester.pumpAndSettle();
    expect(Notifications.unread.value, 0);
    // A swipe clears one, and Undo brings it back.
    final maya = find.textContaining('MAYA ▲4.3% today', findRichText: true);
    await tester.drag(maya, const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(maya, findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(maya, findsOneWidget);
    // The gear opens Settings with Notifications open.
    await tester.tap(find.bySemanticsLabel('Notification settings'));
    await tester.pumpAndSettle();
    expect(find.text('Warn me before liquidation'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Back').last);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Back').last);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Notifications'), findsOneWidget);
  });

  testWidgets('the dots stay on the notes that were unread, under any '
      'filter', (tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Notifications, 4 new'));
    await tester.pumpAndSettle();
    final unread = find.bySemanticsLabel(RegExp(r'^Unread\. '));
    // The four newest notes; calls from follows never take a dot.
    for (final lead in [
      r'kilo\.sol and 11 others',
      r'MAYA ▲4\.3% today',
      r'sam\.sol started',
      'Your ETH long settled right',
    ]) {
      final row = find.bySemanticsLabel(RegExp('^Unread\\. $lead'));
      await tester.scrollUntilVisible(
        row,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(row, findsOneWidget);
    }
    // Older notes have no dot.
    final older = find.bySemanticsLabel(RegExp(r'^Your SOL short settled'));
    await tester.scrollUntilVisible(
      older,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(older, findsOneWidget);
    // Markets: your market's move is new.
    await tester.tap(find.widgetWithText(VistaFilterChip, 'Markets'));
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp(r'^Unread\. MAYA ▲4\.3% today')),
      findsOneWidget,
    );
    expect(unread, findsOneWidget);
    // Positions: the older move against your SOL short, without a dot.
    await tester.tap(find.widgetWithText(VistaFilterChip, 'Positions'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp(r'^SOL ▲3\.8%')), findsOneWidget);
    expect(unread, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a call from someone you follow with their bell on shows in '
      'Notifications as a call card', (tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: VistaTheme.dark(), home: const NotificationsScreen()),
    );
    await tester.pumpAndSettle();
    final take = CallsStore.all.value.firstWhere(
      (t) => t.handle == 'voskov' && t.backed,
    );
    final card = find.byKey(ValueKey(take.id));
    // Following alone doesn't notify: their bell is off.
    expect(FollowState.isFollowing('voskov'), isFalse);
    expect(card, findsNothing);
    FollowState.toggle('voskov');
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    SettingsState.setNotifyFrom('voskov', true);
    addTearDown(SettingsState.reset);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      card,
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(card, findsOneWidget);
    final preview = tester.widget<CallPositionPreview>(
      find.descendant(of: card, matching: find.byType(CallPositionPreview)),
    );
    expect(preview.idea.ticker, 'BTC');
    // Join right from it.
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: card, matching: find.byType(VistaJoinPill)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Open BTC short'), findsOneWidget);
  });

  group('simulation indicator', () {
    const tabs = {
      'Home': HomeScreen,
      'Explore': ExploreScreen,
      'People': PeopleScreen,
      'Account': PortfolioScreen,
    };
    // The spec's two layout checks: iPhone SE and iPhone 14.
    const sizes = <String, (Size, EdgeInsets)>{
      'iPhone SE 375x667': (Size(375, 667), EdgeInsets.only(top: 20)),
      'iPhone 14 390x844': (
        Size(390, 844),
        EdgeInsets.only(top: 47, bottom: 34),
      ),
    };

    Future<void> launch(WidgetTester tester, (Size, EdgeInsets) phone) async {
      final (size, pad) = phone;
      tester.view
        ..physicalSize = size * 3
        ..devicePixelRatio = 3
        ..padding = FakeViewPadding(top: pad.top * 3, bottom: pad.bottom * 3)
        ..viewPadding = FakeViewPadding(
          top: pad.top * 3,
          bottom: pad.bottom * 3,
        );
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
    }

    testWidgets('the bottom nav has four tabs in order and opens each screen', (
      tester,
    ) async {
      await launch(tester, sizes.values.first);
      final nav = find.byType(VistaBottomNav);
      expect(
        tester.widget<VistaBottomNav>(nav).items.map((item) => item.label),
        tabs.keys.toList(),
      );
      for (final MapEntry(key: label, value: screen) in tabs.entries) {
        await tester.tap(
          find.descendant(of: nav, matching: find.bySemanticsLabel(label)),
        );
        await tester.pumpAndSettle();
        expect(find.byType(screen).hitTestable(), findsOneWidget);
      }
    });

    testWidgets('Explore search clears the four-tab dock for the keyboard', (
      tester,
    ) async {
      await launch(tester, phones['small Android 360x640']!);
      await tester.tap(find.bySemanticsLabel('Explore'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Search'));
      await tester.pumpAndSettle();

      final nav = find.byType(VistaBottomNav);
      final input = find.byType(TextField);
      tester.view.viewInsets = const FakeViewPadding(bottom: 270 * 3);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(input).dy, lessThan(640 - 270));
      expect(tester.getTopLeft(nav).dy, greaterThanOrEqualTo(640 - 270));

      await tester.tap(find.text('Cancel'));
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Account').hitTestable(), findsOneWidget);
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets('the pill shows on every tab without overflow on the '
          'smallest phone at ${scale}x text', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await launch(tester, phones['small Android 360x640']!);
        // The pill fits its strip; too small a strip clips it silently.
        final face = find.descendant(
          of: find.bySemanticsLabel(pill),
          matching: find.byType(Material),
        );
        expect(
          tester
              .renderObject<RenderBox>(face)
              .getMaxIntrinsicHeight(double.infinity),
          lessThanOrEqualTo(SimulationIndicator.slot),
        );
        for (final tab in tabs.keys) {
          await tester.tap(find.bySemanticsLabel(tab));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: tab);
          expectPillClear(tester, find.byType(VistaBottomNav));
        }
      });
    }

    for (final MapEntry(key: name, value: phone) in sizes.entries) {
      testWidgets('the pill shows on every tab and inside both order tickets '
          'on $name', (tester) async {
        await launch(tester, phone);
        for (final tab in tabs.keys.toList().reversed) {
          await tester.tap(find.bySemanticsLabel(tab));
          await tester.pumpAndSettle();
          expectPillClear(tester, find.byType(VistaBottomNav));
        }

        // Home's feed ticket.
        await tester.tap(find.widgetWithText(VistaPillButton, 'Long').first);
        await tester.pumpAndSettle();
        final cta = find.byKey(KeypadOrderTicket.placeKey);
        await tester.ensureVisible(cta);
        await tester.pumpAndSettle();
        expectPillClear(tester, cta);
        expectPillClear(tester, find.text('Cash to use').hitTestable());
        Navigator.of(tester.element(cta)).pop();
        await tester.pumpAndSettle();

        // A pushed route, then its ticket.
        await tester.tap(find.text('Details').first);
        await tester.pumpAndSettle();
        expectPillClear(tester, find.byType(VistaPillButton).hitTestable());
        await tester.tap(find.text('Long').last);
        await tester.pumpAndSettle();
        final place = find.byKey(KeypadOrderTicket.placeKey);
        await tester.ensureVisible(place);
        await tester.pumpAndSettle();
        expectPillClear(tester, place);
        expectPillClear(tester, find.text('Cash to use').hitTestable());
        expect(tester.takeException(), isNull);
      });

      testWidgets('the pill shows in the make-market flow on $name', (
        tester,
      ) async {
        Scenario.reset(withMarket: false);
        await launch(tester, phone);
        await tester.tap(find.bySemanticsLabel('Account'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Make a market'));
        await tester.pumpAndSettle();
        expectPillClear(tester, find.byType(VistaPrimaryButton));
        expectPillClear(tester, find.byType(TextField).hitTestable());
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the pill sits above the safe area and the keyboard, opens '
        'one note, and toasts clear it', (tester) async {
      await launch(tester, sizes['iPhone 14 390x844']!);
      Rect badge() => tester.getRect(find.bySemanticsLabel(pill));
      const safe = 844.0 - 34; // above the home indicator
      expect(badge().bottom, lessThanOrEqualTo(safe));
      expect(
        badge().top,
        greaterThanOrEqualTo(safe - SimulationIndicator.slot),
      );
      // A double tap opens one note.
      await tester.tap(find.bySemanticsLabel(pill));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel(pill));
      await tester.pumpAndSettle();
      expect(find.text('Reset demo'), findsOneWidget);
      // Its toast lands above the pill, not under it.
      await tester.tap(find.text('Reset demo'));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(SnackBar)).overlaps(badge()), isFalse);
      // With the keyboard up, the pill rides above it.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300.0 * 3);
      await tester.pumpAndSettle();
      expect(badge().bottom, lessThanOrEqualTo(844.0 - 300));
    });

    testWidgets('Reset demo from the pill closes the sheets and routes built '
        'on the old state, and its toast shows', (tester) async {
      await launch(tester, sizes['iPhone SE 375x667']!);
      // A pushed route with a ticket sheet over it.
      await tester.tap(find.text('Details').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Long').last);
      await tester.pumpAndSettle();
      expect(find.byType(KeypadOrderTicket), findsOneWidget);
      await tester.tap(find.bySemanticsLabel(pill));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset demo'));
      await tester.pumpAndSettle();
      expect(find.byType(KeypadOrderTicket), findsNothing);
      // Back on the root route: the pushed trade page is gone too.
      expect(
        tester.state<NavigatorState>(find.byType(Navigator)).canPop(),
        isFalse,
      );
      expect(
        find.text('Demo reset to fixture-v1').hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
