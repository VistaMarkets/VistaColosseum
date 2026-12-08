import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../trade/trade_mock.dart';
import '../../design_system/design_system.dart';
import '../settings/settings_state.dart';

/// One swipeable page under the chart.
class ChartSheetPanel {
  const ChartSheetPanel(this.title, this.child);

  final String title;
  final Widget child;
}

/// Trading screen layout shared by trader markets and asset trade pages: a
/// header, a chart that resizes, the interval selector, a drag handle,
/// sideways-swiping panels with page dots, and Long / Short at the bottom.
///
/// Opens with the panels up on the first panel. Dragging the handle (or the
/// chart) down opens the chart full height; dragging up brings the panels

/// Settles a dragged panel: critically damped, carrying the fling's speed.
const _settleSpring = SpringDescription(mass: 1, stiffness: 500, damping: 45);

/// back. Builders receive `collapse`: 0 = chart open, 1 = panels up.
class ChartSheet extends StatefulWidget {
  const ChartSheet({
    super.key,
    required this.header,
    required this.chart,
    required this.panels,
    required this.intervals,
    required this.defaultInterval,
    required this.onNotBuilt,
    this.chartTypeAsset = VistaAssets.chartTypeToggle,
    this.onIntervalChanged,
    this.onChartType,
    this.onSide,
    this.onPanelChanged,
    this.sideNote,
    this.intervalAvailable,
    this.sidesEnabled = true,
    this.sidesReason,
    this.barAction,
  });

  final Widget Function(double collapse) header;
  final Widget Function(double collapse) chart;
  final List<ChartSheetPanel> panels;

  /// Every timeframe's label ([TradeMock.intervals]); the bar and its
  /// panel index into it.
  final List<String> intervals;
  final int defaultInterval;

  /// Whether the panel offers timeframe [index]; null offers all. A live
  /// chart offers only what the Gateway serves.
  final bool Function(int index)? intervalAvailable;
  final ValueChanged<String> onNotBuilt;

  /// Chart-type toggle art (line or candles selected).
  final String chartTypeAsset;

  /// Called with the new index when an interval is picked.
  final ValueChanged<int>? onIntervalChanged;

  /// Chart-type toggle tap; without it the toggle reports "not built".
  final VoidCallback? onChartType;

  /// Long or Short tapped: opens the order ticket on that side.
  final ValueChanged<TradeSide>? onSide;

  /// Said in brackets on the Long and Short buttons.
  final String? sideNote;

  /// False while the page has no price to trade at: Long and Short show at
  /// 35% and don't open a ticket (Figma done 501:5949).
  final bool sidesEnabled;

  /// Why Long and Short are off, said once above them ("ARB isn't
  /// tradable yet") instead of a tap that ends in a snackbar.
  final String? sidesReason;

  /// Takes Long and Short's place in the bottom bar when set: the asset
  /// page's Activity tab puts Manage position there while you hold one
  /// (Figma 1070:6755).
  final Widget? barAction;

  /// The panel shown changed (tapped or swiped to), by index.
  final ValueChanged<int>? onPanelChanged;

  @override
  State<ChartSheet> createState() => _ChartSheetState();
}

/// Short chart height with the panels up (Figma done 186:2462 "Candle
/// chart", 402 × 190).
const double _shortChart = 190;

/// Fixed rows between chart and panel: interval selector + handle row.
const double _selectorH = 44;
const double _handleH = 12;

/// The least height the panels are laid out at: their tabs' row.
const double _minPanelH = 52;

