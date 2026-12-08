import 'dart:async';
import 'dart:math' as math;

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_activity.dart';
import '../../api/repositories.dart';
import '../../charting/charting.dart';
import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../assets/assets_repository.dart';
import '../live/market_prices.dart';
import '../live/live_feed.dart';
import 'asset_trade_screen.dart' show compactUsd;
import 'book_view.dart';
import 'trade_mock.dart';

export 'book_view.dart';

/// An asset's Book panel (Figma 214:428). In the demo it is the designed
/// book around the market's live price, moving with it
/// ([TradeMock.book]). With the Gateway it says it isn't available, because
/// `GET /v1/assets/{assetId}/orderbook` isn't served; once [served], it is that
/// aggregated book, refreshed every [refresh].
class BookPanel extends StatefulWidget {
  const BookPanel({super.key, required this.ticker});

  final String ticker;

  /// How often the live book is re-read. Polling stands in for a stream;
  /// the contract has no orderbook channel.
  static const refresh = Duration(seconds: 3);

  /// Levels a side, as designed.
  static const depth = 5;

  /// Whether the Gateway serves the book. It doesn't yet, so nothing calls it.
  @visibleForTesting
  static bool served = false;

  @override
  State<BookPanel> createState() => _BookPanelState();
}

/// Holds the chosen price grouping, a multiple of the book's tick from
/// [bookGroupings]. Each market's panel starts at its own tick.
class _BookPanelState extends State<BookPanel> {
  int _group = 1;

  void _pick(int i) => setState(() => _group = bookGroupings[i]);

  @override
  Widget build(BuildContext context) {
    final ticker = widget.ticker;
    if (Repositories.assetsLive) {
      return BookPanel.served
          ? _LiveBook(ticker: ticker, group: _group, onGroup: _pick)
          : const BookTable((
              bids: [],
              asks: [],
              spread: 'Book not available',
              summary: null,
            ));
    }
    return ValueListenableBuilder(
      valueListenable: MarketPrices.of(ticker),
      builder: (context, price, _) =>
          BookTable(TradeMock.book(price, group: _group), onGroup: _pick),
    );
  }
}

class _LiveBook extends StatefulWidget {
  const _LiveBook({
    required this.ticker,
    required this.group,
    required this.onGroup,
  });

  final String ticker;

  /// The grouping, in ticks; the levels are grouped here, on the device.
  final int group;
  final ValueChanged<int> onGroup;

  @override
  State<_LiveBook> createState() => _LiveBookState();
}

class _LiveBookState extends State<_LiveBook> {
  /// The last book read, kept so a new grouping shows at once.
  Orderbook? _book;
  BookView? _view;
  bool _failed = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _follow();
    AppActivity.foreground.addListener(_follow);
  }

  /// Reads the book every [BookPanel.refresh] while the app is on screen,
  /// at once when it comes back, and not at all in between.
  void _follow() {
    _timer?.cancel();
    _timer = null;
    if (!AppActivity.foreground.value) return;
    _read();
    _timer = Timer.periodic(BookPanel.refresh, (_) => _read());
  }

  @override
  void didUpdateWidget(_LiveBook old) {
    super.didUpdateWidget(old);
    if (old.group == widget.group) return;
    final book = _book;
    if (book != null) _view = bookView(book, group: widget.group);
    // A coarser grouping needs more of the book to fill five levels.
    _read();
  }

  Future<void> _read() async {
    try {
      // Enough levels that a coarser grouping still fills the panel.
      final book = await Repositories.assets.orderbook(
        widget.ticker,
        depth: BookPanel.depth * widget.group,
      );
      if (!mounted) return;
      setState(() {
        _book = book;
        _view = bookView(book, group: widget.group);
        _failed = false;
      });
    } catch (e) {
      debugPrint('BookPanel ${widget.ticker}: $e');
      // Keep showing the last book; only a book never loaded is "unavailable".
      if (mounted && _view == null) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    AppActivity.foreground.removeListener(_follow);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final view = _view;
    if (view != null) return BookTable(view, onGroup: widget.onGroup);
    return BookTable((
      bids: const [],
      asks: const [],
      spread: _failed ? 'Book unavailable' : '',
      summary: null,
    ));
  }
}

