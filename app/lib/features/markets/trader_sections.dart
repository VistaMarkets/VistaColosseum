import 'package:flutter/material.dart';

import '../moderation/moderation.dart';
import '../account/account_state.dart';
import '../market/trader_market_screen.dart';
import '../portfolio/portfolio_mock.dart';
import 'leaderboard.dart';
import 'markets_mock.dart';

/// Every trader market on Explore, yours once you've made it.
List<MarketItem> exploreTraders() => [
  for (final m in MarketsMock.traders)
    if ((m.id != PortfolioMock.handle || AccountState.hasMarket.value) &&
        // An account you've blocked isn't on the board (Terms §9).
        !Moderation.isBlocked(m.id))
      m,
];

/// The markets [metric] ranks, best first: Up and coming and Brand new
/// keep only new markets.
List<MarketItem> rankedTraders(String metric, {int window = 1}) {
  final days = <String, int>{
    for (final e in MarketsMock.traderCards.entries) e.key: e.value.days,
  };
  final list = [
    for (final m in exploreTraders())
      if (switch (metric) {
        'Up and coming' => (days[m.id] ?? 999) <= MarketsMock.newMarketDays,
        'Brand new' => (days[m.id] ?? 999) <= MarketsMock.brandNewDays,
        _ => true,
      })
        m,
  ];
  double v(MarketItem m) => Leaderboard.value(m, metric, window) ?? 0;
  return list..sort((a, b) => v(b).compareTo(v(a)));
}

/// Opens [m]'s market, to trade it.
void openTraderMarket(BuildContext context, MarketItem m) =>
    Navigator.of(context).push(TraderMarketScreen.route(m.name));
