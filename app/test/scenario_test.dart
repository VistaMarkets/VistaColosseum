import 'dart:async';
import 'dart:math' as math;
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_widgets.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_screen.dart';
import 'package:vista_colosseum/core/numeric/decimal_ops.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/account/account_state.dart';
import 'package:vista_colosseum/features/account/account_top_bar.dart';
import 'package:vista_colosseum/features/home/likes_state.dart';
import 'package:vista_colosseum/features/home/mock_trade_idea.dart';
import 'package:vista_colosseum/features/live/live_feed.dart';
import 'package:vista_colosseum/features/people/follow_list_screen.dart';
import 'package:vista_colosseum/features/people/follow_mock.dart';
import 'package:vista_colosseum/features/portfolio/orders_state.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_mock.dart';
import 'package:vista_colosseum/features/profile/profile_screen.dart';
import 'package:vista_colosseum/features/settings/settings_screen.dart';
import 'package:vista_colosseum/features/settings/settings_state.dart';
import 'package:vista_colosseum/features/watchlist/watchlist_state.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

/// Every value the store holds, in a fixed order, for deep comparison.
/// A field added to [Scenario] must be added here and to [mutateEverything].
List<Object?> state() => [
  Scenario.cashCents.value,
  Scenario.positions.value,
  Scenario.openOrders.value,
  Scenario.hasMarket.value,
  Scenario.ticker.value,
  Scenario.marketId.value,
  Scenario.listedAt.value,
  Scenario.liked.value,
  Scenario.favoriteAssets.value,
  Scenario.favoriteTraders.value,
  Scenario.followers.value,
  Scenario.following.value,
  Scenario.followed.value,
  Scenario.clock.value,
  Scenario.receipts.value,
  Scenario.stalePrices.value,
  Scenario.feeEntries.value,
  Scenario.callReceipts.value,
  Scenario.marketsLoadFails.value,
  Scenario.activePersona.value,
  // Both personas' books, active and parked (the active ones lead above).
  for (final p in Persona.values) ...[
    Scenario.booksOf(p).cashCents,
    Scenario.booksOf(p).positions,
    Scenario.booksOf(p).openOrders,
    Scenario.booksOf(p).receipts,
  ],
];

/// Changes every field, through the app's own helpers where they exist.
void mutateEverything() {
  Scenario.cashCents.value -= 1000;
  Scenario.positions.value = Scenario.positions.value.sublist(1);
  OrdersState.remove(OrdersState.open.value.first);
  // Flips the listing from its seed, whichever way HAS_MARKET started it.
  final listed = Scenario.hasMarket.value;
  AccountState.listMarket('ZED');
  Scenario.hasMarket.value = !listed;
  LikesState.toggle(mockFeed.first);
  WatchlistState.toggleAsset('ZED');
  WatchlistState.toggleTrader('zed');
  Scenario.followers.value = const [];
  Scenario.following.value = const [];
  Scenario.followed.value = {...Scenario.followed.value, 'zed'};
  Scenario.clock.value = Scenario.clock.value.add(const Duration(hours: 1));
  Scenario.refreshPrice('AVAX');
  Scenario.placeOrder(ethLong('mutate', units: d('0.01')));
  Scenario.feeEntries.value = Scenario.feeEntries.value.sublist(1);
  Scenario.callReceipts.value = Scenario.callReceipts.value.sublist(1);
  Scenario.marketsLoadFails.value = true;
  // The copier takes over: the creator's mutated books park, and the
  // copier's change too.
  Scenario.switchPersona();
  Scenario.placeOrder(ethLong('copier', units: d('0.01')));
  Scenario.placeOrder(
    OrderIntent(
      actionId: 'copier-limit',
      symbol: 'ETH',
      name: 'Ethereum',
      side: TradeSide.long,
      units: d('0.01'),
      price: d('2900'),
      leverage: 10,
      kind: OrderKind.limit,
    ),
  );
}

/// A market long on ETH at its session price, 10x unless told otherwise.
OrderIntent ethLong(String actionId, {Decimal? units, int lev = 10}) =>
    OrderIntent(
      actionId: actionId,
      symbol: 'ETH',
      name: 'Ethereum',
      side: TradeSide.long,
      units: units ?? d('0.12345'),
      price: d('2968.40'),
      leverage: lev,
    );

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

