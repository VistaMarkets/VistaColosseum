import 'package:flutter/material.dart';

import '../../api/repositories.dart';
import '../../app_shell.dart';
import '../../core/links/link_target.dart';
import '../calls/calls_store.dart';
import '../market/trader_market_screen.dart';
import '../markets/markets_mock.dart';
import '../moderation/moderation.dart';
import '../notifications/notifications_screen.dart';
import '../people/people_search.dart';
import '../portfolio/portfolio_mock.dart';
import '../profile/profile_screen.dart';
import '../trade/asset_trade_screen.dart';
import '../trade/caller_play_screen.dart';

/// Opens a [LinkTarget] (a tapped push, or later a link) on [navigator],
/// on top of wherever the person is. A target the app can't open (unknown,
/// gone, or someone they've blocked) takes them Home instead, so a bad
/// push or link never strands them or opens something arbitrary.
abstract final class LinkRouter {
  /// The page [target] opens, or null to go Home.
  static Route<void>? routeFor(LinkTarget? target) => switch (target) {
    AssetLink(:final ticker) when _knownAsset(ticker) => AssetTradeScreen.route(
      ticker,
    ),
    ProfileLink(:final handle) when _knownPerson(handle) => ProfileScreen.route(
      handle,
    ),
    MarketLink(:final symbol) => switch (_marketOwner(symbol)) {
      final handle? => TraderMarketScreen.route(handle),
      null => null,
    },
    CallLink(:final handle, :final ticker) when !Moderation.isBlocked(handle) =>
      switch (CallsStore.callersOn(ticker)
          .where((p) => p.handle == handle)
          .firstOrNull) {
        final post? => CallerPlayScreen.route(post, ticker),
        null => null,
      },
    InboxLink() => NotificationsScreen.route(),
    _ => null,
  };

  /// Opens [target], or goes Home when there's nothing to open, and says
  /// so: a link that leads nowhere used to drop people on Home with no word
  /// of why.
  static void open(NavigatorState navigator, LinkTarget? target) {
    final route = routeFor(target);
    if (route != null) {
      navigator.push(route);
      return;
    }
    navigator.popUntil((r) => r.isFirst);
    AppShell.tab.value = AppShell.home;
    // After the pop settles, on the messenger that is still there.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = navigator.mounted ? navigator.context : null;
      if (context == null) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(unavailable)));
    });
  }

  /// What a link that can't be opened says.
  static const unavailable = "That link isn't available any more";

  /// A listed asset; live mode trusts the Gateway's list, which the trade
  /// page reads.
  static bool _knownAsset(String ticker) =>
      Repositories.assetsLive || MarketsMock.assets.any((m) => m.id == ticker);

  /// Anyone People search can find (never you, never someone blocked), or
  /// you.
  static bool _knownPerson(String handle) =>
      handle == PortfolioMock.handle ||
      PeopleSearch.everyone().any((r) => r.handle == handle);

  /// Whose market trades as [symbol], unless you've blocked them.
  static String? _marketOwner(String symbol) {
    for (final MapEntry(key: handle, value: card)
        in MarketsMock.traderCards.entries) {
      if (card.symbol.toUpperCase() == symbol &&
          !Moderation.isBlocked(handle)) {
        return handle;
      }
    }
    return null;
  }
}
