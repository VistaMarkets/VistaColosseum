import 'package:flutter/foundation.dart';

import '../../api/repositories.dart';
import '../../scenario/scenario.dart';

/// Favourite assets and trader markets, shared by every star in the app
/// (Explore rows and Favourites rail, the asset and trader market pages).
///
/// Lists keep the order items were starred, newest last, so the rail reads
/// in follow order as the backend lists it. The lists live in [Scenario]:
/// the demo sends nothing and favourites reset on restart or Reset demo.
/// When [Repositories.assets] is the Gateway's, asset stars are sent.
///
/// - [assets] is the backend's followed-markets relation: the watchlist is
///   asset follow, toggled one at a time by `PUT` / `DELETE
///   /v1/assets/{assetId}/follow` and listed by `GET /v1/accounts/me/markets`.
/// - [traders] has no backend relation yet (the only trader relation is
///   Follow, a separate button), so it stays on the device.
abstract final class WatchlistState {
  static ValueNotifier<List<String>> get assets => Scenario.favoriteAssets;
  static ValueNotifier<List<String>> get traders => Scenario.favoriteTraders;

  static bool isAsset(String id) => assets.value.contains(id);
  static bool isTrader(String handle) => traders.value.contains(handle);

  /// Stars or unstars [id]; returns whether it is now a favourite. The
  /// star changes at once; with the Gateway, a failed follow puts it back.
  static bool toggleAsset(String id) {
    final on = _toggle(assets, id);
    if (Repositories.assetsLive) {
      final send = on
          ? Repositories.assets.follow(id)
          : Repositories.assets.unfollow(id);
      send.catchError((Object e) {
        debugPrint('WatchlistState: follow $id failed: $e');
        if (isAsset(id) == on) _toggle(assets, id);
      });
    }
    return on;
  }

  static bool toggleTrader(String handle) => _toggle(traders, handle);

  static bool _toggle(ValueNotifier<List<String>> list, String id) {
    final on = !list.value.contains(id);
    list.value = on
        ? List.unmodifiable([...list.value, id])
        : List.unmodifiable(list.value.where((e) => e != id));
    return on;
  }

  /// Moves the favourite at [from] to [to] (list indexes after removal, as
  /// [ReorderableListView] reports them once adjusted).
  static void move(ValueNotifier<List<String>> list, int from, int to) {
    final items = [...list.value];
    items.insert(to, items.removeAt(from));
    list.value = List.unmodifiable(items);
  }
}
