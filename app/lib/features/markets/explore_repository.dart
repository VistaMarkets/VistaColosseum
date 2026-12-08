import '../../api/wire_decimal.dart';
import '../people/traders_repository.dart';

/// One asset on an Explore rail (`ExploreCard` in the staged client
/// contract), kept to what the rails show. The rail-specific figures are
/// null on the rails that don't carry them.
class ExploreCard {
  const ExploreCard({
    required this.assetId,
    required this.symbol,
    required this.markPrice,
    required this.sparkline,
    this.change24hPct,
    this.callCount,
    this.followsInCount,
    this.followsLong,
    this.longSharePct,
  });

  factory ExploreCard.fromJson(Map<String, dynamic> j) {
    final asset = j['asset'] as Map<String, dynamic>;
    return ExploreCard(
      assetId: asset['assetId'] as String,
      symbol: asset['symbol'] as String,
      markPrice: WireDecimal.parse(j['markPrice']),
      change24hPct: WireDecimal.parseOrNull(j['change24hPct']),
      sparkline: [for (final p in j['sparkline'] as List) WireDecimal.parse(p)],
      callCount: j['callCount'] as int?,
      followsInCount: j['followsInCount'] as int?,
      followsLong: switch (j['followsDirection']) {
        'LONG' => true,
        'SHORT' => false,
        _ => null,
      },
      longSharePct: WireDecimal.parseOrNull(j['longSharePct']),
    );
  }

  final String assetId;
  final String symbol;
  final WireDecimal markPrice;
  final WireDecimal? change24hPct;
  final List<WireDecimal> sparkline;

  /// Most called: calls in the window.
  final int? callCount;

  /// Followed markets: how many people you follow are in, and which way
  /// most of them are.
  final int? followsInCount;
  final bool? followsLong;

  /// One-sided: the long share, 0–100.
  final WireDecimal? longSharePct;
}

/// The four rails in one read (`ExploreResponse`).
class ExploreRails {
  const ExploreRails({
    required this.mostCalled,
    required this.followedMarkets,
    required this.positioning,
    required this.movers,
    required this.moversWindow,
  });

  factory ExploreRails.fromJson(Map<String, dynamic> j) {
    List<ExploreCard> rail(String k) => [
      for (final c in (j[k] as Map<String, dynamic>)['items'] as List)
        ExploreCard.fromJson(c as Map<String, dynamic>),
    ];
    return ExploreRails(
      mostCalled: rail('mostCalled'),
      followedMarkets: rail('followedMarkets'),
      positioning: rail('positioning'),
      movers: rail('movers'),
      moversWindow: (j['movers'] as Map<String, dynamic>)['window'] as String,
    );
  }

  final List<ExploreCard> mostCalled;
  final List<ExploreCard> followedMarkets;
  final List<ExploreCard> positioning;
  final List<ExploreCard> movers;

  /// `30m`, `1h` or `24h`.
  final String moversWindow;
}

/// One ranked trader (`LeaderboardRow`).
class LeaderboardRow {
  const LeaderboardRow({
    required this.rank,
    required this.trader,
    required this.returnPct,
    required this.callCount,
    this.rankDelta,
  });

  factory LeaderboardRow.fromJson(Map<String, dynamic> j) => LeaderboardRow(
    rank: j['rank'] as int,
    trader: TraderRef.fromJson(j['trader'] as Map<String, dynamic>),
    returnPct: WireDecimal.parse(j['returnPct']),
    callCount: j['callCount'] as int,
    rankDelta: j['rankDelta'] as int?,
  );

  final int rank;
  final TraderRef trader;
  final WireDecimal returnPct;
  final int callCount;

  /// Places moved since the last period; null when new.
  final int? rankDelta;
}

/// A page of the leaderboard (`LeaderboardPage`); [me] is null when the
/// viewer is private or unranked.
class Leaderboard {
  const Leaderboard({
    required this.total,
    required this.rows,
    required this.nextCursor,
    this.me,
  });

