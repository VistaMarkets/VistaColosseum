import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/trade/caller_thread.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/calls/calls_store.dart';
import 'package:vista_colosseum/features/home/home_feed.dart';
import 'package:vista_colosseum/features/home/home_screen.dart';
import 'package:vista_colosseum/features/live/live_feed.dart';
import 'package:vista_colosseum/features/market/market_mock.dart';
import 'package:vista_colosseum/features/market/receipt_screens.dart';
import 'package:vista_colosseum/features/market/trader_market_screen.dart';
import 'package:vista_colosseum/features/market/your_market_screen.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_mock.dart';
import 'package:vista_colosseum/features/profile/profile_screen.dart';
import 'package:vista_colosseum/features/profile/trader_profile.dart';
import 'package:vista_colosseum/features/settings/settings_state.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

import 'home_screen_test.dart' show phones;

/// The app's font, so text measures as on a device.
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

/// The seeded pair: the same call outcomes behind different paper sizes.
const pair = ('kilo.sol', 'lunaq');

/// Seeded with an open call and nothing settled.
const fresh = 'kestrel';

const unavailableNote = 'No settled calls yet — record unavailable';

/// Any verdicts strip, whatever its count.
final verdicts = RegExp(r'^Last \d+ verdicts$');
const pairCaption =
    'Illustrative index · based on 3 settled calls · as of 26 Sep 14:45';

List<CallReceipt> callsBy(String author) => [
  for (final c in Scenario.callReceipts.value)
    if (c.author == author) c,
];

Finder panelFor(String handle) =>
    find.byWidgetPredicate((w) => w is TraderRecordPanel && w.handle == handle);

Finder inPanel(String handle, Finder f) =>
    find.descendant(of: panelFor(handle), matching: f);

/// The profile header's [label] count, showing [value].
Finder countStat(String label, String value) => find.byWidgetPredicate(
  (w) => w is VistaCountStat && w.label == label && w.value == value,
);

Finder onReceipt(Finder f) =>
    find.descendant(of: find.byType(CallReceiptScreen), matching: f);

/// The profile's scrolling list.
Finder get profileList => find
    .descendant(
      of: find.byType(ListView).last,
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> pumpApp(
  WidgetTester tester, {
  Widget? home,
  Size size = const Size(402, 874),
  EdgeInsets padding = EdgeInsets.zero,
}) async {
  tester.view
    ..physicalSize = size * 3
    ..devicePixelRatio = 3
    ..padding = FakeViewPadding(
      top: padding.top * 3,
      bottom: padding.bottom * 3,
    );
  addTearDown(tester.view.reset);
  // A fresh tree each time: a re-pumped screen would keep the last one's
  // scroll offset.
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    home == null ? const VistaApp() : VistaApp(home: home),
  );
  await tester.pumpAndSettle();
}

/// Switches a profile to [tab] (its label), scrolling the tabs into view.
Future<void> openProfileTab(WidgetTester tester, String tab) async {
  // Scrolled far down, the tabs have left the list; bring them back.
  if (find.text(tab).evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      find.text(tab),
      -300,
      scrollable: profileList,
    );
  }
  final t = find.text(tab).first;
  await tester.ensureVisible(t);
  await tester.pumpAndSettle();
  await tester.tap(t);
  await tester.pumpAndSettle();
}