/// The Gateway's book in the panel's terms, grouped to [group] ticks (one
/// of [bookGroupings]) on the device: the contract's `GET .../orderbook`
/// takes no grouping. Prices take the tick's decimals; the bar is each
/// level's cumulative size against the deeper side's total, so both sides
/// share one scale.
BookView bookView(Orderbook book, {int group = 1}) {
  final decimals = _decimals(book.tick.text);
  final tick = book.tick.value;
  final step = tick * Decimal.fromInt(group);
  String stepText(Decimal s) =>
      groupDigits(toPixels(s, scale: decimals), decimals);
  // Sizes add up exactly; only the bar's length is a double.
  List<BookRow> side(
    List<BookLevel> levels,
    Decimal scale, {
    required bool bid,
  }) {
    var running = Decimal.zero;
    return [
      for (final (price, size) in groupLevels(
        [for (final l in levels) (l.price.value, l.size.value)],
        step,
        bid: bid,
      ))
        () {
          running += size;
          final bar = divide(running, scale, scale: 4);
          return (
            groupDigits(toPixels(price, scale: decimals), decimals),
            _size(toPixels(size)),
            bar == null ? 0.0 : toPixels(bar),
          );
        }(),
    ];
  }

  Decimal total(List<BookLevel> ls) =>
      ls.fold(Decimal.zero, (sum, l) => sum + l.size.value);
  final bids = total(book.bids), asks = total(book.asks);
  final scale = bids > asks ? bids : asks;
  final spreadText = groupDigits(
    toPixels(book.spreadAbs.value, scale: decimals),
    decimals,
  );
  final best = book.bids.isEmpty || book.asks.isEmpty
      ? null
      : (book.bids.first.price.value, book.asks.first.price.value);
  final mid = best == null
      ? null
      : best.$1 + ((best.$2 - best.$1) / Decimal.fromInt(2)).toDecimal();
  return (
    bids: side(book.bids, scale, bid: true),
    asks: side(book.asks, scale, bid: false),
    spread: 'Spread $spreadText${book.stale ? '  delayed' : ''}',
    summary: mid == null
        ? null
        : BookSummary(
            tick: group == 1 ? book.tick.text : stepText(step),
            mid: formatUsdDecimal(mid, decimals: math.max(decimals, mid.scale)),
            spreadAbs: spreadText,
            // Basis points to percent: the Gateway's figure, moved two places.
            spreadPct: (book.spreadBps.value / Decimal.fromInt(100))
                .toDecimal(scaleOnInfinitePrecision: 3)
                .toStringAsFixed(3),
            delayed: book.stale,
            groupings: [
              for (final m in bookGroupings)
                m == 1 ? book.tick.text : stepText(tick * Decimal.fromInt(m)),
            ],
          ),
  );
}

/// Decimal places in a wire value such as `0.01` (2) or `1` (0).
int _decimals(String text) {
  final dot = text.indexOf('.');
  return dot < 0 ? 0 : text.length - dot - 1;
}

/// Sizes as the demo book writes them: fewer decimals as they grow.
String _size(double v) => groupDigits(
  v,
  v >= 100
      ? 0
      : v >= 10
      ? 1
      : 2,
);

/// The Book panel as a dot ladder that fits its panel without scrolling
/// (Figma 1029:6798, "Widget / Order book · dot ladder, fits"): the column
/// labels over the figures, then five asks with the best nearest the
/// middle, the mid price with the spread and the price grouping to its
/// right, and five bids with the best nearest it. Each level is its cumulative
/// depth as a row of dots, then price, size and the level's dollar value
/// (price × size). The Book chip names the panel, so it has no title.
///
/// It replaced the side-by-side book with tinted bars behind the figures
/// and a bids/asks share bar under them. Dots keep the depth out from under
/// the numbers, which the ASCII rule asks of every brand effect.
class BookTable extends StatelessWidget {
  const BookTable(this.book, {super.key, this.onGroup});

  final BookView book;

  /// Picks a grouping by its index in [BookSummary.groupings]. Without it,
  /// or with nothing to choose, the pill only shows the grouping.
  final ValueChanged<int>? onGroup;

  /// Levels shown a side: five, as the Gateway is asked for
  /// ([BookPanel.depth]), so the whole book fits above the trade buttons.
  static const int levels = 5;

  /// A level's height: ten of them, the header and the mid row fit the
  /// panel on a 402 × 874 phone.
  static const double _rowH = 20;

  /// The figure columns: a full "2,903.80" for the price, then size and
  /// value right-aligned with a gap between them. The dots take what is
  /// left of the row.
  static const double _priceW = 80;
  static const double _sizeW = 50;
  static const double _valueW = 64;