void main() {
  setUpAll(_loadFonts);

  // Read before any test touches the store: the values the app starts with.
  final seed = state();

  setUp(() {
    Scenario.reset();
    SettingsState.reset();
  });

  test('seed → mutate everything → reset equals the fresh seed', () {
    mutateEverything();
    final mutated = state();
    for (var i = 0; i < seed.length; i++) {
      expect(mutated[i], isNot(equals(seed[i])), reason: 'field $i unchanged');
    }
    Scenario.reset();
    expect(state(), equals(seed));
  });

  test('reset twice yields equal state', () {
    mutateEverything();
    Scenario.reset();
    final once = state();
    Scenario.reset();
    expect(state(), equals(once));
    expect(once, equals(seed));
  });

  testWidgets('Settings has no demo rows: reset and persona live in the '
      'Simulated pill', (tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Account'));
    await tester.pumpAndSettle();
    unawaited(
      Navigator.of(tester.element(find.byType(PortfolioScreen)))
          .push(SettingsScreen.route()),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Log out'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Reset demo'), findsNothing);
    expect(find.text('Demo persona'), findsNothing);
    expect(find.text('Trading permission'), findsNothing);
  });

  testWidgets('the simulated pill explains itself; its Reset demo is the '
      'Settings reset', (tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    mutateEverything();
    DisplayPrefs.longOnRight.value = true;
    await tester.pumpAndSettle();

    const note =
        'All prices, fills, balances and results are simulated. '
        'Nothing leaves this device.';
    await tester.tap(find.textContaining('Simulated · fixture-v1'));
    await tester.pumpAndSettle();
    expect(find.text(note), findsOneWidget);
    await tester.tap(find.text('Reset demo'));
    await tester.pumpAndSettle();
    expect(find.text(note), findsNothing); // the note closes
    expect(find.text('Demo reset to fixture-v1'), findsOneWidget);
    expect(state(), equals(seed));
    expect(DisplayPrefs.longOnRight.value, isFalse);
  });

  testWidgets('Wallet lists the positions held in Scenario', (tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Scenario.positions.value = [PortfolioMock.positions.last];
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Account'));
    await tester.pumpAndSettle();
    expect(find.byType(PortfolioPositionRow), findsOneWidget);
    // No Ethereum position (a pending ETH order still lists under it).
    expect(
      find.descendant(
        of: find.byType(PortfolioPositionRow),
        matching: find.text('Ethereum'),
      ),
      findsNothing,
    );
  });

  testWidgets('the top bar and Settings name the active persona', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Scenario.switchPersona();
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    final topBar = find.byType(AccountTopBar);
    Finder inBar(String text) =>
        find.descendant(of: topBar, matching: find.text(text));
    // The handle names the owner of the cash shown under it.
    expect(inBar(PortfolioMock.copierHandle), findsOneWidget);
    expect(inBar(PortfolioMock.handle), findsNothing);
    expect(inBar(formatCents(PortfolioMock.copierCashCents)), findsOneWidget);

    await tester.pumpWidget(const VistaApp(home: SettingsScreen()));
    await tester.pumpAndSettle();
    expect(find.text(PortfolioMock.copierHandle), findsOneWidget);
    expect(find.text(PortfolioMock.handle), findsNothing);
  });

  testWidgets('Home, detail and Account read one position from Scenario', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    // One set of values, written only to the store.
    Scenario.cashCents.value = 1000000; // $10,000
    Scenario.positions.value = [PortfolioMock.positions.last];
    AccountState.listMarket('ZED');
    Scenario.favoriteAssets.value = const [
      'BTC',
    ]; // ETH, the first call, unstarred
    final topBar = find.byType(AccountTopBar);
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();

    // Home: the top-bar cash. (The card's like left with its side rail.)
    expect(
      find.descendant(of: topBar, matching: find.text(r'$10,000.00')),
      findsOneWidget,
    );

    // Cash moves while the app is up; what is shown follows it.
    Scenario.cashCents.value = 1234500;
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: topBar, matching: find.text(r'$12,345.00')),
      findsOneWidget,
    );

    // Detail: the star is the store's favourite.
    await tester.tap(find.text('Details').first);
    await tester.pumpAndSettle();
    expect(
      tester.widget<VistaWatchButton>(find.byType(VistaWatchButton)).watched,
      isFalse,
    );
    Navigator.of(tester.element(find.byType(VistaWatchButton))).pop();
    await tester.pumpAndSettle();

    // Portfolio: cash in the top bar, the pager and the cash line, the
    // one position, the listed market.
    await tester.tap(find.bySemanticsLabel('Account'));
    await tester.pumpAndSettle();
    expect(find.text(r'$12,345.00'), findsNWidgets(3));
    expect(find.text(r'$12,480.00'), findsNothing);
    expect(find.byType(PortfolioPositionRow), findsOneWidget);
    // No Ethereum position (a pending ETH order still lists under it).
    expect(
      find.descendant(
        of: find.byType(PortfolioPositionRow),
        matching: find.text('Ethereum'),
      ),
      findsNothing,
    );
    expect(find.text(r'$ZED MARKET CAP'), findsOneWidget);

    // Your market: the listed ticker, not the fixture's.
    final card = find.bySemanticsLabel(RegExp(r'^Your market,'));
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.text('ZED'), findsOneWidget);
    expect(find.text('MAYA'), findsNothing);
  });

  testWidgets('placeOrder rounds once and review, receipt and Wallet totals '
      'reconcile', (tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final seedPositions = Scenario.positions.value.length;
    // 0.12345 ETH at $2,968.40 is $366.44898: rounds to 36645 cents. Margin
    // comes from those rounded cents (3664.5 → 3665), not the raw 3664.49.
    final intent = ethLong('a-1');
    // What the review sheet shows, before anything is placed.
    expect(intent.notionalCents, 36645);
    expect(intent.marginCents, 3665);
    expect(intent.feeCents, 18); // 36645 × 5 bps, rounded down
    expect(intent.totalCents, 3683);
    expect(Scenario.cashCents.value, PortfolioMock.cashCents);

    final result = Scenario.placeOrder(intent);
    final receipt = (result as OrderFilled).receipt;
    expect(
      [receipt.notionalCents, receipt.marginCents, receipt.feeCents],
      [36645, 3665, 18],
    );
    expect(receipt.totalCents, intent.totalCents);
    expect(Scenario.receipts.value, [receipt]);
    expect(Scenario.cashCents.value, PortfolioMock.cashCents - 3683);
    expect(Scenario.positions.value, hasLength(seedPositions + 1));
    final position = Scenario.positions.value.first;
    expect(position.id, 'a-1');
    expect([position.notionalCents, position.marginCents], [36645, 3665]);

    // Wallet: one more position, its size the stored cents.
    await tester.pumpWidget(const VistaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Account'));
    await tester.pumpAndSettle();
    // The widget shows the first three; See all has the rest.
    expect(
      find.byType(PortfolioPositionRow),
      findsNWidgets(math.min(seedPositions + 1, PortfolioPositions.shown)),
    );
    // Cash less margin + fee, to the cent, in the top bar, the headline and
    // the cash line; a live tick of the balance feed doesn't move it off
    // the store.
    expect(formatCents(Scenario.cashCents.value), r'$12,443.17');
    expect(find.text(r'$12,443.17'), findsNWidgets(3));
    final feed = LiveFeed.watch(
      'portfolio',
      Decimal.fromInt(Scenario.cashCents.value).shift(-2),
      d('9'),
    ) as ValueNotifier<Decimal>;
    feed.value += d('9');
    await tester.pump();
    expect(find.text(r'$12,443.17'), findsNWidgets(3));
    await tester.ensureVisible(find.text('Ethereum').first);
    await tester.tap(find.text('Ethereum').first);
    await tester.pumpAndSettle();
    expect(find.textContaining(r'$366.45 / '), findsOneWidget); // SIZE
  });

  test('placeOrder with a repeated actionId returns the first result', () {
    final seedPositions = Scenario.positions.value.length;
    final first = Scenario.placeOrder(ethLong('a-1')) as OrderFilled;
    final cash = Scenario.cashCents.value;
    final second = Scenario.placeOrder(ethLong('a-1'));
    expect((second as OrderFilled).receipt, same(first.receipt));
    expect(Scenario.positions.value, hasLength(seedPositions + 1));
    expect(Scenario.receipts.value, hasLength(1));
    expect(Scenario.cashCents.value, cash);
  });

  test(
    'a stale price fails with no change; refreshed, the action fills once',
    () {
      final avax = OrderIntent(
        actionId: 'a-avax',
        symbol: 'AVAX',
        name: 'Avalanche',
        side: TradeSide.long,
        units: d('10'),
        price: d('38.20'),
        leverage: 5,
      );
      final before = state();
      expect(
        Scenario.placeOrder(avax),
        isA<OrderFailed>().having((f) => f.reason, 'reason', 'Price expired'),
      );
      expect(state(), equals(before));
      Scenario.refreshPrice('AVAX');
      expect(Scenario.placeOrder(avax), isA<OrderFilled>());
      expect(Scenario.placeOrder(avax), isA<OrderFilled>());
      expect(Scenario.receipts.value, hasLength(1));
      expect(
        Scenario.positions.value,
        hasLength((before[1]! as List).length + 1),
      );
    },
  );

  test('more than cash covers fails and changes nothing', () {
    final before = state();
    final big = ethLong('a-big', units: d('100')); // $296,840 at 10x: $29,684
    expect(
      Scenario.placeOrder(big),
      isA<OrderFailed>().having((f) => f.reason, 'reason', notEnoughFunds),
    );
    expect(state(), equals(before));
  });

  test('a size the cent math cannot hold fails and changes nothing', () {
    final before = state();
    // BTC 1.37e12 units at 1x: ~$92 quadrillion, past int64 cents once a
    // fee is added. It must fail as unaffordable, never wrap and credit.
    final huge = OrderIntent(
      actionId: 'a-huge',
      symbol: 'BTC',
      name: 'Bitcoin',
      side: TradeSide.long,
      units: d('1370000000000'),
      price: d('67412'),
      leverage: 1,
    );
    expect(huge.totalCents, greaterThan(Scenario.cashCents.value));
    expect(
      Scenario.placeOrder(huge),
      isA<OrderFailed>().having((f) => f.reason, 'reason', notEnoughFunds),
    );
    // The same size at a leverage that shrinks its margin under cash: the
    // notional itself is past what the store holds.
    final levered = OrderIntent(
      actionId: 'a-levered',
      symbol: 'BTC',
      name: 'Bitcoin',
      side: TradeSide.long,
      units: d('1370000000000'),
      price: d('67412'),
      leverage: 1 << 50,
    );
    expect(levered.marginCents, lessThan(Scenario.cashCents.value));
    expect(levered.totalCents, greaterThan(0));
    expect(
      Scenario.placeOrder(levered),
      isA<OrderFailed>().having((f) => f.reason, 'reason', 'Size too large'),
    );
    expect(state(), equals(before));
  });

  test('the fee rounds down, once (VC-ORD-003)', () {
    // 2 ETH at $2,968.40 is $5,936.80; 5 bps of it is 296.84 cents, which
    // a round-half-up would make 297.
    final intent = ethLong('a-fee', units: d('2'));
    expect([intent.notionalCents, intent.marginCents], [593680, 59368]);
    expect(intent.feeCents, 296);
    final receipt = (Scenario.placeOrder(intent) as OrderFilled).receipt;
    expect(receipt.feeCents, 296);
    expect(Scenario.cashCents.value, PortfolioMock.cashCents - 59368 - 296);
  });

  test('reduce only with nothing the other way is refused; a reduce-only '
      'limit rests', () {
    OrderIntent intent(OrderKind kind) => OrderIntent(
      actionId: 'a-reduce-${kind.name}',
      symbol: 'ETH',
      name: 'Ethereum',
      side: TradeSide.long,
      units: d('0.5'),
      price: d('2900'),
      leverage: 5,
      kind: kind,
      reduceOnly: true,
    );
    final before = state();
    expect(
      Scenario.placeOrder(intent(OrderKind.market)),
      isA<OrderFailed>().having(
        (f) => f.reason,
        'reason',
        'No ETH short to reduce', // the seed holds an ETH long
      ),
    );
    expect(state(), equals(before));
    final rested = Scenario.placeOrder(intent(OrderKind.limit));
    expect((rested as OrderResting).order.reduceOnly, isTrue);
  });

  group('reduce only (market)', () {
    // The seed's ETH long: $4,000 at 5x, $800 margin, +$90.
    OrderIntent ethShort(String id, String units) => OrderIntent(
      actionId: id,
      symbol: 'ETH',
      name: 'Ethereum',
      side: TradeSide.short,
      units: d(units),
      price: d('2000'),
      leverage: 5,
      kind: OrderKind.market,
      reduceOnly: true,
    );
    PortfolioPosition eth() =>
        Scenario.positions.value.firstWhere((p) => p.detail.symbol == 'ETH');

    test('shrinks the long by its size, with margin and P/L in proportion; '
        'only the fee comes from cash', () {
      final count = Scenario.positions.value.length;
      final intent = ethShort('r-half', '1'); // $2,000 of $4,000
      final r = Scenario.placeOrder(intent) as OrderReduced;
      expect([r.reducedCents, r.closed], [200000, false]);
      expect(Scenario.positions.value, hasLength(count));
      expect(
        [eth().notionalCents, eth().marginCents, eth().pnl, eth().detail.pnl],
        [200000, 40000, r'+$45', r'+$45.00'],
      );
      expect(eth().side, TradeSide.long);
      expect(
        Scenario.cashCents.value,
        PortfolioMock.cashCents - intent.feeCents,
      );
      // The same action again changes nothing more.
      expect(identical(Scenario.placeOrder(intent), r), isTrue);
      expect(eth().notionalCents, 200000);
    });

    test('an order at least as big closes it and never flips it', () {
      final count = Scenario.positions.value.length;
      final r = Scenario.placeOrder(ethShort('r-all', '5')) as OrderReduced;
      expect([r.reducedCents, r.closed], [400000, true]);
      expect(Scenario.positions.value, hasLength(count - 1));
      expect(
        Scenario.positions.value.where(
          (p) => p.detail.symbol == 'ETH' && p.side == TradeSide.short,
        ),
        isEmpty,
      );
    });
  });

  test('an unset, zero or negative take profit or stop loss is refused', () {
    OrderIntent intent(String id, {Decimal? tp, Decimal? sl}) => OrderIntent(
      actionId: id,
      symbol: 'ETH',
      name: 'Ethereum',
      side: TradeSide.long,
      units: d('0.1'),
      price: d('2968.40'),
      leverage: 10,
      takeProfit: tp,
      stopLoss: sl,
    );
    final before = state();
    for (final (i, reason) in [
      (intent('a-tp0', tp: d('0'), sl: d('2900')), 'Enter a take profit'),
      (intent('a-tpneg', tp: d('-1'), sl: d('2900')), 'Enter a take profit'),
      (intent('a-sl0', tp: d('3100'), sl: d('0')), 'Enter a stop loss'),
      (intent('a-slneg', tp: d('3100'), sl: d('-1')), 'Enter a stop loss'),
    ]) {
      expect(
        Scenario.placeOrder(i),
        isA<OrderFailed>().having((f) => f.reason, 'reason', reason),
        reason: i.actionId,
      );
    }
    expect(state(), equals(before));
    expect(
      Scenario.placeOrder(intent('a-exits', tp: d('3100'), sl: d('2900'))),
      isA<OrderFilled>(),
    );
  });

  test('a trader market trades at 1x: above it is refused and changes '
      'nothing; at 1x a market order fills and a limit rests', () {
    OrderIntent maya(String id, int leverage, OrderKind kind) => OrderIntent(
      actionId: id,
      symbol: 'maya.eth',
      name: 'maya.eth',
      side: TradeSide.long,
      units: d('1000'),
      price: d('0.44'),
      leverage: leverage,
      kind: kind,
    );
    final before = state();
    for (final kind in OrderKind.values) {
      expect(
        Scenario.placeOrder(maya('a-2x-${kind.name}', 2, kind)),
        isA<OrderFailed>().having((f) => f.reason, 'reason', traderOneX),
        reason: kind.name,
      );
    }
    expect(state(), equals(before));
    final filled = Scenario.placeOrder(maya('a-1x', 1, OrderKind.market));
    expect(filled, isA<OrderFilled>());
    expect(Scenario.positions.value.first.detail.symbol, 'maya.eth');
    expect(
      Scenario.placeOrder(maya('a-1x-limit', 1, OrderKind.limit)),
      isA<OrderResting>(),
    );
  });

  test(
    'a dust, empty, negative or unlevered order fails and changes nothing',
    () {
      final before = state();
      final cases = <(OrderIntent, String)>[
        // 4 cents of ETH at 10x: the margin rounds to 0 cents.
        (
          ethLong('a-dust', units: divide(d('0.04'), d('2968.40'), scale: 12)!),
          'Size too small',
        ),
        (ethLong('a-zero', units: Decimal.zero), 'Enter a size'),
        (ethLong('a-neg', units: d('-1')), 'Enter a size'),
        (
          OrderIntent(
            actionId: 'a-zero-price',
            symbol: 'ETH',
            name: 'Ethereum',
            side: TradeSide.long,
            units: d('1'),
            price: Decimal.zero,
            leverage: 10,
          ),
          'Enter a price',
        ),
        (ethLong('a-lev0', lev: 0), 'Choose a leverage'),
      ];
      for (final (intent, reason) in cases) {
        expect(
          () => Scenario.placeOrder(intent),
          returnsNormally,
          reason: intent.actionId,
        );
        expect(
          Scenario.placeOrder(intent),
          isA<OrderFailed>().having((f) => f.reason, 'reason', reason),
          reason: intent.actionId,
        );
      }
      expect(state(), equals(before));
    },
  );

  test('a limit intent rests in Open orders and moves no cash', () {
    final limit = OrderIntent(
      actionId: 'a-limit',
      symbol: 'ETH',
      name: 'Ethereum',
      side: TradeSide.long,
      units: d('0.5'),
      price: d('2900'),
      leverage: 5,
      kind: OrderKind.limit,
    );
    final result = Scenario.placeOrder(limit) as OrderResting;
    expect(result.order.id, 'a-limit');
    expect(Scenario.openOrders.value.first, same(result.order));
    expect(Scenario.cashCents.value, PortfolioMock.cashCents);
    expect(Scenario.positions.value, PortfolioMock.positions);
    expect(Scenario.placeOrder(limit), isA<OrderResting>());
    expect(
      Scenario.openOrders.value,
      hasLength(OpenOrdersMock.orders.length + 1),
    );
  });

  testWidgets('Follow buttons read and write the follows in Scenario', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Scenario.followers.value = FollowMock.followers.take(2).toList();
    Scenario.followed.value = const {}; // not even lunaq, followed in the seed
    await tester.pumpWidget(const MaterialApp(home: FollowListScreen()));
    await tester.pumpAndSettle();

    bool following(String handle) => tester
        .widget<VistaFollowButton>(
          find.descendant(
            of: find.ancestor(
              of: find.text(handle),
              matching: find.byType(VistaPersonRow),
            ),
            matching: find.byType(VistaFollowButton),
          ),
        )
        .following;

    // The list and the buttons are the store's.
    expect(find.text('sam.sol'), findsNothing);
    expect(following('lunaq'), isFalse);

    // Following someone in the list writes the store; their profile agrees.
    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('0xreal'),
          matching: find.byType(VistaPersonRow),
        ),
        matching: find.byType(VistaFollowButton),
      ),
    );
    await tester.pump();
    expect(Scenario.followed.value, contains('0xreal'));
    await tester.tap(find.text('0xreal'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
    // The profile's Follow pill reads Following.
    final profileButton = find.byWidgetPredicate(
      (w) =>
          w is Semantics &&
          w.properties.label == 'Following' &&
          w.properties.toggled == true,
    );
    expect(profileButton, findsOneWidget);

    // Unfollowing on the profile writes the store too.
    await tester.tap(profileButton);
    await tester.pump();
    expect(Scenario.followed.value, isNot(contains('0xreal')));

    // A private profile (no market) reads the same follows.
    Scenario.followed.value = const {'mirin'};
    await tester.pumpWidget(
      const MaterialApp(
        key: ValueKey('fresh app'), // a new navigator, not the list's
        home: ProfileScreen(handle: 'mirin'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Positions are private'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.label == 'Following' &&
            w.properties.toggled == true,
      ),
      findsOneWidget,
    );
  });
}