Future<void> tapAndSettle(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Opens the trader market's record: the Position panel, under the
/// trader's positions.
Future<void> toRecord(WidgetTester tester) async {
  // Last of the four chips: off the row's end on a narrow phone at 1.3x.
  final chip = find.widgetWithText(VistaFilterChip, 'Position');
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('RECENT TRADES'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_loadFonts);

  setUp(() {
    Scenario.reset();
    SettingsState.reset();
  });

  test('two traders, same outcomes, different sizes → equal metrics', () {
    final a = callsBy(pair.$1);
    final b = callsBy(pair.$2);
    // The same outcomes, call for call...
    expect(a, isNotEmpty);
    expect(a.map((c) => c.result), b.map((c) => c.result));
    // ...behind different paper sizes, every one stated, so a record that
    // weighed calls by size would tell the two apart.
    final sizes = [
      for (final c in [...a, ...b]) c.sizeCents,
    ];
    expect(sizes, everyElement(isNotNull));
    expect(a.map((c) => c.sizeCents), isNot(b.map((c) => c.sizeCents)));
    int rightShareBySize(List<CallReceipt> calls) {
      var right = 0, settled = 0;
      for (final c in calls) {
        if (c.result == CallOutcome.open) continue;
        settled += c.sizeCents!;
        if (c.result == CallOutcome.right) right += c.sizeCents!;
      }
      return right * 100 ~/ settled;
    }

    expect(rightShareBySize(a), isNot(rightShareBySize(b)));

    expect(Scenario.record(pair.$1), Scenario.record(pair.$2));
    expect(Scenario.record(pair.$1), (
      settled: 3,
      right: 2,
      wrong: 1,
      open: 1,
      unavailable: 0,
      hitRatePct: 67,
      asOf: Scenario.clock.value,
    ));
  });

  test('the hit rate is an integer percent rounded half up, read from the '
      'call receipts and the clock at the time of asking', () {
    CallReceipt call(int i, CallOutcome? result) => CallReceipt(
      id: 'c$i',
      author: 'x',
      asset: 'BTC',
      result: result,
      settledAt: 'Sep 20',
    );
    // 1 right of 8 settled is 12.5%: half up gives 13, truncation 12. An
    // open call and one with no stated result do not count as settled.
    Scenario.callReceipts.value = [
      call(0, CallOutcome.right),
      for (var i = 1; i < 8; i++) call(i, CallOutcome.wrong),
      call(8, CallOutcome.open),
      call(9, null),
    ];
    final later = Scenario.clock.value.add(const Duration(hours: 2));
    Scenario.clock.value = later;
    expect(Scenario.record('x'), (
      settled: 8,
      right: 1,
      wrong: 7,
      open: 1,
      unavailable: 1,
      hitRatePct: 13,
      asOf: later,
    ));
    // 1 right of 3 is 33.3%: half up gives 33, ceiling 34.
    Scenario.callReceipts.value = [
      call(0, CallOutcome.right),
      call(1, CallOutcome.wrong),
      call(2, CallOutcome.wrong),
    ];
    expect(Scenario.record('x').hitRatePct, 33);
    // Nothing settled: no hit rate at all, not 0%.
    expect(Scenario.record('nobody').hitRatePct, isNull);
    expect(Scenario.record('nobody').settled, 0);
  });

  test('a call settled after the clock is open at the clock; a verdict '
      'with no settlement date is unavailable', () {
    final asOf = Scenario.clock.value;
    // maya.eth's Friday call settled Sep 25, before the 26 Sep clock; her
    // Oct 2 call is Wrong in the fixture but settles after the clock, so
    // it is still open there. One settled call gives her 100%.
    expect(Scenario.record(PortfolioMock.handle), (
      settled: 1,
      right: 1,
      wrong: 0,
      open: 2,
      unavailable: 0,
      hitRatePct: 100,
      asOf: asOf,
    ));
    CallReceipt wrongOn(String settledAt) => CallReceipt(
      id: settledAt,
      author: 'x',
      asset: 'BTC',
      result: CallOutcome.wrong,
      settledAt: settledAt,
    );
    Scenario.callReceipts.value = [
      wrongOn('Sep 26'),
      wrongOn('Sep 27'),
      wrongOn('Tue 16:00'),
    ];
    expect(Scenario.record('x'), (
      settled: 1,
      right: 0,
      wrong: 1,
      open: 1,
      unavailable: 1,
      hitRatePct: 0,
      asOf: asOf,
    ));
    // A day on, the Sep 27 call has settled too.
    Scenario.clock.value = asOf.add(const Duration(days: 1));
    expect(Scenario.record('x').settled, 2);
    expect(Scenario.record('x').open, 0);
  });

  test('a call\'s detail follows the outcome it is shown with', () {
    final oct2 = YourMarketMock.record.singleWhere(
      (c) => c.id == 'maya-eth-4000-oct2',
    );
    final at = Scenario.outcomeAt(oct2, Scenario.clock.value);
    expect(at, CallOutcome.open);
    expect(outcomeDetail(at, oct2.odds), 'published · at 31%');
    expect(outcomeDetail(CallOutcome.wrong, '31%'), 'at 31%');
    expect(outcomeDetail(null, null), 'at unavailable');
    expect(oct2.detail, 'at 31%');
  });

  testWidgets('the user\'s own record and its items agree', (tester) async {
    final m = Scenario.record(PortfolioMock.handle);
    expect((m.settled, m.right, m.wrong, m.open), (1, 1, 0, 2));
    // Tall enough that the whole record list is built.
    await pumpApp(
      tester,
      home: const YourMarketScreen(),
      size: const Size(402, 2400),
    );
    await tester.tap(find.text('Calls'));
    await tester.pumpAndSettle();
    final panel = find.byType(TraderRecordPanel);
    for (final t in ['1 settled', '1 right', '0 wrong', '2 open']) {
      expect(
        find.descendant(of: panel, matching: find.text(t)),
        findsOneWidget,
      );
    }
    expect(
      find.textContaining(TraderRecordPanel.unavailableNote),
      findsNothing,
    );

    // Each item shows the outcome the panel counts.
    final items = find.byType(CallRecordList);
    int shown(String status) => find
        .descendant(of: items, matching: find.text(status))
        .evaluate()
        .length;
    expect(shown('Right'), m.right);
    expect(shown('Wrong'), m.wrong);
    expect(shown('Open'), m.open);
    expect(shown(unavailable), m.unavailable);

    // The Oct 2 call settles after the clock: open, published, unsettled.
    final oct2 = YourMarketMock.record.singleWhere(
      (c) => c.id == 'maya-eth-4000-oct2',
    );
    final entry = find.ancestor(
      of: find.text(oct2.rule!),
      matching: find.byType(VistaTimelineEntry),
    );
    expect(
      find.descendant(of: entry, matching: find.text('Open')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: entry, matching: find.text('published · at 31%')),
      findsOneWidget,
    );
    // Its colour and rail follow the outcome at the clock too, not the
    // fixture's raw Wrong.
    final item = tester.widget<VistaTimelineEntry>(entry);
    expect(item.statusColor, outcomeColor(CallOutcome.open));
    expect(item.railAsset, outcomeRail(CallOutcome.open));
    await tester.tap(find.text(oct2.rule!));
    await tester.pumpAndSettle();
    final receipt = find.byType(CallReceiptScreen);
    expect(
      find.descendant(of: receipt, matching: find.text('Open')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: receipt, matching: find.text('Not settled yet')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: receipt, matching: find.text('Wrong')),
      findsNothing,
    );
  });

  testWidgets('both traders\' panels show the same sample size, hit rate and '
      'as-of time below their plays', (tester) async {
    for (final handle in [pair.$1, pair.$2]) {
      await pumpApp(
        tester,
        home: ProfileScreen(handle: handle, tab: ProfileTab.record),
        // The market and every holding sit above the tabs.
        size: const Size(402, 2400),
      );
      expect(inPanel(handle, find.text(pairCaption)), findsOneWidget);
      expect(inPanel(handle, find.text('Hit rate 67%')), findsOneWidget);
      expect(inPanel(handle, find.text('3 settled')), findsOneWidget);
      // The header shows the same derived counts, not stored ones.
      expect(countStat('Settled', '3'), findsOneWidget);
      expect(countStat('Right', '2'), findsOneWidget);
      // History lists their plays first, the record under them.
      expect(find.text('PLAYS'), findsOneWidget);
      expect(
        tester.getRect(panelFor(handle)).top,
        greaterThanOrEqualTo(tester.getRect(find.text('PLAYS')).bottom),
      );
      // Their three settled calls, not a stored ten.
      expect(find.bySemanticsLabel('Last 3 verdicts'), findsOneWidget);
    }
  });

  testWidgets('a call with no outcome shows in the panel as unavailable, '
      'never dropped', (tester) async {
    CallReceipt noOutcome(String author) =>
        CallReceipt(id: '$author-none', author: author, asset: 'SOL');
    Scenario.callReceipts.value = [
      ...Scenario.callReceipts.value,
      noOutcome(pair.$1),
      noOutcome(fresh),
    ];
    await pumpApp(
      tester,
      home: ProfileScreen(handle: pair.$1, tab: ProfileTab.record),
      // The market and every holding sit above the tabs.
      size: const Size(402, 2400),
    );
    expect(inPanel(pair.$1, find.text('1 unavailable')), findsOneWidget);
    expect(inPanel(pair.$1, find.text('3 settled')), findsOneWidget);
    await pumpApp(
      tester,
      home: const ProfileScreen(handle: fresh, tab: ProfileTab.record),
      // The market and every holding sit above the tabs.
      size: const Size(402, 2400),
    );
    expect(
      inPanel(fresh, find.text('$unavailableNote · 1 unavailable')),
      findsOneWidget,
    );
  });

  testWidgets('a receipt whose verdict the clock cannot place shows no '
      'result and no settlement time', (tester) async {
    final nara = Scenario.callReceipts.value.singleWhere(
      (c) => c.id == 'nara-btc-66k-tue',
    );
    expect(Scenario.outcomeAt(nara, Scenario.clock.value), isNull);
    await pumpApp(tester, home: CallReceiptScreen(receipt: nara));
    expect(onReceipt(find.text(nara.settledAt!)), findsNothing);
    // Entry price, paper size, result and settlement time.
    expect(onReceipt(find.text(unavailable)), findsNWidgets(4));
  });

  testWidgets('the verdicts strip shows the trader\'s last 10 settled calls, '
      'oldest to newest, and no open call', (tester) async {
    CallReceipt call(int i, CallOutcome result) => CallReceipt(
      id: 'v$i',
      author: 'nara',
      asset: 'BTC',
      result: result,
      settledAt: result == CallOutcome.open ? null : 'Sep 20',
    );
    // Twelve settled calls and an open one, oldest first: the strip keeps
    // the last ten settled, in order.
    final calls = [
      call(0, CallOutcome.wrong),
      call(1, CallOutcome.wrong),
      for (var i = 2; i < 11; i++) call(i, CallOutcome.right),
      call(11, CallOutcome.open),
      call(12, CallOutcome.wrong),
    ];
    Scenario.callReceipts.value = calls;
    await pumpApp(
      tester,
      home: const ProfileScreen(handle: 'nara', tab: ProfileTab.record),
      // The market and every holding sit above the tabs.
      size: const Size(402, 2400),
    );
    // nara's page is private, so it opens on Calls; nara has a market, so
    // it has a Record (someone without a market has none).
    await tester.tap(find.text('Record'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Last 10 verdicts'), findsOneWidget);
    final dots = tester.widgetList<DecoratedBox>(
      find.descendant(
        of: find.byType(VerdictStrip),
        matching: find.byType(DecoratedBox),
      ),
    );
    expect(
      [for (final d in dots) (d.decoration as BoxDecoration).color],
      [
        for (final c in [...calls.sublist(2, 11), calls[12]]) c.color,
      ],
    );
  });

  testWidgets('zero-history trader → unavailable state, no crash', (
    tester,
  ) async {
    expect(Scenario.record(fresh).settled, 0);
    expect(callsBy(fresh), isNotEmpty); // calls, none settled
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final MapEntry(key: name, value: (size, padding)) in phones.entries) {
      await pumpApp(
        tester,
        home: const ProfileScreen(handle: fresh, tab: ProfileTab.record),
        size: size,
        padding: padding,
      );
      expect(tester.takeException(), isNull, reason: name);
      // Below the fold on a small phone, now the market button is pinned
      // under the page.
      await tester.scrollUntilVisible(
        find.text(unavailableNote),
        200,
        scrollable: profileList,
      );
      expect(inPanel(fresh, find.text(unavailableNote)), findsOneWidget);
      // The header counts what the store holds: nothing settled.
      expect(countStat('Settled', '0'), findsOneWidget, reason: name);
      expect(countStat('Right', '0'), findsOneWidget, reason: name);
      // No index chart and no index copy.
      expect(find.byType(ProfileIndexChart), findsNothing, reason: name);
      expect(find.bySemanticsLabel(verdicts), findsNothing, reason: name);
      expect(find.textContaining('Illustrative index'), findsNothing);
      expect(find.textContaining('Hit rate'), findsNothing);
      // Calls shows their feed call as a post, and still links to
      // the open call's receipt.
      await openProfileTab(tester, 'Calls');
      expect(tester.takeException(), isNull, reason: name);
      expect(find.byType(ThreadPost), findsWidgets, reason: name);
      expect(find.text('All receipts ›'), findsOneWidget, reason: name);
    }

    // The trader market's Record panel is their trading, not their calls:
    // no settled calls doesn't empty it, and it draws no call record.
    expect(TraderProfile.of(fresh).plays, isNotEmpty);
    await pumpApp(tester, home: const TraderMarketScreen(handle: fresh));
    await toRecord(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('RECENT TRADES'), findsOneWidget);
    expect(find.text(unavailableNote), findsNothing);
    expect(panelFor(fresh), findsNothing);
    expect(find.textContaining('Illustrative index'), findsNothing);
  });

  testWidgets('the record panel renders without overflow at 1.3x on every '
      'phone, its last call clear of the pill', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final MapEntry(key: name, value: (size, padding)) in phones.entries) {
      await pumpApp(
        tester,
        home: ProfileScreen(handle: pair.$1, tab: ProfileTab.record),
        size: size,
        padding: padding,
      );
      final caption = find.text(pairCaption);
      await tester.scrollUntilVisible(caption, 200, scrollable: profileList);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: name);
      await openProfileTab(tester, 'Calls');
      expect(tester.takeException(), isNull, reason: name);

      // The trader market's Record panel, at the same scale.
      await pumpApp(
        tester,
        home: TraderMarketScreen(handle: pair.$1),
        size: size,
        padding: padding,
      );
      await toRecord(tester);
      expect(tester.takeException(), isNull, reason: name);
      expect(find.text('RECENT TRADES'), findsOneWidget, reason: name);
    }
  });

  testWidgets('a trader with no calls or receipts gets no CALLS heading', (
    tester,
  ) async {
    const none = 'pip.eth';
    expect(callsBy(none), isEmpty);
    await pumpApp(
      tester,
      home: const ProfileScreen(handle: none, tab: ProfileTab.calls),
      size: const Size(402, 2400),
    );
    expect(find.text('CALLS'), findsNothing);
    expect(find.text('All receipts ›'), findsNothing);

    // A trader with calls keeps it, at the same size.
    await pumpApp(
      tester,
      home: const ProfileScreen(handle: 'lunaq', tab: ProfileTab.calls),
      size: const Size(402, 2400),
    );
    expect(find.text('CALLS'), findsOneWidget);
  });

  testWidgets('Profile CALLS shows the trader\'s calls as call cards, and '
      'All receipts lists their receipts, each opening its receipt', (
    tester,
  ) async {
    const handle = 'lunaq';
    final calls = callsBy(handle);
    await pumpApp(
      tester,
      home: const ProfileScreen(handle: handle, tab: ProfileTab.calls),
      size: const Size(402, 2400),
    );
    final takes = CallsStore.all.value.where((t) => t.handle == handle);
    expect(find.byType(ThreadPost), findsNWidgets(takes.length));
    expect(find.byType(CallRecordItem), findsNothing);
    await tapAndSettle(tester, find.text('All receipts ›'));
    expect(find.byType(CallRecordItem), findsNWidgets(calls.length));
    // The one generic sample every profile used to show is gone.
    for (final sample in [
      r'SOL loses $190 by Sep 15',
      r'BTC reclaims $66,000 by Tue',
    ]) {
      expect(find.text(sample), findsNothing);
    }
    for (final c in calls) {
      await tapAndSettle(tester, find.text(c.rule!));
      expect(onReceipt(find.text(c.rule!)), findsOneWidget);
      expect(onReceipt(find.text(handle)), findsOneWidget);
      expect(onReceipt(find.text(c.status)), findsOneWidget);
      expect(onReceipt(find.text(formatCents(c.sizeCents!))), findsOneWidget);
      Navigator.of(tester.element(find.byType(CallReceiptScreen))).pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('the trader-market Record panel is Figma 473:5438: win rate '
      'and average leverage over closed trades, the last three in a card, '
      'and no call record', (tester) async {
    final handle = pair.$1;
    final plays = TraderProfile.of(handle).plays;
    expect(plays, isNotEmpty);
    await pumpApp(
      tester,
      home: TraderMarketScreen(handle: handle),
      size: const Size(402, 1600),
    );
    await toRecord(tester);
    final wins = plays.where((p) => p.inProfit).length;
    expect(find.text('WIN RATE'), findsOneWidget);
    // Too few trades for a rate to mean anything: the count as the figure,
    // and when the rate starts under it. Never a word where a number goes.
    expect(find.text('New'), findsNothing);
    if (plays.length >= minSettledForRate) {
      expect(
        find.text('${(100 * wins / plays.length).round()}%'),
        findsOneWidget,
      );
      expect(find.text('$wins of ${plays.length} trades'), findsOneWidget);
    } else {
      expect(find.text('$wins of ${plays.length}'), findsOneWidget);
      expect(find.text('Rate after $minSettledForRate trades'), findsOneWidget);
    }
    expect(find.text('AVG LEVERAGE'), findsOneWidget);
    // Figma's drawdown and hold time have no data behind them.
    expect(find.text('MAX DRAWDOWN'), findsNothing);
    expect(find.text('AVG HOLD'), findsNothing);
    // Recent trades: the last three, the side in its colour and when it
    // settled on the line under it.
    final first = plays.first;
    final side = '${first.side.label.toUpperCase()} ${first.leverage}x';
    final line = first.when.toUpperCase();
    expect(find.text(line), findsOneWidget);
    expect(
      tester.widget<Text>(find.text(side).first).style?.color,
      first.side.color,
    );
    // The call record lives on the profile, not here.
    expect(find.text('CALL RECORD'), findsNothing);
    expect(find.byType(CallRecordItem), findsNothing);
    expect(panelFor(handle), findsNothing);
    await tapAndSettle(tester, find.text(line));
    expect(find.text(first.pnl), findsWidgets);
  });

  testWidgets('Record since dates from the trader\'s first call, and a '
      'trader with no calls has no Record since line', (tester) async {
    expect(callsBy(pair.$1).first.entryAt, 'Sep 8');
    await pumpApp(
      tester,
      home: ProfileScreen(handle: pair.$1, tab: ProfileTab.record),
      // The market and every holding sit above the tabs.
      size: const Size(402, 2400),
    );
    expect(find.text('Since Sep 8'), findsOneWidget);

    expect(callsBy('kaito.eth'), isEmpty);
    await pumpApp(
      tester,
      home: const ProfileScreen(handle: 'kaito.eth', tab: ProfileTab.record),
      // The market and every holding sit above the tabs.
      size: const Size(402, 2400),
    );
    expect(find.textContaining(RegExp(r'^Since ')), findsNothing);
  });

  testWidgets('feed card trader link opens the record panel', (tester) async {
    await pumpApp(tester);
    final feed = tester.widget<PageView>(find.byType(PageView).first);
    feed.controller!.jumpToPage(
      homeFeed.indexWhere((i) => HomeFeed.ideaOf(i).callerHandle == pair.$1),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(pair.$1).hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
    // On Record, under their market and holdings.
    await tester.scrollUntilVisible(
      find.text(pairCaption),
      300,
      scrollable: profileList,
    );
    expect(inPanel(pair.$1, find.text(pairCaption)), findsOneWidget);
    expect(inPanel(pair.$1, find.text('Hit rate 67%')), findsOneWidget);
  });

  testWidgets('each panel shows its own trader\'s record, right and wrong '
      'apart', (tester) async {
    // kilo.sol has 2 right and 1 wrong, so swapped labels would show.
    await pumpApp(
      tester,
      home: ProfileScreen(handle: pair.$1, tab: ProfileTab.record),
      size: const Size(402, 2400),
    );
    expect(inPanel(pair.$1, find.text('2 right')), findsOneWidget);
    expect(inPanel(pair.$1, find.text('1 wrong')), findsOneWidget);
    expect(inPanel(pair.$1, find.text('1 open')), findsOneWidget);

    // nara's record is not the pair's, so a panel that drew stored figures
    // or another trader's record would show the wrong numbers.
    final m = Scenario.record('nara');
    expect(m.hitRatePct, isNotNull);
    expect(m.settled, isNot(Scenario.record(pair.$1).settled));
    await pumpApp(
      tester,
      home: const ProfileScreen(handle: 'nara'),
      size: const Size(402, 2400),
    );
    await tester.tap(find.text('Record'));
    await tester.pumpAndSettle();
    expect(
      inPanel(
        'nara',
        find.textContaining('based on ${m.settled} settled call'),
      ),
      findsOneWidget,
    );
    expect(inPanel('nara', find.text('${m.settled} settled')), findsOneWidget);
    expect(
      inPanel('nara', find.text('Hit rate ${m.hitRatePct}%')),
      findsOneWidget,
    );
    expect(inPanel('nara', find.text('${m.open} open')), findsOneWidget);

    // Your market's panel is the user's own.
    await pumpApp(
      tester,
      home: const YourMarketScreen(),
      size: const Size(402, 2400),
    );
    await tester.tap(find.text('Calls'));
    await tester.pumpAndSettle();
    expect(panelFor(PortfolioMock.handle), findsOneWidget);
  });

  testWidgets('a mounted panel follows the demo clock', (tester) async {
    expect(Scenario.record('nara').hitRatePct, isNotNull);
    await pumpApp(
      tester,
      home: const ProfileScreen(handle: 'nara'),
      size: const Size(402, 2400),
    );
    await tester.tap(find.text('Record'));
    await tester.pumpAndSettle();
    Scenario.clock.value = Scenario.clock.value.add(
      const Duration(days: 1, hours: 2),
    );
    await tester.pumpAndSettle();
    expect(
      inPanel('nara', find.textContaining('as of 27 Sep 16:45')),
      findsOneWidget,
    );
  });

  testWidgets('mounted record items follow the demo clock', (tester) async {
    final oct2 = YourMarketMock.record.singleWhere(
      (c) => c.id == 'maya-eth-4000-oct2',
    );
    final start = Scenario.clock.value;
    // The Oct 2 call's status in whichever list is on screen.
    Finder status(String s) => find.descendant(
      of: find.ancestor(
        of: find.text(oct2.rule!),
        matching: find.byType(VistaTimelineEntry),
      ),
      matching: find.text(s),
    );
    for (final home in [
      const YourMarketScreen(),
      const ReceiptsScreen(author: PortfolioMock.handle),
    ]) {
      Scenario.clock.value = start;
      await pumpApp(tester, home: home, size: const Size(402, 2400));
      if (home is YourMarketScreen) {
        await tester.tap(find.text('Calls'));
        await tester.pumpAndSettle();
      }
      expect(status('Open'), findsOneWidget, reason: '${home.runtimeType}');
      // Oct 2 reached: the call has settled Wrong.
      Scenario.clock.value = start.add(const Duration(days: 6));
      await tester.pumpAndSettle();
      expect(status('Wrong'), findsOneWidget, reason: '${home.runtimeType}');
    }
  });

  testWidgets('the trader market\'s open-calls chip counts the trader\'s '
      'open calls', (tester) async {
    // A second open call, so a fixed "1 open call" would show.
    Scenario.callReceipts.value = [
      ...Scenario.callReceipts.value,
      const CallReceipt(
        id: 'kilo-extra-open',
        author: 'kilo.sol',
        asset: 'BTC',
        result: CallOutcome.open,
      ),
    ];
    await pumpApp(tester, home: TraderMarketScreen(handle: pair.$1));
    expect(find.text('2 open calls'), findsOneWidget);
  });
}
