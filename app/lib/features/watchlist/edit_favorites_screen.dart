import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../markets/markets_mock.dart';
import '../live/market_prices.dart';
import 'watchlist_state.dart';
import '../../api/repositories.dart';
import '../assets/live_assets.dart';
import '../live/venues.dart';

/// Edit favourites (Explore › Favorites › Edit): drag to reorder, tap the
/// star to remove. Works on the Assets or the Traders list, whichever tab it
/// was opened from. Changes apply at once; there is nothing to save.
class EditFavoritesScreen extends StatelessWidget {
  const EditFavoritesScreen({super.key, required this.traders});

  static Route<void> route({required bool traders}) =>
      CupertinoPageRoute(builder: (_) => EditFavoritesScreen(traders: traders));

  final bool traders;

  ValueNotifier<List<String>> get _list =>
      traders ? WatchlistState.traders : WatchlistState.assets;

  bool get _liveAssets => !traders && Repositories.assetsLive;

  /// With the Gateway's assets: the venue its Explore row shows. No figure of
  /// the demo's, and no price for an asset that isn't listed.
  String _liveDetail(String id) {
    final venue = LiveAssets.venues.value?[id];
    return venue == null ? 'Not listed' : Venues.label(venue);
  }

  MarketItem? _item(String id) {
    for (final m in [
      // With the Gateway's assets, the ones it lists come first.
      if (_liveAssets) ...LiveAssets.rows(MarketsMock.assets),
      ...traders ? MarketsMock.traders : MarketsMock.assets,
    ]) {
      if (m.id == id) return m;
    }
    return null;
  }

  void _remove(BuildContext context, String id, int index) {
    final list = _list;
    list.value = List.unmodifiable(list.value.where((e) => e != id));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Removed $id from Favorites'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              if (list.value.contains(id)) return;
              final items = [...list.value];
              items.insert(index.clamp(0, items.length), id);
              list.value = List.unmodifiable(items);
            },
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    void back() => Navigator.of(context).maybePop();
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Figma "Edit favorites · brand kit" (248:4277): back, the title
            // centred, the instruction under it, the rows, and Back at the
            // foot.
            VistaTitleBar(
              onBack: back,
              title: traders ? 'Favorite traders' : 'Favorite markets',
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                VistaSpace.gutter,
                VistaSpace.lg,
                VistaSpace.gutter,
                0,
              ),
              child: Text(
                'Drag to reorder. Tap the star to remove.',
                style: VistaType.bodyDense.copyWith(
                  fontWeight: FontWeight.w500,
                  color: VistaColors.textSecondary,
                ),
              ),
            ),
            Expanded(
              child: ValueListenableBuilder(
                valueListenable: _list,
                builder: (context, ids, _) {
                  if (ids.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(VistaSpace.gutter),
                      child: Text(
                        'No favorites yet. Tap ☆ on a market to add it.',
                        style: VistaType.bodyRegular,
                      ),
                    );
                  }
                  return ReorderableListView.builder(
                    buildDefaultDragHandles: false,
                    padding: const EdgeInsets.fromLTRB(
                      VistaSpace.gutter,
                      VistaSpace.xs,
                      VistaSpace.gutter,
                      VistaSpace.xl,
                    ),
                    itemCount: ids.length,
                    onReorderItem: (from, to) =>
                        WatchlistState.move(_list, from, to),
                    itemBuilder: (context, i) {
                      final id = ids[i];
                      final m = _item(id);
                      return _FavoriteRow(
                        key: ValueKey(id),
                        index: i,
                        name: id,
                        // With the Gateway's assets, a favourite with no row
                        // (not listed, or the catalog not read yet) shows the
                        // placeholder coin and "Not listed", as a demo one
                        // does.
                        icon:
                            m?.rowIcon ??
                            (_liveAssets ? VistaAssets.coinPlaceholder : null),
                        detail: _liveAssets
                            ? _liveDetail(id)
                            : m == null
                            ? null
                            : '${MarketPrices.formatDecimal(MarketPrices.now(id), compact: true)}'
                                  '    ${m.subline}',
                        onRemove: () => _remove(context, id, i),
                      );
                    },
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                VistaSpace.gutter,
                0,
                VistaSpace.gutter,
                VistaSpace.lg,
              ),
              child: VistaPrimaryButton(
                label: 'Back',
                action: true,
                height: _backHeight,
                onPressed: back,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Figma's foot button, 46 tall.
  static const double _backHeight = 46;
}

class _FavoriteRow extends StatelessWidget {
  const _FavoriteRow({
    super.key,
    required this.index,
    required this.name,
    required this.onRemove,
    this.icon,
    this.detail,
  });

  final int index;
  final String name;
  final String? icon;
  final String? detail;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: VistaColors.background,
      child: Column(
        children: [
          // Figma's rows are 58 tall over a hairline.
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 58),
            child: Row(
              children: [
                ReorderableDragStartListener(
                  index: index,
                  child: Semantics(
                    label: 'Reorder $name',
                    child: SizedBox.square(
                      dimension: VistaSize.tapTarget,
                      // Three short rules (the font has no ≡ glyph).
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 0; i < 3; i++)
                            Container(
                              width: 16,
                              height: 2,
                              margin: const EdgeInsets.symmetric(vertical: 1.5),
                              decoration: BoxDecoration(
                                color: VistaColors.textSecondary,
                                borderRadius: BorderRadius.circular(1),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (icon != null) ...[
                  VistaIcon(icon!, size: 32),
                  const SizedBox(width: VistaSpace.lg),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: VistaType.bodyDense.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (detail != null) ...[
                        const SizedBox(height: VistaSpace.xxs),
                        Text(
                          detail!,
                          style: VistaType.secondary.copyWith(
                            fontWeight: FontWeight.w400,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                VistaStarButton(
                  starred: true,
                  onPressed: onRemove,
                  size: 18,
                  starredColor: VistaColors.textPrimary,
                ),
              ],
            ),
          ),
          const VistaHairline(),
        ],
      ),
    );
  }
}
