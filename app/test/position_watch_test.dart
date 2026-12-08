import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/app_shell.dart';
import 'package:vista_colosseum/core/numeric/decimal_ops.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/notifications/notifications_screen.dart';
import 'package:vista_colosseum/features/notifications/position_watch.dart';
import 'package:vista_colosseum/features/portfolio/portfolio_mock.dart';
import 'package:vista_colosseum/features/portfolio/position_sheet.dart';
import 'package:vista_colosseum/features/portfolio/trade_history.dart';
import 'package:vista_colosseum/features/settings/settings_screen.dart';
import 'package:vista_colosseum/features/settings/settings_state.dart';
import 'package:vista_colosseum/main.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

/// A 10x SOL long at $200 with no stop-loss: liquidation at $181,
/// take-profit at $220.
PortfolioPosition _sol({bool stopLoss = false, Decimal? stop}) =>
    PortfolioPosition(
      id: 'test-sol',
      title: 'Solana',
      side: TradeSide.long,
      leverage: 10,
      sparkAsset: VistaAssets.spark24UpA,
      pnl: r'+$0.00',
      pnlPercent: '+0.0%',
      notionalCents: 100000,
      marginCents: 10000,
      coinAsset: VistaAssets.coinSolRow,
      detail: PositionDetail(
        avatar: VistaAssets.coinSolRow,
        opened: 'just now',
        pnl: r'+$0.00',
        size: r'$1,000.00 position',
        symbol: 'SOL',
        price: d('200'),
        entry: d('200'),
        takeProfit: d('220'),
        stopLoss: stop ?? d('196'),
        stopLossSet: stopLoss,
      ),
    );

void _open(PortfolioPosition p) => Scenario.positions.value = [p];

