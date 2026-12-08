part of 'order_ticket.dart';

/// Opens the Figma dollar keypad, with a caller's context when backing a call.
/// The asset page can pass its selected venue so the chart and order share it.
Future<void> showKeypadOrderTicket(
  BuildContext context, {
  required String symbol,
  required TradeSide side,
  TradeIdea? call,
  String? sourceCallId,
  bool hasCallEntry = true,
  int? maxLeverage,
  ValueListenable<Decimal>? price,
  String? venue,
  DateTime? settledEdge,
  OpenOrder? replacing,
  PortfolioPosition? addingTo,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => KeypadOrderTicket(
      symbol: symbol,
      side: side,
      call: call,
      sourceCallId: sourceCallId,
      hasCallEntry: hasCallEntry,
      maxLeverage: maxLeverage,
      price: price ?? MarketPrices.of(symbol),
      venue: venue,
      settledEdge: settledEdge,
      replacing: replacing,
      addingTo: addingTo,
    ),
  ),
);

/// Back a call with the dollar keypad (Figma's trade input), on an asset
/// or a trader's market alike. A trader's market trades at 1×, paid in
/// full: the keypad's leverage is capped there and it draws no liquidation.
Future<void> showCallOrderTicket(
  BuildContext context, {
  required TradeIdea idea,
  String? sourceCallId,
  bool hasCallEntry = true,
  VoidCallback? onDetails,
}) {
  final id =
      sourceCallId ?? idea.callId ?? '${idea.callerHandle}/${idea.ticker}';
  return showKeypadOrderTicket(
    context,
    symbol: idea.ticker,
    side: idea.side,
    call: idea,
    sourceCallId: id,
    hasCallEntry: hasCallEntry,
  );
}

enum _KeypadMode { order, exits, leverage }

class KeypadOrderTicket extends StatefulWidget {
  const KeypadOrderTicket({
    super.key,
    required this.symbol,
    required this.side,
    required this.price,
    required this.hasCallEntry,
    this.call,
    this.sourceCallId,
    this.maxLeverage,
    this.venue,
    this.settledEdge,
    this.replacing,
    this.addingTo,
  });

  final String symbol;
  final TradeSide side;
  final ValueListenable<Decimal> price;
  final TradeIdea? call;
  final String? sourceCallId;
  final bool hasCallEntry;
  final int? maxLeverage;
  final String? venue;
  final DateTime? settledEdge;

  /// A resting limit order this edits (its receipt's Edit price ›): the
  /// keypad opens on Limit at that order's price, leverage and size, and
  /// the new order replaces it when it rests.
  final OpenOrder? replacing;

  /// The open position this ticket adds to, from its sheet's Add to
  /// position: a market or limit order at its leverage, merged into it on a
  /// fill. No leverage or exits to choose; the position keeps its own.
  final PortfolioPosition? addingTo;

  /// The place button.
  static const placeKey = ValueKey('ticket-place');

  /// The plain-words risk line ("You lose $200 if ETH falls to …").
  static const riskKey = ValueKey('ticket-risk');

  /// The leverage presets; a market's cap drops the ones above it.
  static const presets = [2, 5, 10];

  String? get sourceAuthorHandle => call?.callerHandle;

  @override
  State<KeypadOrderTicket> createState() => _KeypadOrderTicketState();
}