  @override
  Widget build(BuildContext context) {
    final bids = book.bids.take(levels).toList();
    final asks = book.asks.take(levels).toList();
    final summary = book.summary;
    if (bids.isEmpty && asks.isEmpty) {
      return Text(
        book.spread,
        style: VistaType.bodyRegular.copyWith(color: VistaColors.textMuted),
      );
    }
    // Dots against the deepest shown cumulative depth, both sides on one
    // scale.
    final deepest = [
      for (final r in [...bids, ...asks]) r.$3,
    ].fold(0.0, math.max);
    double share(BookRow r) => deepest == 0 ? 0 : r.$3 / deepest;
    final head = _mono.copyWith(color: VistaColors.textMuted);
    // The panel already pads the book 16 a side and 10 top and bottom.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // The labels over the figures. The grouping sits on the spread
        // row instead (below).
        SizedBox(
          height: 20,
          child: _columns(
            dots: const SizedBox.shrink(),
            price: Text('PRICE', style: head),
            size: Text('SIZE', style: head),
            value: Text('TOTAL', style: head),
          ),
        ),
        // 4, not 6: the mid row's 44 tap height took the 2.
        const SizedBox(height: VistaSpace.xs),
        // Furthest ask on top, so the best ask meets the mid.
        for (final a in asks.reversed) _level(a, share(a), bid: false),
        if (summary != null) ...[
          const SizedBox(height: VistaSpace.xxs),
          Container(height: 1, color: VistaColors.leader),
          // 44 tall, so the grouping pill's tap area fills the row.
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: VistaSize.tapTarget),
            child: Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      summary.mid,
                      style: VistaType.figures(VistaType.titleDense),
                    ),
                  ),
                ),
                const SizedBox(width: VistaSpace.md),
                // Scales down with the mid on a narrow phone.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'SPREAD',
                          style: _mono.copyWith(color: VistaColors.textMuted),
                        ),
                        const SizedBox(width: VistaSpace.md),
                        Text(
                          summary.spreadLine,
                          style: VistaType.figures(VistaType.bodyStrong),
                        ),
                        // The grouping right of the spread, on the row that
                        // reads the price (owner, 2026-11-30; Figma
                        // 1029:6798 put it in the header over the dots).
                        // Tapping it picks another grouping.
                        _TickPill(
                          summary.tick,
                          onTap: onGroup == null || summary.groupings.length < 2
                              ? null
                              : () => _pickGrouping(context, summary),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(height: 1, color: VistaColors.leader),
          const SizedBox(height: VistaSpace.xxs),
        ],
        for (final b in bids) _level(b, share(b), bid: true),
      ],
    );
  }

  /// The groupings in a sheet, the current one ticked; a pick regroups.
  Future<void> _pickGrouping(BuildContext context, BookSummary summary) async {
    final i = await showVistaSheet<int>(
      context,
      builder: (sheet) => _GroupingSheet(summary),
    );
    if (i != null) onGroup?.call(i);
  }

  /// Figma: Geist Mono Medium 10.5, secondary.
  static final TextStyle _mono = VistaType.monoLabel.copyWith(
    fontWeight: FontWeight.w500,
  );

  /// Figma: 13 Medium in the number face for price, size and value.
  static final TextStyle _figure = VistaType.figures(VistaType.bodyMedium);

  /// The four columns: dots take the room left after the figures.
  static Widget _columns({
    required Widget dots,
    required Widget price,
    required Widget size,
    required Widget value,
  }) {
    Widget fit(Widget w, Alignment a) =>
        FittedBox(fit: BoxFit.scaleDown, alignment: a, child: w);
    return Row(
      children: [
        Expanded(
          child: Align(alignment: Alignment.centerLeft, child: dots),
        ),
        const SizedBox(width: VistaSpace.xxl),
        SizedBox(width: _priceW, child: fit(price, Alignment.centerLeft)),
        SizedBox(width: _sizeW, child: fit(size, Alignment.centerRight)),
        const SizedBox(width: VistaSpace.md),
        SizedBox(width: _valueW, child: fit(value, Alignment.centerRight)),
      ],
    );
  }

  /// One level: its depth in dots, then price in the side's colour, size,
  /// and its dollar value.
  Widget _level(BookRow level, double depth, {required bool bid}) {
    final (price, size, _) = level;
    final colour = bid ? VistaColors.long : VistaColors.short;
    final value = _value(price, size);
    return SizedBox(
      height: _rowH,
      child: Semantics(
        label:
            '${bid ? 'Bid' : 'Ask'} $price, size $size'
            '${value == null ? '' : ', $value'}',
        excludeSemantics: true,
        child: _columns(
          dots: SizedBox(
            height: _DotDepth.height,
            width: double.infinity,
            child: CustomPaint(painter: _DotDepth(depth, colour)),
          ),
          price: Text(price, style: _figure.copyWith(color: colour)),
          size: Text(size, style: _figure),
          value: Text(
            value ?? '',
            style: _figure.copyWith(color: VistaColors.textSecondary),
          ),
        ),
      ),
    );
  }

  /// Price × size in compact dollars ("$90.6K"); null if either is not a
  /// number. The product is exact; only the compact label rounds.
  static String? _value(String price, String size) {
    final p = Decimal.tryParse(price.replaceAll(',', ''));
    final q = Decimal.tryParse(size.replaceAll(',', ''));
    if (p == null || q == null) return null;
    return compactUsd(toPixels(p * q));
  }
}