  factory Leaderboard.fromJson(Map<String, dynamic> j) => Leaderboard(
    total: j['total'] as int,
    rows: [
      for (final r in j['items'] as List)
        LeaderboardRow.fromJson(r as Map<String, dynamic>),
    ],
    nextCursor: j['nextCursor'] as String?,
    me: j['me'] == null
        ? null
        : LeaderboardRow.fromJson(j['me'] as Map<String, dynamic>),
  );

  final int total;
  final List<LeaderboardRow> rows;
  final String? nextCursor;
  final LeaderboardRow? me;
}

/// One "what people are doing" row (`ActivityItem`): one person, or
/// several doing the same thing ([count] > 1, up to three [actors]).
class ActivityItem {
  const ActivityItem({
    required this.id,
    required this.actors,
    required this.count,
    required this.opened,
    required this.long,
    required this.symbol,
    required this.occurredAt,
    this.returnPct,
    this.note,
    this.callId,
  });

  factory ActivityItem.fromJson(Map<String, dynamic> j) {
    final aggregate = switch (j['type']) {
      'INDIVIDUAL' => false,
      'AGGREGATE' => true,
      final v => throw FormatException('Unknown activity type', v),
    };
    return ActivityItem(
      id: j['id'] as String,
      actors: aggregate
          ? [
              for (final a in j['actors'] as List)
                TraderRef.fromJson(a as Map<String, dynamic>),
            ]
          : [TraderRef.fromJson(j['actor'] as Map<String, dynamic>)],
      count: aggregate ? j['count'] as int : 1,
      opened: j['kind'] == 'OPENED',
      long: j['direction'] == 'LONG',
      symbol: (j['asset'] as Map<String, dynamic>)['symbol'] as String,
      occurredAt: DateTime.parse(j['occurredAt'] as String),
      returnPct: aggregate ? null : WireDecimal.parseOrNull(j['returnPct']),
      note: aggregate ? null : j['note'] as String?,
      callId: aggregate ? null : j['callId'] as String?,
    );
  }

  final String id;
  final List<TraderRef> actors;
  final int count;

  /// Opened a position, or closed one.
  final bool opened;
  final bool long;
  final String symbol;
  final DateTime occurredAt;

  /// Signed; on a single close.
  final WireDecimal? returnPct;

  /// The call's thesis when the position was taken from one.
  final String? note;
  final String? callId;
}

/// Where traders stand on one asset (`ConsensusRow`).
class ConsensusRow {
  const ConsensusRow(this.symbol, this.longSharePct, this.traderCount);

  factory ConsensusRow.fromJson(Map<String, dynamic> j) => ConsensusRow(
    (j['asset'] as Map<String, dynamic>)['symbol'] as String,
    WireDecimal.parse(j['longSharePct']),
    j['traderCount'] as int,
  );

  final String symbol;
  final WireDecimal longSharePct;
  final int traderCount;
}

/// Explore's rails and the social reads (`/v1/explore`, `/v1/social/*`).
/// The rails read is staged in the client contract. The three social reads
/// (leaderboard, activity, consensus) are Deferred in the contract, and no
/// screen calls them.
abstract interface class ExploreRepository {
  /// `GET /v1/explore`: all four rails, up to ten cards each.
  Future<ExploreRails> rails();

  /// `GET /v1/social/leaderboard`. [period] `7d`, `30d` or `all`; [scope]
  /// `global` or `following`.
  Future<Leaderboard> leaderboard({
    String period = '7d',
    String scope = 'global',
    String? cursor,
  });

  /// `GET /v1/social/activity`.
  Future<({List<ActivityItem> items, String? nextCursor})> activity({
    required String scope,
    String? cursor,
  });

  /// `GET /v1/social/consensus`: trailing 7 days.
  Future<List<ConsensusRow>> consensus({required String scope});
}
