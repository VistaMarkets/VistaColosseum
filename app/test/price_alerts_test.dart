import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/core/numeric/decimal_ops.dart';
import 'package:vista_colosseum/features/live/market_prices.dart';
import 'package:vista_colosseum/features/market/trader_market_screen.dart';
import 'package:vista_colosseum/features/notifications/notifications_screen.dart';
import 'package:vista_colosseum/features/notifications/price_alerts.dart';
import 'package:vista_colosseum/features/settings/settings_screen.dart';
import 'package:vista_colosseum/features/settings/settings_state.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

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
  late int seeded;

  setUpAll(_loadFonts);
  setUp(() {
    Scenario.reset();
    SettingsState.reset();
    Notifications.reset();
    PriceAlerts.reset();
    seeded = Notifications.all.length;
  });

  List<Note> fresh() =>
      Notifications.all.take(Notifications.all.length - seeded).toList();

  // SOL opens at $214.90.
  test('an alert rises or falls from where the market is', () {
    expect(MarketPrices.now('SOL'), d('214.90'));
    expect(PriceAlerts.add('SOL', d('220')).rises, isTrue);
    expect(PriceAlerts.add('SOL', d('200')).rises, isFalse);
    expect(PriceAlerts.all.value.first.title, r'SOL rises to $220.00');
    expect(PriceAlerts.problem('SOL', null), 'Enter a price');
    expect(PriceAlerts.problem('SOL', Decimal.zero), 'Enter a price');
    expect(PriceAlerts.problem('SOL', d('214.90')), isNotNull);
    expect(PriceAlerts.problem('SOL', d('220')), isNull);
  });

  test('a once alert notes and goes', () {
    PriceAlerts.add('SOL', d('220'));
    PriceAlerts.check('SOL', mark: d('219'));
    expect(fresh(), isEmpty);
    PriceAlerts.check('SOL', mark: d('220.5'));
    final note = fresh().single;
    expect(note.kind, NoteKind.positions);
    expect(note.lead, r'SOL rose to $220.00');
    expect(note.detail, r'now $220.50');
    expect(note.open, isNotNull);
    expect(PriceAlerts.all.value, isEmpty);
  });

  test('an every-time alert waits to be back across before again', () {
    PriceAlerts.add('SOL', d('200'), everyTime: true);
    PriceAlerts.check('SOL', mark: d('199'));
    PriceAlerts.check('SOL', mark: d('198')); // still under: no repeat
    expect(fresh(), hasLength(1));
    expect(fresh().single.lead, r'SOL fell to $200.00');
    PriceAlerts.check('SOL', mark: d('201')); // back over: re-armed
    PriceAlerts.check('SOL', mark: d('199.5'));
    expect(fresh(), hasLength(2));
    expect(PriceAlerts.all.value, hasLength(1));
  });

  test('the Positions switch silences them', () {
    SettingsState.setNotify('positions', false);
    PriceAlerts.add('SOL', d('220'));
    PriceAlerts.check('SOL', mark: d('221'));
    expect(fresh(), isEmpty);
    expect(PriceAlerts.all.value, isEmpty); // it still fired
  });

  /// SOL's bell sheet, with [price] typed in, the market at [now].
  Future<void> typeAlert(WidgetTester tester, String price, String now) async {
    final sol = MarketPrices.of('SOL') as ValueNotifier<Decimal>;
    addTearDown(() => sol.value = MarketPrices.base('SOL'));
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const VistaApp(home: AssetTradeScreen(ticker: 'SOL')),
    );
    await tester.pumpAndSettle();
    sol.value = d(now);
    await tester.tap(find.bySemanticsLabel('Alert me on SOL'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), price);
    await tester.pumpAndSettle();
  }

  // An alert is set and fires on the price as the screen shows it (#4).
  testWidgets('the price on screen is not an alert', (tester) async {
    await typeAlert(tester, '214.90', '214.904'); // shown as $214.90
    expect(
      find.bySemanticsLabel('Pick a price above or below now'),
      findsOneWidget,
    );
  });

  testWidgets('an alert fires when the screen shows its price', (tester) async {
    await typeAlert(tester, '220', '214.90');
    await tester.tap(find.bySemanticsLabel('Set alert'));
    await tester.pumpAndSettle();
    PriceAlerts.check('SOL', mark: d('219.996')); // shown as $220.00
    expect(fresh().map((n) => n.detail), [r'now $220.00']);
  });

  testWidgets('a trader alert opens the trader market when it fires', (
    tester,
  ) async {
    const handle = '0xreal';
    await tester.pumpWidget(
      const VistaApp(home: TraderMarketScreen(handle: handle)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Alert me on $handle'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '0.4');
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Set alert'));
    await tester.pumpAndSettle();
    expect(PriceAlerts.all.value.single.symbol, handle);

    PriceAlerts.check(handle, mark: d('0.4'));
    final note = fresh().single;
    expect(note.lead, r'0xreal rose to $0.4000');
    Navigator.of(tester.element(find.byType(TraderMarketScreen)))
        .push(note.open!());
    await tester.pumpAndSettle();
    expect(find.byType(TraderMarketScreen), findsOneWidget);
    expect(find.byType(AssetTradeScreen), findsNothing);
  });

  testWidgets("set from the asset's bell, deleted in Settings", (tester) async {
    tester.view
      ..physicalSize = const Size(402, 874) * 3
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const VistaApp(home: AssetTradeScreen(ticker: 'SOL')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Alert me on SOL'));
    await tester.pumpAndSettle();
    expect(find.text('Alert me on SOL'), findsOneWidget);
    // No price yet: the button says what is missing.
    expect(find.bySemanticsLabel('Enter a price'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '230');
    await tester.pumpAndSettle();
    expect(find.text(r'When SOL rises to $230.00'), findsOneWidget);
    await tester.tap(find.text('Every time'));
    await tester.tap(find.bySemanticsLabel('Set alert'));
    await tester.pumpAndSettle();
    expect(find.text(r'Alert set: SOL rises to $230.00'), findsOneWidget);
    expect(PriceAlerts.all.value.single.everyTime, isTrue);
    // Let the snackbar go before Settings.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      const VistaApp(home: SettingsScreen(notificationsOpen: true)),
    );
    await tester.pumpAndSettle();
    final row = find.text(r'SOL rises to $230.00');
    await tester.scrollUntilVisible(row, 200);
    expect(find.text('Every time'), findsOneWidget);
    final delete = find.bySemanticsLabel(r'Delete alert: SOL rises to $230.00');
    await tester.ensureVisible(delete);
    await tester.pumpAndSettle();
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(PriceAlerts.all.value, isEmpty);
    expect(find.text('None yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