/// A level's cumulative depth as two rows of 4pt dots, 6 apart, as many
/// columns as fit. Filled dots are the side's colour at 45%, the leading
/// column at full strength, and half a column more lights the top dot of
/// the next one; the rest of the track is Paper at 6%.
class _DotDepth extends CustomPainter {
  _DotDepth(this.depth, this.colour);

  final double depth;
  final Color colour;

  static const double _dot = 4;
  static const double _pitch = 6;
  static const double height = _pitch + _dot;

  @override
  void paint(Canvas canvas, Size size) {
    final cols = ((size.width + _pitch - _dot) / _pitch).floor();
    if (cols <= 0) return;
    final n = depth.clamp(0.0, 1.0) * cols;
    final full = n <= 0 ? 0 : math.max(1, n.floor());
    final tip = n - n.floor() >= .5;
    final top = (size.height - height) / 2;
    final paint = Paint();
    for (var c = 0; c < cols; c++) {
      for (var r = 0; r < 2; r++) {
        if (c < full - 1) {
          paint.color = colour.withValues(alpha: .45);
        } else if (c == full - 1) {
          paint.color = colour;
        } else if (c == full && tip && r == 0) {
          paint.color = colour.withValues(alpha: .8);
        } else {
          paint.color = VistaColors.paper.withValues(alpha: .06);
        }
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(c * _pitch, top + r * _pitch, _dot, _dot),
            const Radius.circular(.5),
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_DotDepth old) =>
      old.depth != depth || old.colour != colour;
}

/// The price grouping: "0.10 ⌄" in a 20 tall pill, radius 8. With [onTap],
/// a button whose tap area is the mid row's full 44 height, the gap left of
/// the pill included.
class _TickPill extends StatelessWidget {
  const _TickPill(this.tick, {this.onTap});

  final String tick;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(
        color: VistaColors.surfaceRaised,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(tick, style: BookTable._mono),
          const SizedBox(width: 5),
          const VistaIcon(
            VistaAssets.chevronDown24,
            size: 10,
            color: VistaColors.textMuted,
          ),
        ],
      ),
    );
    return Semantics(
      label: 'Grouping $tick',
      button: onTap != null,
      excludeSemantics: true,
      child: VistaPressable(
        onTap: onTap,
        scale: 0.95,
        child: Container(
          height: VistaSize.tapTarget,
          padding: const EdgeInsets.only(left: VistaSpace.md),
          alignment: Alignment.center,
          color: Colors.transparent,
          child: pill,
        ),
      ),
    );
  }
}

/// The price groupings to choose from, the current one ticked: a plain
/// sheet of 52 tall rows on hairlines, the moderation menu's shape. The
/// figures are in the number face, as the book prints them.
class _GroupingSheet extends StatelessWidget {
  const _GroupingSheet(this.summary);

  final BookSummary summary;

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context).bottom;
    return Container(
      decoration: const BoxDecoration(
        color: VistaColors.background,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(VistaRadius.sheet),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        VistaSpace.lg,
        VistaSpace.gutter,
        VistaSpace.gutter + safe,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: VistaDragHandle()),
          const SizedBox(height: VistaSheetSpace.handleToTitle),
          Text('Price grouping', style: VistaType.sectionCalm),
          const SizedBox(height: VistaSheetSpace.titleToNote),
          Text(
            'Levels within each step are added together.',
            style: VistaType.bodyRegular.copyWith(
              color: VistaColors.textSecondary,
            ),
          ),
          const SizedBox(height: VistaSheetSpace.noteToBody),
          for (final (i, g) in summary.groupings.indexed) ...[
            if (i > 0) const VistaHairline(),
            _row(context, i, g),
          ],
        ],
      ),
    );
  }

  Widget _row(BuildContext context, int i, String grouping) {
    final on = grouping == summary.tick;
    return Semantics(
      button: true,
      selected: on,
      label: 'Group by $grouping',
      excludeSemantics: true,
      child: VistaPressable(
        onTap: () {
          HapticFeedback.selectionClick();
          Navigator.of(context).pop(i);
        },
        child: SizedBox(
          height: 52,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  grouping,
                  style: VistaType.figures(VistaType.row).copyWith(
                    color: on
                        ? VistaColors.textPrimary
                        : VistaColors.textSecondary,
                  ),
                ),
              ),
              if (on)
                const Icon(
                  Icons.check_rounded,
                  size: 20,
                  color: VistaColors.textPrimary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
