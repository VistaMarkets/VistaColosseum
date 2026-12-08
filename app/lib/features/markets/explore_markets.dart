import 'package:flutter/material.dart';

import '../../api/repositories.dart';
import '../../design_system/design_system.dart';
import '../assets/live_assets.dart';
import '../calls/calls_store.dart';
import 'explore_repository.dart';
import 'live_explore.dart';
import 'markets_mock.dart';

/// "No matches" and the list's other empty lines (Figma 503:6124): 17
/// Semibold in the secondary colour, centred under the search.
final TextStyle noMatchesStyle = VistaType.tab.copyWith(
  color: VistaColors.textSecondary,
);

/// Every listed asset in [sort]'s order, largest first. Ties, and markets a
/// live rail left out, keep designed order.
List<MarketItem> rankedAssets(String sort) {
  final live = Repositories.assetsLive;
  // With the Gateway's assets, every one the catalog lists, the demo's five
  // or not.
  final assets = live
      ? LiveAssets.rows(MarketsMock.assets)
      : LiveAssets.overlay(MarketsMock.assets);
  final rails = LiveExplore.rails.value;
  // Without the Gateway's rail, Movers is the size of each venue's own move,
  // compared as Decimal, with none last.
  if (live && sort == 'Movers' && rails?.movers == null) {
    return LiveAssets.byMove(assets);
  }
  final designed = {for (final (i, m) in assets.indexed) m.id: i};

  // A live rail's order: its place in the rail, unlisted ones after.
  Map<String, int>? railPlace(List<ExploreCard>? cards) =>
      cards == null ? null : {for (final (i, c) in cards.indexed) c.symbol: i};

  final num Function(MarketItem) value;
  switch (sort) {
    case 'Movers':
      final movers = railPlace(rails?.movers);
      value = movers != null
          ? (m) => -(movers[m.id] ?? movers.length)
          : (m) => m.changePct.abs();
    case 'Most called':
      final called = railPlace(rails?.mostCalled);
      value = called != null
          ? (m) => -(called[m.id] ?? called.length)
          : (m) => assetCallCount(m.id);
    default:
      value = (m) => m.sortValues[sort] ?? double.negativeInfinity;
  }
  // Largest first; Dart's sort is not stable, so ties fall back to the
  // designed order explicitly.
  return [...assets]..sort((a, b) {
    final byValue = value(b).compareTo(value(a));
    return byValue != 0 ? byValue : designed[a.id]!.compareTo(designed[b.id]!);
  });
}

/// The demo's calls on [ticker].
int assetCallCount(String ticker) =>
    CallsStore.all.value.where((t) => t.ticker == ticker).length;