class _KeypadOrderTicketState extends State<KeypadOrderTicket>
    with SingleTickerProviderStateMixin {
  final _actionId = _newActionId();
  late final _market = _Market.of(widget.symbol);

  /// What the chart gives up so the keypad fits above the button: the
  /// content's overflow, measured after layout, when it is at most
  /// [_maxChartTrim]. Past that (1.3× text, a short phone) nothing is
  /// trimmed and the page scrolls instead.
  double _chartTrim = 0;
  static const double _maxChartTrim = 72;
  final _contentKey = GlobalKey();

  void _fitChart(double viewport) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = _contentKey.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      // The content at full chart height, against the room there is.
      final overflow = box.size.height + _chartTrim + _scrollTop - viewport;
      // Trim only when that makes it fit; when it can't, the chart keeps
      // its height and the page scrolls, as it always has.
      final trim = overflow <= 0 || overflow > _maxChartTrim ? 0.0 : overflow;
      if ((trim - _chartTrim).abs() > 0.5) setState(() => _chartTrim = trim);
    });
  }

  static const double _scrollTop = 7;
  late final _updates = Listenable.merge([
    widget.price,
    Scenario.cashCents,
    LiveAssets.figures,
    if (widget.venue case final venue?) VenueQuotes.of(widget.symbol, venue),
    if (Repositories.assetsLive) PriceFeedHealth.polls,
  ]);

  _KeypadMode _mode = _KeypadMode.order;
  bool _limit = false;
  bool _editingPrice = false;
  bool _replacePrice = false;
  bool _openingReview = false;
  bool _showProblem = false;
  int _leverage = 2;
  int _previousLeverage = 2;
  int _stop = 0;
  int _target = 0;
  String _cash = '200';
  String _price = '';
  OrderIntent? _review;

  /// The review rising over the keypad (0 = keypad, 1 = review at rest).
  /// Up on [VistaMotion.sheet] over [VistaMotion.sheetIn], away on
  /// [VistaMotion.exit] over [VistaMotion.sheetOut]; a cross-fade of
  /// [VistaMotion.reduced] under Reduce Motion.
  late final AnimationController _reviewMotion = AnimationController(
    vsync: this,
    duration: VistaMotion.sheetIn,
    reverseDuration: VistaMotion.sheetOut,
  )..addStatusListener((_) => setState(() {}));
  late final Animation<double> _reviewCurve = CurvedAnimation(
    parent: _reviewMotion,
    curve: VistaMotion.sheet,
    reverseCurve: VistaMotion.exit,
  );

  /// How far below its place the receipt starts, as a share of the page.
  static const _riseFrom = .35;

  /// The left-edge strip that swipes the review back (iOS's own width).
  static const _edgeWidth = 20.0;

  /// A finger on the edge: the review follows it sideways, as a page
  /// does, rather than sinking.
  bool _swiping = false;
  bool _closingReview = false;

  /// An order filled and its receipt is printing: the ticket holds
  /// still until it closes itself.
  bool _committing = false;
  List<double>? _history;
  bool _historyFailed = false;

  bool get _long => widget.side == TradeSide.long;
  Decimal get _quote => widget.price.value;
  Decimal get _entry => _limit ? _figure(_price) : _quote;
  bool get _quoteUnavailable =>
      Repositories.assetsLive && PriceFeedHealth.unavailable;
  bool get _hasExits => _stop != 0 || _target != 0;

  // The prototype's leverage input allows 2×–10×. Apply a lower market
  // limit when one is supplied, including venues that only allow 1×.
  int get _maxLeverage =>
      (widget.maxLeverage ?? _market.maxLeverage).clamp(1, 10);
  int get _minLeverage => math.min(2, _maxLeverage);

  int get _marginCents => (int.tryParse(_cash) ?? 0) * 100;
  int get _notionalCents => _marginCents * _leverage;

  /// A trader's market (Nova, lunaq): 1×, paid in full, so the ticket shows
  /// no leverage to choose.
  bool get _traderMarket => !Scenario.tradable(widget.symbol);

  /// The leverage presets' 44 row and the 14 under it, which a trader's
  /// market gives to the chart.
  static const double _leverageGap = 14;
  static const double _leverageRowHeight = 44 + _leverageGap;

  /// None on a trader's market: it trades at 1×, paid in full.
  /// Adding: the whole position's, at its averaged entry.
  Decimal get _liquidation => _traderMarket
      ? Decimal.zero
      : widget.addingTo == null
      ? roughLiquidation(_entry, _leverage, long: _long)
      : Scenario.liquidationAfter(_intent);

  /// What is at stake, in plain words, before review: the cash put in is
  /// what is lost if the price reaches liquidation. "You lose $200 if ETH
  /// falls to about $1,499 (−49%)". None on a trader's market (1×, no
  /// liquidation), with no amount, or while setting leverage.
  String? get _riskLine {
    if (_traderMarket || _marginCents <= 0) return null;
    if (_mode == _KeypadMode.leverage) return null;
    final entry = _entry;
    final liq = _liquidation;
    if (entry <= Decimal.zero || liq <= Decimal.zero) return null;
    final move = divide(
      (liq - entry).abs() * Decimal.fromInt(100),
      entry,
      scale: 2,
    );
    final pct = move == null ? '' : ' (${_long ? '−' : '+'}${move.round()}%)';
    // Adding puts the whole position's margin at stake, not just this.
    final atStake = _marginCents + (widget.addingTo?.marginCents ?? 0);
    return 'You lose ${_wholeOrCents(atStake)} if ${widget.symbol} '
        '${_long ? 'falls' : 'rises'} to about '
        '${MarketPrices.formatDecimal(liq, compact: true)}$pct';
  }

  String? get _problem {
    if (_quoteUnavailable || _quote <= Decimal.zero) return 'Price unavailable';
    if (_marginCents <= 0) return 'Enter an amount';
    if (_limit && _entry <= Decimal.zero) return 'Enter a limit price';
    return Scenario.problem(_intent);
  }

  OrderIntent get _intent => OrderIntent(
    actionId: _actionId,
    symbol: widget.symbol,
    name: _market.name,
    side: widget.side,
    units:
        divide(Decimal.fromInt(_notionalCents).shift(-2), _entry, scale: 8) ??
        Decimal.zero,
    price: _entry,
    notionalCents: _notionalCents,
    leverage: _leverage,
    kind: _limit ? OrderKind.limit : OrderKind.market,
    icon: _market.icon,
    takeProfit: _exitPrice(_target, profit: true),
    stopLoss: _exitPrice(_stop, profit: false),
    addTo: widget.addingTo?.id,
    sourceCallId: widget.sourceCallId ?? widget.call?.callId,
    sourceAuthorHandle: widget.call?.callerHandle,
  );

  Decimal? _exitPrice(int percent, {required bool profit}) {
    if (percent == 0 || _entry <= Decimal.zero) return null;
    final change = Decimal.fromInt(percent).shift(-2);
    return _entry *
        (profit == _long ? Decimal.one + change : Decimal.one - change);
  }

  // Keep loss triggers before liquidation and prices above zero.
  int get _maxStop => ((100 / _leverage) - .5).ceil() - 1;

  void _setLeverage(int leverage) {
    if (_leverage == leverage) return;
    HapticFeedback.selectionClick();
    setState(() {
      _leverage = leverage;
      if (_mode != _KeypadMode.leverage) _stop = math.min(_stop, _maxStop);
    });
  }

  void _finishLeverage({required bool apply}) => setState(() {
    if (apply) {
      _stop = math.min(_stop, _maxStop);
    } else {
      _leverage = _previousLeverage;
    }
    _mode = _KeypadMode.order;
  });

  @override
  void initState() {
    super.initState();
    _leverage = _minLeverage;
    if (widget.addingTo case final p?) {
      _leverage = p.leverage.clamp(_minLeverage, _maxLeverage);
    }
    if (widget.replacing case final o?) {
      _limit = true;
      _leverage = o.leverage.clamp(_minLeverage, _maxLeverage);
      _price = o.limitPrice.toString();
      // The cash behind it: its size at its price, over its leverage.
      final cash = o.quantity * o.limitPrice / Decimal.fromInt(_leverage);
      _cash = cash
          .toDecimal(scaleOnInfinitePrecision: 2)
          .round(scale: 2)
          .toString();
    }
    _loadHistory();
  }

  @override
  void dispose() {
    _reviewMotion.dispose();
    super.dispose();
  }

  /// Back to the keypad: the receipt sinks (or slides off, after a swipe),
  /// then the review goes.
  Future<void> _closeReview() async {
    if (_review == null || _closingReview) return;
    _closingReview = true;
    final reduce = MediaQuery.disableAnimationsOf(context);
    _reviewMotion.reverseDuration = reduce
        ? VistaMotion.reduced
        : VistaMotion.sheetOut;
    await _reviewMotion.reverse().orCancel.catchError((_) {});
    if (!mounted) return;
    setState(() {
      _review = null;
      _closingReview = false;
      _swiping = false;
    });
  }

  void _swipeStart(DragStartDetails _) => setState(() => _swiping = true);

  void _swipeUpdate(DragUpdateDetails d) {
    final width = context.size?.width ?? 1;
    _reviewMotion.value -= (d.primaryDelta ?? 0) / width;
  }

  void _swipeEnd(DragEndDetails d) {
    final width = context.size?.width ?? 1;
    final flung = (d.primaryVelocity ?? 0) / width > 1;
    if (flung || _reviewMotion.value < .5) {
      _closeReview();
    } else {
      _reviewMotion.forward().orCancel.catchError((_) {}).whenComplete(() {
        if (mounted) setState(() => _swiping = false);
      });
    }
  }

  Future<void> _loadHistory() async {
    final venue = widget.venue;
    // Without a venue, use the Gateway's existing shared market history
    // in live mode. The demo loads its normal seeded candles.
    if (Repositories.assetsLive &&
        (venue == null || widget.settledEdge == null)) {
      return;
    }
    try {
      final candles = await Repositories.assets.latestCandles(
        widget.symbol,
        CandleGranularity.h1,
        count: 24,
        venue: venue,
        settledEdge: widget.settledEdge,
      );
      if (!mounted) return;
      setState(() {
        _history = [for (final candle in candles) candle.close];
        _historyFailed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _historyFailed = true);
    }
  }

  void _selectType(bool limit) => setState(() {
    _limit = limit;
    _editingPrice = false;
    _showProblem = false;
    if (limit && _price.isEmpty && _quote > Decimal.zero) {
      _price = _quote.toString();
    }
  });

  void _key(String key) => setState(() {
    _showProblem = false;
    if (_editingPrice) {
      final input = _replacePrice && key != '⌫' ? '' : _price;
      _price = applyKey(input, key, decimals: maxPricePlaces);
      _replacePrice = false;
    } else {
      _cash = key == 'Clear' ? '' : applyKey(_cash, key, decimals: 0);
    }
  });

  void _back() {
    if (_committing) return;
    if (_review != null) {
      _closeReview();
    } else if (_mode == _KeypadMode.leverage) {
      _finishLeverage(apply: false);
    } else if (_mode == _KeypadMode.exits) {
      setState(() => _mode = _KeypadMode.order);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _openReview() async {
    if (_openingReview || _review != null) return;
    if (_problem != null) {
      HapticFeedback.heavyImpact();
      setState(() => _showProblem = true);
      return;
    }
    _openingReview = true;
    try {
      // Opening the review commits nothing: a selection tick. The medium
      // impact is the fill's (MOBILE_INTERACTIONS §5).
      HapticFeedback.selectionClick();
      if (!await _confirmRisk(context) || !mounted) return;
      if (_problem != null) {
        setState(() => _showProblem = true);
        return;
      }
      final reduce = MediaQuery.disableAnimationsOf(context);
      _reviewMotion.duration = reduce
          ? VistaMotion.reduced
          : VistaMotion.sheetIn;
      setState(() => _review = _intent);
      _reviewMotion.forward(from: 0);
    } finally {
      _openingReview = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _mode == _KeypadMode.order && _review == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListenableBuilder(
                listenable: _updates,
                builder: (context, _) => _keypadAndReview(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The keypad, with the review rising over it. At rest the keypad is
  /// offstage under the review, so only one page is in the tree to find,
  /// read or tap.
  Widget _keypadAndReview() {
    final review = _review;
    final atRest = review != null && _reviewMotion.isCompleted && !_swiping;
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: atRest,
          child: IgnorePointer(
            ignoring: review != null,
            child: _entryContent(),
          ),
        ),
        if (review != null) _risingReview(),
      ],
    );
  }

  /// The review over the keypad: the page darkens in behind as the
  /// receipt rises from below into place; a swipe from the left edge
  /// carries it off sideways instead.
  Widget _risingReview() {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _reviewCurve,
      builder: (context, child) {
        final t = _swiping ? _reviewMotion.value : _reviewCurve.value;
        final shown = t.clamp(0.0, 1.0);
        final Widget moved;
        if (reduce) {
          moved = child!;
        } else if (_swiping) {
          moved = FractionalTranslation(
            translation: Offset(1 - shown, 0),
            child: child,
          );
        } else {
          moved = FractionalTranslation(
            translation: Offset(0, (1 - shown) * _riseFrom),
            child: child,
          );
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: VistaColors.background.withValues(alpha: shown)),
            Opacity(
              opacity: reduce ? shown : math.min(1, shown * 1.6),
              child: moved,
            ),
          ],
        );
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          _reviewContent(),
          // iOS swipe-back from the left edge, as on any pushed page.
          if (!_committing)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: _edgeWidth,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: _swipeStart,
                onHorizontalDragUpdate: _swipeUpdate,
                onHorizontalDragEnd: _swipeEnd,
              ),
            ),
        ],
      ),
    );
  }

  // Figma 1014:6640: no title bar; the receipt sits on the bottom of the
  // page, Confirm where Open was. Cancel (and back) returns to the keypad.
  Widget _reviewContent() => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight - 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ReviewPanel(
              intent: _review!,
              requote: () => _intent,
              keypad: true,
              replacing: widget.replacing,
              validate: () => _quoteUnavailable ? 'Price unavailable' : null,
              onCancel: _back,
              onCommit: () => setState(() => _committing = true),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _entryContent() {
    final problem = _showProblem ? _problem : null;
    final editingLeverage = _mode == _KeypadMode.leverage;
    final call = widget.call;
    final source = widget.venue;
    final live = LiveAssets.figures.value[widget.symbol];
    final venueChange = source == null
        ? null
        : VenueQuotes.of(widget.symbol, source).value?.change24hPct?.value;
    final change = Repositories.assetsLive
        ? (source == null
              ? live?.changePct
              : venueChange == null
              ? null
              : toPixels(venueChange))
        : TradeMock.quotes[widget.symbol]?.changePct;
    final footer = editingLeverage
        ? 'Done'
        : call == null || _limit
        ? 'Review order'
        : 'Open ${widget.symbol} ${_mode == _KeypadMode.exits ? widget.side.label : widget.side.label.toLowerCase()}';
    final history = _history ?? (source == null ? live?.line : null);
    final chartMessage = _quoteUnavailable || _historyFailed
        ? 'Chart unavailable'
        : Repositories.assetsLive && source == null && history == null
        ? 'No recent data'
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(),
        Expanded(
          child: LayoutBuilder(
            builder: (context, bounds) {
              _fitChart(bounds.maxHeight);
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, _scrollTop, 16, 0),
                child: Column(
                  key: _contentKey,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: SizedBox(
                        // A trader's market, and an add, have no leverage
                        // row: the chart takes its height, so the cash input
                        // and keypad sit where they always do. The chart is
                        // what gives way when the keypad wouldn't fit.
                        height:
                            (call == null ? 216 : 220) +
                            (_traderMarket || widget.addingTo != null
                                ? _leverageRowHeight
                                : 0) -
                            _chartTrim,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (call != null) ...[
                              Text(
                                call.question,
                                style: _keypadType(22, weight: FontWeight.w700),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                call.callerHandle,
                                style: _keypadType(13, muted: true),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 8),
                            ],
                            _OrderQuote(
                              market: _market,
                              side: widget.side,
                              quote: _quoteUnavailable ? null : _quote,
                              change: _quoteUnavailable ? null : change,
                            ),
                            const SizedBox(height: 6),
                            Expanded(
                              child: LayoutBuilder(
                                builder: (context, bounds) => _OrderPriceChart(
                                  height: bounds.maxHeight,
                                  quote: _quote,
                                  history: history,
                                  message: chartMessage,
                                  liquidation: _liquidation,
                                  call: widget.hasCallEntry ? call : null,
                                  side: widget.side,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: call == null ? 16 : 12),
                    _cashCard(problem),
                    // The risk line sits in the 24 that was here, so the
                    // layout keeps its height: 4, a 16 line, 4.
                    SizedBox(
                      height: 24,
                      child: switch (_riskLine) {
                        final risk? => Padding(
                          padding: const EdgeInsets.fromLTRB(
                            VistaSpace.xs,
                            VistaSpace.xs,
                            VistaSpace.xs,
                            VistaSpace.xs,
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              risk,
                              key: KeypadOrderTicket.riskKey,
                              style: _keypadType(13, muted: true),
                            ),
                          ),
                        ),
                        null => null,
                      },
                    ),
                    // Adding keeps the position's leverage.
                    if (!_traderMarket && widget.addingTo == null) ...[
                      if (editingLeverage)
                        _OrderLeverageSlider(
                          value: _leverage,
                          min: _minLeverage,
                          max: _maxLeverage,
                          onChanged: _setLeverage,
                        )
                      else
                        _leveragePresets(),
                      const SizedBox(height: _leverageGap),
                    ],
                    if (_mode == _KeypadMode.exits) ...[
                      _OrderExitControls(
                        label: 'Stop loss',
                        color: VistaColors.short,
                        percent: _stop,
                        max: _maxStop,
                        price: _exitPrice(_stop, profit: false),
                        onChanged: (value) => setState(() => _stop = value),
                      ),
                      const SizedBox(height: 10),
                      _OrderExitControls(
                        label: 'Take profit',
                        color: VistaColors.long,
                        percent: _target,
                        max: _long ? 100 : 99,
                        price: _exitPrice(_target, profit: true),
                        onChanged: (value) => setState(() => _target = value),
                      ),
                    ] else
                      const SizedBox(height: 1),
                    if (_mode != _KeypadMode.exits)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: VistaKeypad(
                          brand: true,
                          clear: !_editingPrice,
                          onKey: _key,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (problem != null && !editingLeverage)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      problem,
                      style: _keypadType(13, color: VistaColors.short),
                    ),
                  ),
                ),
              _KeypadButton(
                key: KeypadOrderTicket.placeKey,
                label: footer,
                onTap: editingLeverage
                    ? () => _finishLeverage(apply: true)
                    : _openReview,
                child: Container(
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: editingLeverage
                        ? VistaColors.paper
                        : widget.side.color,
                    borderRadius: BorderRadius.circular(VistaRadius.pill),
                  ),
                  child: Text(
                    footer,
                    style: _keypadType(
                      17,
                      weight: FontWeight.w700,
                      color: VistaColors.onAccent,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _header() {
    if (_mode != _KeypadMode.order) {
      return SizedBox(
        height: 44,
        child: Center(
          child: Text(
            _mode == _KeypadMode.exits ? 'Set exits' : 'Set leverage',
            style: _keypadType(17),
          ),
        ),
      );
    }
    return SizedBox(
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 194,
            height: 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              color: VistaColors.surface,
            ),
          ),
          SizedBox(
            width: 194,
            child: Row(
              children: [
                for (final limit in [false, true])
                  Expanded(
                    child: _choice(
                      limit ? 'Limit' : 'Market',
                      selected: limit == _limit,
                      fontSize: 16,
                      background: Colors.transparent,
                      onTap: () => _selectType(limit),
                    ),
                  ),
              ],
            ),
          ),
          // The back slot every page uses (the asset page, a trader's
          // market, notifications): a 44 box 4 in, the 24 chevron centred,
          // so its ink lands at 21 here too rather than 12.
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: VistaSpace.xs),
              child: _KeypadButton(
                label: 'Back',
                onTap: _back,
                child: const SizedBox.square(
                  dimension: VistaSize.tapTarget,
                  child: Center(
                    child: VistaIcon(VistaAssets.back, size: VistaSize.icon),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cashCard(String? problem) {
    final balance = _wholeOrCents(Scenario.cashCents.value);
    final position = _wholeOrCents(_notionalCents);
    final inExits = _mode == _KeypadMode.exits;
    // Adding keeps the position's own exits.
    final showExits = _mode != _KeypadMode.leverage && widget.addingTo == null;
    final exitLabel = inExits
        ? 'remove exits'
        : _hasExits
        ? 'Edit stop loss'
        : 'Add stop loss';
    final amount = _dollars(_cash);
    return Container(
      height: 116,
      decoration: BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: problem == null ? null : Border.all(color: VistaColors.short),
      ),
      child: Stack(
        children: [
          // Market and Limit morph rather than jump: the two-field Limit
          // layout fades in with its price field sliding from the right,
          // and back out the same way (a cross-fade under Reduce Motion).
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? VistaMotion.reduced
                  : VistaMotion.state,
              switchInCurve: VistaMotion.enter,
              switchOutCurve: VistaMotion.exit,
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [...previous, ?current],
              ),
              transitionBuilder: (child, animation) {
                final limit = child.key == const ValueKey('cash-limit');
                final still = MediaQuery.disableAnimationsOf(context);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween(
                      begin: still
                          ? Offset.zero
                          : Offset(limit ? .08 : -.04, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                );
              },
              child: _limit
                  ? KeyedSubtree(
                      key: const ValueKey('cash-limit'),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 8, 8, 28),
                        child: Row(
                          children: [
                            Expanded(
                              child: _priceField(
                                'Cash to use',
                                amount,
                                selected: !_editingPrice,
                                onTap: () =>
                                    setState(() => _editingPrice = false),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Expanded(
                              child: _priceField(
                                'Limit price',
                                _dollars(_price),
                                selected: _editingPrice,
                                onTap: () => setState(() {
                                  if (!_editingPrice) _replacePrice = true;
                                  _editingPrice = true;
                                }),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : KeyedSubtree(
                      key: const ValueKey('cash-market'),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      'Cash to use',
                                      style: _keypadType(17),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 2,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: Text(
                                      '$balance available',
                                      style: _keypadType(13, muted: true),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Row(
                                  children: [
                                    Text(
                                      amount,
                                      style: _keypadType(
                                        48,
                                        weight: FontWeight.w800,
                                      ),
                                    ),
                                    if (!inExits &&
                                        _mode == _KeypadMode.order) ...[
                                      const SizedBox(width: 5),
                                      Container(
                                        width: 2,
                                        height: 37,
                                        color: VistaColors.textMuted,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
          Positioned(
            left: 18,
            right: showExits ? 111 : 18,
            bottom: 7,
            child: Text(
              widget.addingTo != null
                  ? 'Adds $position to your '
                        '${_wholeOrCents(widget.addingTo!.notionalCents)} at '
                        '${leverageLabel(_leverage)}'
                  : _traderMarket
                  ? '$position position'
                  : '$position position at ${leverageLabel(_leverage)}',
              style: _keypadType(13, muted: true),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (showExits)
            Positioned(
              right: 16,
              bottom: 0,
              child: _KeypadButton(
                label: exitLabel,
                onTap: () => setState(() {
                  if (inExits) {
                    _stop = 0;
                    _target = 0;
                  }
                  _mode = inExits ? _KeypadMode.order : _KeypadMode.exits;
                }),
                child: SizedBox(
                  height: 44,
                  child: Center(child: Text(exitLabel, style: _keypadType(14))),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _priceField(
    String label,
    String value, {
    required bool selected,
    required VoidCallback onTap,
  }) => _KeypadButton(
    label: label,
    value: value,
    selected: selected,
    onTap: onTap,
    child: Container(
      height: 80,
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(
        color: selected ? VistaColors.surfaceRaised : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _keypadType(15, muted: !selected)),
          Expanded(
            child: FittedBox(
              alignment: Alignment.topLeft,
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: _keypadType(29, weight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _leveragePresets() {
    final presets = KeypadOrderTicket.presets
        .where((l) => l <= _maxLeverage)
        .toList();
    if (presets.isEmpty) presets.add(_minLeverage);
    final custom = _maxLeverage > _minLeverage;
    return LayoutBuilder(
      builder: (context, bounds) {
        final labelWidth = bounds.maxWidth < 336 ? 64.0 : 88.0;
        const gap = 4.0;
        final rest = bounds.maxWidth - labelWidth - gap * presets.length;
        final presetWidth = math.max(
          44.0,
          rest / (presets.length + (custom ? 2 : 0)),
        );
        return Row(
          children: [
            SizedBox(
              width: labelWidth,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text('Leverage', style: _keypadType(15)),
              ),
            ),
            for (final preset in presets) ...[
              SizedBox(
                width: presetWidth,
                child: _choice(
                  leverageLabel(preset),
                  selected: _leverage == preset,
                  onTap: () => _setLeverage(preset),
                ),
              ),
              const SizedBox(width: gap),
            ],
            if (custom)
              Expanded(
                child: _choice(
                  'Custom',
                  selected: !presets.contains(_leverage),
                  onTap: () => setState(() {
                    _previousLeverage = _leverage;
                    _mode = _KeypadMode.leverage;
                  }),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _choice(
    String label, {
    required bool selected,
    required VoidCallback onTap,
    double fontSize = 14,
    Color background = VistaColors.surface,
  }) => _KeypadButton(
    label: label,
    selected: selected,
    onTap: onTap,
    child: SizedBox(
      height: 44,
      child: Center(
        child: Container(
          height: 32,
          margin: background == Colors.transparent
              ? const EdgeInsets.symmetric(horizontal: 2)
              : EdgeInsets.zero,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? VistaColors.paper : background,
            borderRadius: BorderRadius.circular(17),
          ),
          child: Text(
            label,
            style: _keypadType(
              fontSize,
              color: selected
                  ? VistaColors.ink
                  : background == Colors.transparent
                  ? VistaColors.textMuted
                  : VistaColors.paper,
            ),
          ),
        ),
      ),
    ),
  );
}

TextStyle _keypadType(
  double size, {
  bool muted = false,
  Color? color,
  FontWeight weight = FontWeight.w600,
}) => VistaType.bodyCalm.copyWith(
  fontSize: size,
  fontWeight: weight,
  height: 1.15,
  color: color ?? (muted ? VistaColors.textMuted : VistaColors.paper),
);

String _wholeOrCents(int cents) =>
    _dollars(Decimal.fromInt(cents).shift(-2).toString());

String _dollars(String input) {
  final value = _figure(input);
  final dot = input.indexOf('.');
  final places = dot == -1 ? 0 : input.length - dot - 1;
  return '\$${groupDecimal(value, places)}${input.endsWith('.') ? '.' : ''}';
}

class _KeypadButton extends StatelessWidget {
  const _KeypadButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.value,
    this.selected,
  });

  final String label;
  final String? value;
  final bool? selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    value: value,
    onTap: onTap,
    excludeSemantics: true,
    child: VistaPressable(onTap: onTap, child: child),
  );
}