List<Note> _newNotes(int before) =>
    Notifications.all.take(Notifications.all.length - before).toList();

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
    TradeHistory.reset();
    PositionWatch.reset();
    seeded = Notifications.all.length;
  });

  group('the arithmetic', () {
    test('liquidation is entry less the margin plus the buffer', () {
      expect(liquidationOf(_sol()), d('181'));
    });

    test('distance to liquidation is the share of the way there', () {
      final p = _sol();
      expect(toLiquidation(p, d('200')), Decimal.zero);
      expect(toLiquidation(p, d('210')), Decimal.zero); // in profit
      expect(toLiquidation(p, d('185.75')), d('75'));
      expect(toLiquidation(p, d('181')), d('100'));
    });

    test('a short goes the other way', () {
      final short = PortfolioMock.positions.firstWhere((p) => p.id == 'p-sol');
      // The seed SOL short: 10x from 213.62, liquidation above.
      expect(liquidationOf(short), greaterThan(short.detail.entry));
      expect(
        toLiquidation(short, short.detail.entry - Decimal.one),
        Decimal.zero,
      );
    });

    // P/L is worked out exactly, then rounded once into cents (#4): $1,000
    // from 160 to 160.10 is 62.5 cents, which a double makes 62.4999….
    test('a half cent of P/L rounds up', () {
      final p = _sol();
      final at160 = PortfolioPosition(
        id: p.id,
        title: p.title,
        side: p.side,
        leverage: p.leverage,
        sparkAsset: p.sparkAsset,
        pnl: p.pnl,
        pnlPercent: p.pnlPercent,
        notionalCents: p.notionalCents,
        marginCents: p.marginCents,
        detail: PositionDetail(
          avatar: p.detail.avatar,
          opened: p.detail.opened,
          pnl: p.detail.pnl,
          size: p.detail.size,
          symbol: 'SOL',
          price: d('160'),
          entry: d('160'),
          takeProfit: d('176'),
          stopLoss: d('150'),
        ),
      );
      expect(PositionWatch.pnlCents(at160, d('160.10')), 63);
    });

    test('liquidation wins over a stop past it, then stop, then take', () {
      expect(exitAt(_sol(), d('200')), isNull);
      expect(exitAt(_sol(), d('181')), PositionEvent.liquidated);
      expect(exitAt(_sol(stopLoss: true), d('196')), PositionEvent.stopLoss);
      expect(
        exitAt(_sol(stopLoss: true, stop: d('170')), d('181')),
        PositionEvent.liquidated,
      );
      expect(exitAt(_sol(), d('220')), PositionEvent.takeProfit);
    });
  });

  group('the watch', () {
    test('warns once at the setting, again only after moving back', () {
      _open(_sol());
      PositionWatch.check('SOL', mark: d('190')); // 47%
      expect(_newNotes(seeded), isEmpty);
      PositionWatch.check('SOL', mark: d('185')); // 79%
      final warn = _newNotes(seeded).single;
      expect(warn.kind, NoteKind.positions);
      expect(warn.lead, 'Your SOL 10x long is 75% of the way to liquidation');
      expect(warn.detail, r'mark $185.00   liquidation $181.00');
      expect(Notifications.unread.value, 5);
      // Hovering at the line: no repeat.
      PositionWatch.check('SOL', mark: d('186'));
      PositionWatch.check('SOL', mark: d('185'));
      expect(_newNotes(seeded), hasLength(1));
      // Back under 60%, then over again: a second warning.
      PositionWatch.check('SOL', mark: d('191'));
      PositionWatch.check('SOL', mark: d('185'));
      expect(_newNotes(seeded), hasLength(2));
      expect(Scenario.positions.value, hasLength(1)); // still open
    });

    test('the setting moves the line, and Off stops it', () {
      SettingsState.liquidationWarning.value = 50;
      _open(_sol());
      PositionWatch.check('SOL', mark: d('190')); // 53%
      expect(_newNotes(seeded).single.lead, contains('50% of the way'));

      PositionWatch.reset();
      Notifications.reset();
      SettingsState.liquidationWarning.value = null;
      PositionWatch.check('SOL', mark: d('182'));
      expect(_newNotes(seeded), isEmpty);
    });

    test('a stop-loss closes the position into History with its loss', () {
      _open(_sol(stopLoss: true));
      final history = TradeHistory.closed.value.length;
      PositionWatch.check('SOL', mark: d('195'));
      expect(Scenario.positions.value, isEmpty);
      final trade = TradeHistory.closed.value.first;
      expect(TradeHistory.closed.value, hasLength(history + 1));
      expect(trade.exit, d('196'));
      expect(trade.pnl, r'−$20.00'); // 2% of $1,000
      expect(trade.pnlPercent, '−20.0%'); // of the $100 margin
      final note = _newNotes(seeded).single;
      expect(note.lead, 'Stop loss closed your SOL 10x long');
      expect(note.rest, r'   at $196.00');
      expect(note.detail, r'−$20.00');
      expect(note.detailColor, VistaColors.short);
    });

    test('a take-profit closes it with its gain', () {
      _open(_sol());
      PositionWatch.check('SOL', mark: d('221'));
      expect(Scenario.positions.value, isEmpty);
      final note = _newNotes(seeded).single;
      expect(note.lead, 'Take-profit closed your SOL 10x long');
      expect(note.detail, r'+$100.00');
      expect(note.detailColor, VistaColors.long);
    });

    test('liquidation loses the margin', () {
      _open(_sol());
      PositionWatch.check('SOL', mark: d('180'));
      expect(Scenario.positions.value, isEmpty);
      expect(TradeHistory.closed.value.first.pnl, r'−$100.00');
      expect(_newNotes(seeded).single.lead, 'Your SOL 10x long was liquidated');
    });

    test('the Positions switch silences all but liquidation', () {
      SettingsState.setNotify('positions', false);
      _open(_sol(stopLoss: true));
      PositionWatch.check('SOL', mark: d('195'));
      expect(Scenario.positions.value, isEmpty); // still closes
      expect(_newNotes(seeded), isEmpty);

      _open(_sol());
      PositionWatch.check('SOL', mark: d('180'));
      expect(_newNotes(seeded).single.lead, contains('liquidated'));
    });

    testWidgets('a warning opens its position; a close opens Wallet', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(402, 874) * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      AppShell.tab.value = 0;
      _open(_sol());
      PositionWatch.check('SOL', mark: d('185'));
      await tester.pumpWidget(const VistaApp());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Notifications, 5 new'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.bySemanticsLabel(RegExp(r'^Unread\. Your SOL 10x long is 75%')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PositionSheet), findsOneWidget);
      await tester.tapAt(const Offset(200, 20)); // dismiss the sheet
      await tester.pumpAndSettle();
      // Take-profit closes it; its note lands on Wallet.
      PositionWatch.check('SOL', mark: d('221'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.bySemanticsLabel(RegExp(r'^Unread\. Take-profit closed your SOL')),
      );
      await tester.pumpAndSettle();
      expect(AppShell.tab.value, AppShell.portfolio);
      expect(find.byType(NotificationsScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Settings sets how close the warning comes', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: SettingsScreen(notificationsOpen: true)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Warn me before liquidation'), findsOneWidget);
      // The section sits below the fold on the default test window.
      await tester.ensureVisible(find.text('90%'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('90%'));
      await tester.pumpAndSettle();
      expect(SettingsState.liquidationWarning.value, 90);
      await tester.tap(find.text('Off'));
      await tester.pumpAndSettle();
      expect(SettingsState.liquidationWarning.value, isNull);
    });

    test('the seed positions sit inside their exits at the open', () {
      for (final p in Scenario.positions.value) {
        PositionWatch.check(p.detail.symbol);
      }
      expect(Scenario.positions.value, PortfolioMock.positions);
      expect(_newNotes(seeded), isEmpty);
    });
  });
}
