import 'package:decimal/decimal.dart';

import '../../api/wire_decimal.dart';

/// Equity and its 24h move (`PortfolioSummary` in the staged client
/// contract). [equityUsd] counts settled funds only.
class PortfolioSummary {
  const PortfolioSummary({
    required this.equityUsd,
    required this.change24hUsd,
    required this.change24hPct,
    required this.openPositions,
    required this.openOrders,
    required this.asOf,
  });

  factory PortfolioSummary.fromJson(Map<String, dynamic> j) => PortfolioSummary(
    equityUsd: WireDecimal.parse(j['equityUsd']),
    change24hUsd: WireDecimal.parse(j['change24hUsd']),
    change24hPct: WireDecimal.parse(j['change24hPct']),
    openPositions: j['openPositions'] as int,
    openOrders: j['openOrders'] as int,
    asOf: DateTime.parse(j['asOf'] as String),
  );

  final WireDecimal equityUsd;
  final WireDecimal change24hUsd;
  final WireDecimal change24hPct;
  final int openPositions;
  final int openOrders;
  final DateTime asOf;
}

/// One open position (`Position`).
class LivePosition {
  const LivePosition({
    required this.positionId,
    required this.assetId,
    required this.symbol,
    required this.name,
    required this.long,
    required this.leverage,
    required this.marginUsd,
    required this.entryPrice,
    required this.markPrice,
    required this.liquidationPrice,
    required this.unrealizedPnlUsd,
    required this.unrealizedPnlPct,
    required this.notionalUsd,
    required this.openedAt,
    this.stopLossPrice,
    this.takeProfitPrice,
  });

  factory LivePosition.fromJson(Map<String, dynamic> j) {
    final asset = j['asset'] as Map<String, dynamic>;
    return LivePosition(
      positionId: j['positionId'] as String,
      assetId: asset['assetId'] as String,
      symbol: asset['symbol'] as String,
      name: asset['name'] as String,
      long: _long(j['direction']),
      leverage: WireDecimal.parse(j['leverage']),
      marginUsd: WireDecimal.parse(j['marginUsd']),
      entryPrice: WireDecimal.parse(j['entryPrice']),
      markPrice: WireDecimal.parse(j['markPrice']),
      liquidationPrice: WireDecimal.parse(j['liquidationPrice']),
      unrealizedPnlUsd: WireDecimal.parse(j['unrealizedPnlUsd']),
      unrealizedPnlPct: WireDecimal.parse(j['unrealizedPnlPct']),
      stopLossPrice: WireDecimal.parseOrNull(j['stopLossPrice']),
      takeProfitPrice: WireDecimal.parseOrNull(j['takeProfitPrice']),
      notionalUsd: WireDecimal.parse(j['notionalUsd']),
      openedAt: DateTime.parse(j['openedAt'] as String),
    );
  }

  final String positionId;
  final String assetId;
  final String symbol;
  final String name;
  final bool long;
  final WireDecimal leverage;
  final WireDecimal marginUsd;

  /// Size-weighted average.
  final WireDecimal entryPrice;
  final WireDecimal markPrice;

  /// Venue-reported and server-owned: shown as sent, never estimated.
  final WireDecimal liquidationPrice;
  final WireDecimal unrealizedPnlUsd;

  /// On margin.
  final WireDecimal unrealizedPnlPct;

  /// Null = not set.
  final WireDecimal? stopLossPrice;
  final WireDecimal? takeProfitPrice;
  final WireDecimal notionalUsd;
  final DateTime openedAt;
}

bool _long(Object? direction) => switch (direction) {
  'LONG' => true,
  'SHORT' => false,
  final v => throw FormatException('Unknown direction', v),
};

/// One order (`Order`), kept to what Open orders shows.
class LiveOrder {
  const LiveOrder({
    required this.orderId,
    required this.state,
    required this.assetId,
    required this.buy,
    required this.orderType,
    required this.quantity,
    required this.filled,
    required this.leverage,
    required this.reduceOnly,
    this.limitPrice,
    this.stopLossPrice,
    this.takeProfitPrice,
  });

  factory LiveOrder.fromJson(Map<String, dynamic> j) {
    final status = j['status'] as Map<String, dynamic>;
    final request = j['request'] as Map<String, dynamic>;
    final exits = request['attachedExits'] as Map<String, dynamic>?;
    final result = status['result'] as Map<String, dynamic>?;
    var filled = Decimal.zero;
    for (final f in (result?['fills'] as List?) ?? const []) {
      filled += WireDecimal.parse((f as Map<String, dynamic>)['quantity'])
          .value;
    }
    return LiveOrder(
      orderId: status['orderId'] as String,
      state: status['state'] as String,
      assetId: request['assetId'] as String,
      buy: switch (request['side']) {
        'BUY' => true,
        'SELL' => false,
        final v => throw FormatException('Unknown side', v),
      },
      orderType: request['orderType'] as String,
      quantity: WireDecimal.parse(request['quantity']),
      filled: filled,
      limitPrice: WireDecimal.parseOrNull(request['limitPrice']),
      leverage: WireDecimal.parse(request['leverage']),
      reduceOnly: request['reduceOnly'] as bool? ?? false,
      stopLossPrice: WireDecimal.parseOrNull(exits?['stopLossPrice']),
      takeProfitPrice: WireDecimal.parseOrNull(exits?['takeProfitPrice']),
    );
  }

  final String orderId;

  /// Opaque upstream token (`PENDING`, `SUBMITTED`, ...), relayed unmapped.
  final String state;
  final String assetId;
  final bool buy;

  /// `MARKET`, `LIMIT` or `SCALE`.
  final String orderType;
  final WireDecimal quantity;

  /// Sum of the fills so far, in asset units, exactly.
  final Decimal filled;
  final WireDecimal? limitPrice;
  final WireDecimal leverage;
  final bool reduceOnly;
  final WireDecimal? stopLossPrice;
  final WireDecimal? takeProfitPrice;
}

/// One UTC day's P/L (`DailyPnlBucket`).
class DailyPnl {
  const DailyPnl(this.date, this.pnlUsd);

  final DateTime date;
  final WireDecimal pnlUsd;
}

/// The user's money: equity, positions and orders. Read only; every write
/// (close, exits, cancel, place) stays simulated in the demo. All routes
/// are staged in the client contract.
abstract interface class PortfolioRepository {
  /// `GET /v1/portfolio/summary`.
  Future<PortfolioSummary> summary();

  /// `GET /v1/positions`: every open position, unpaged.
  Future<List<LivePosition>> positions();

  /// `GET /v1/orders?status=`: one page, newest first; `status` is
  /// `open`, `closed` or `all`.
  Future<({List<LiveOrder> items, String? nextCursor})> orders({
    String status = 'open',
    String? cursor,
    int? limit,
  });

  /// `GET /v1/portfolio/pnl/daily`: every UTC day in the range, at most 92.
  Future<List<DailyPnl>> dailyPnl({
    required DateTime from,
    required DateTime to,
  });
}