class _ChartSheetState extends State<ChartSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sheet = AnimationController(
    vsync: this,
    value: 1,
  );
  final _pages = PageController();

  String _sideLabel(String side) =>
      widget.sideNote == null ? side : '$side (${widget.sideNote})';
  int _page = 0;

  /// A chip's tap is sliding the pages to its panel.
  bool _sliding = false;
  late int _interval = widget.defaultInterval;

  /// The panel of every timeframe is open over the chart.
  bool _timeframesOpen = false;

  /// Picks timeframe [i]. One the bar doesn't show joins the viewer's
  /// recent picks (newest first, two at most) so it's there next time.
  void _pickInterval(int i) {
    if (!TradeMock.barIntervals.contains(i)) {
      TimeframeRecents.add(i);
    }
    setState(() {
      _interval = i;
      _timeframesOpen = false;
    });
    widget.onIntervalChanged?.call(i);
  }

  /// Distance the chart grows between the two states; set during layout.
  double _travel = 300;

  @override
  void dispose() {
    _sheet.dispose();
    _pages.dispose();
    super.dispose();
  }

  void _onDrag(DragUpdateDetails d) {
    _sheet.value = (_sheet.value - d.primaryDelta! / _travel).clamp(0.0, 1.0);
  }

  void _onDragEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final target = v > 400
        ? 0.0
        : v < -400
        ? 1.0
        : _sheet.value.roundToDouble();
    if (MediaQuery.disableAnimationsOf(context)) {
      _settle(target);
      return;
    }
    if ((target - _sheet.value).abs() > 0.5) HapticFeedback.lightImpact();
    // The spring keeps the finger's speed, so a fast fling stays fast.
    _sheet
        .animateWith(
          SpringSimulation(_settleSpring, _sheet.value, target, -v / _travel),
        )
        // Land exactly on the page; a spring stops a hair short.
        .then((_) {
          if (mounted) _sheet.value = target;
        });
  }

  void _settle(double target) {
    final instant = MediaQuery.disableAnimationsOf(context);
    _sheet.animateTo(
      target,
      duration: instant ? Duration.zero : VistaMotion.settle,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AnimatedBuilder(
          animation: _sheet,
          builder: (context, _) {
            final t = _sheet.value;
            return Column(
              children: [
                widget.header(t),
                Expanded(child: _body(t)),
                _tradeButtons(bottomInset),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _body(double t) {
    return LayoutBuilder(
      builder: (context, c) {
        // Chart-open padding (8 top, 14 bottom) folds away as panels rise.
        final padTop = lerpDouble(8, 0, t)!;
        final padBottom = lerpDouble(14, 0, t)!;
        final openChart = c.maxHeight - _selectorH - _handleH - 8 - 14;
        final shortChart = openChart < _shortChart ? openChart : _shortChart;
        _travel = (openChart - shortChart).clamp(1, double.infinity);
        final chartH = lerpDouble(openChart, shortChart, t)!;
        final panelH =
            c.maxHeight - _selectorH - _handleH - chartH - padTop - padBottom;

        final body = Column(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: _onDrag,
              onVerticalDragEnd: _onDragEnd,
              child: Column(
                children: [
                  // Full width: charts run edge to edge, their price axis
                  // keeping its own margin at the right.
                  Padding(
                    padding: EdgeInsets.only(top: padTop, bottom: padBottom),
                    child: SizedBox(height: chartH, child: widget.chart(t)),
                  ),
                  SizedBox(
                    height: _selectorH,
                    child: ValueListenableBuilder(
                      valueListenable: TimeframeRecents.picks,
                      builder: (context, recent, _) => VistaIntervalSelector(
                        labels: widget.intervals,
                        bar: TradeMock.barIntervals,
                        recent: [
                          for (final i in recent)
                            if (widget.intervalAvailable?.call(i) ?? true) i,
                        ],
                        selectedIndex: _interval,
                        chartTypeAsset: widget.chartTypeAsset,
                        onChanged: _pickInterval,
                        moreOpen: _timeframesOpen,
                        onMore: () =>
                            setState(() => _timeframesOpen = !_timeframesOpen),
                        onIndicators: () => widget.onNotBuilt('Indicators'),
                        onChartType:
                            widget.onChartType ??
                            () => widget.onNotBuilt('Chart type'),
                      ),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: t > 0.5 ? 'Expand chart' : 'Show panels',
                    onTap: () => _settle(t > 0.5 ? 0 : 1),
                    child: GestureDetector(
                      onTap: () => _settle(t > 0.5 ? 0 : 1),
                      child: const SizedBox(
                        height: _handleH,
                        width: double.infinity,
                        // Figma done 186:2462 "Grabber": 36 × 3, the leader colour.
                        child: Center(
                          child: VistaDragHandle(
                            color: VistaColors.leader,
                            height: 3,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: panelH.clamp(0, double.infinity),
              child: ClipRect(
                child: Opacity(
                  opacity: t,
                  child: IgnorePointer(
                    ignoring: t < 0.5,
                    // Kept built while the chart is open, laid out at
                    // least tab-high and clipped, so the page shown stays
                    // the tab selected (rebuilt, a PageView starts on its
                    // first page).
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      minHeight: math.max(panelH, _minPanelH),
                      maxHeight: math.max(panelH, _minPanelH),
                      child: _panels(),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
        if (!_timeframesOpen) return body;
        // The panel of every timeframe, over the chart just above the bar;
        // a tap anywhere else closes it.
        return Stack(
          children: [
            body,
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _timeframesOpen = false),
              ),
            ),
            Positioned(
              left: VistaSpace.gutter,
              right: VistaSpace.gutter,
              bottom: c.maxHeight - (padTop + chartH + padBottom) + 4,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : VistaMotion.state,
                curve: VistaMotion.enter,
                builder: (context, v, child) => Opacity(
                  opacity: v,
                  child: Transform.translate(
                    offset: Offset(0, 8 * (1 - v)),
                    child: child,
                  ),
                ),
                child: VistaTimeframePanel(
                  labels: widget.intervals,
                  groups: TradeMock.intervalGroups,
                  selectedIndex: _interval,
                  available: widget.intervalAvailable,
                  onPick: _pickInterval,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _panels() {
    return Column(
      // Full width, so the tabs start at the left gutter like every other
      // tab row instead of centring on their own width.
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // One tap to any panel (swiping still works): the panels' names as
        // chips, following the page (Figma done 186:2462 "Tabs · chips").
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
          child: Row(
            children: [
              for (final (i, p) in widget.panels.indexed) ...[
                if (i > 0) const SizedBox(width: VistaSpace.md),
                VistaFilterChip(
                  label: p.title,
                  selected: i == _page,
                  tab: true,
                  // Four panels (a trader market) in 16pt sides ran 8pt
                  // past the gutter on a 402 phone and looked cut off;
                  // 12pt sides fit them. Narrower phones still scroll.
                  horizontalPadding: widget.panels.length > 3
                      ? VistaSpace.xl
                      : null,
                  onPressed: () {
                    if (i == _page) return;
                    setState(() => _page = i);
                    widget.onPanelChanged?.call(i);
                    final instant = MediaQuery.disableAnimationsOf(context);
                    // The page the slide passes on its way (Callers, going
                    // from Activity to Position) must not take the chip
                    // back; and a rebuild of the page that owns this sheet
                    // (its bar changing with the panel) can cut the slide
                    // short, so it lands on the chip's page regardless.
                    _sliding = true;
                    _pages
                        .animateToPage(
                          i,
                          duration: instant
                              ? Duration.zero
                              : VistaMotion.sheetIn,
                          curve: VistaMotion.enter,
                        )
                        .whenComplete(() {
                          _sliding = false;
                          if (!mounted || !_pages.hasClients) return;
                          if (_pages.page?.round() != _page) {
                            _pages.jumpToPage(_page);
                          }
                        });
                  },
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: PageView(
            controller: _pages,
            onPageChanged: (i) {
              if (_sliding || i == _page) return;
              setState(() => _page = i);
              widget.onPanelChanged?.call(i);
            },
            children: [
              // Each page scrolls when the phone is too short to show it.
              for (final p in widget.panels)
                SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: VistaSpace.gutter,
                    vertical: VistaSpace.lg,
                  ),
                  child: p.child,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _tradeButtons(double bottomInset) {
    return Container(
      decoration: const BoxDecoration(
        color: VistaColors.background,
        border: Border(top: BorderSide(color: VistaColors.hairline)),
      ),
      // Figma done 186:2462: the buttons 16 under the bar's rule.
      padding: EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        VistaSpace.gutter,
        VistaSpace.gutter,
        bottomInset > 0 ? bottomInset : VistaSpace.gutter,
      ),
      child: ValueListenableBuilder(
        valueListenable: DisplayPrefs.longOnRight,
        builder: (context, longOnRight, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.barAction case final action?)
              action
            else ...[
              if (!_sidesLive && widget.sidesReason != null) ...[
                Text(
                  widget.sidesReason!,
                  textAlign: TextAlign.center,
                  style: VistaType.caption.copyWith(
                    color: VistaColors.textSecondary,
                  ),
                ),
                const SizedBox(height: VistaSpace.md),
              ],
              _sides(longOnRight),
            ],
          ],
        ),
      ),
    );
  }

  /// Long and Short work only with a price and somewhere to send them: no
  /// handler means no ticket, so the pair is off rather than a dead end.
  bool get _sidesLive => widget.sidesEnabled && widget.onSide != null;

  Widget _sides(bool longOnRight) => Opacity(
    opacity: _sidesLive ? 1 : .35,
    child: IgnorePointer(
      ignoring: !_sidesLive,
      child: VistaSidePair(
        longOnRight: longOnRight,
        long: VistaPillButton(
          label: _sideLabel('Long'),
          variant: VistaPillVariant.long,
          // Simulated only: the demo never places an order.
          onPressed: () => widget.onSide?.call(TradeSide.long),
        ),
        short: VistaPillButton(
          label: _sideLabel('Short'),
          variant: VistaPillVariant.short,
          onPressed: () => widget.onSide?.call(TradeSide.short),
        ),
      ),
    ),
  );
}

/// The timeframes the viewer last picked from the panel, newest first, two
/// at most: the bar keeps them after its fixed ones, on every chart, for
/// the session.
abstract final class TimeframeRecents {
  static final picks = ValueNotifier<List<int>>(const []);

  static void add(int i) =>
      picks.value = [i, ...picks.value.where((p) => p != i)].take(2).toList();

  static void reset() => picks.value = const [];
}
