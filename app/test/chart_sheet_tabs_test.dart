import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/market/trader_market_screen.dart';
import 'package:vista_colosseum/features/trade/asset_trade_screen.dart';
import 'package:vista_colosseum/main.dart';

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

  // The panel tabs start at the left gutter, not centred on their width:
  // chips, as Figma draws them (done 186:2462 "Tabs · chips").
  for (final (name, page, first) in [
    ('a trader market', const TraderMarketScreen(handle: '0xreal'), 'Market'),
    ('an asset trade page', const AssetTradeScreen(ticker: 'SOL'), 'Market'),
  ]) {
    testWidgets('$name puts its panel tabs on the left', (tester) async {
      tester.view
        ..physicalSize = const Size(402, 874) * 3
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(VistaApp(home: page));
      await tester.pumpAndSettle();
      // The first chip's left edge sits on the gutter.
      final tab = find.widgetWithText(VistaFilterChip, first).first;
      expect(tester.getTopLeft(tab).dx, closeTo(VistaSpace.gutter, 1));
      expect(tester.takeException(), isNull);
    });
  }
}
