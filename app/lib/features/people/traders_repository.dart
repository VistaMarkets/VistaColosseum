import '../../api/wire_decimal.dart';

/// Another user, as lists name them (`TraderRef` in the staged client
/// contract). [handle] is untrusted display text.
class TraderRef {
  const TraderRef({
    required this.traderId,
    required this.handle,
    required this.isFollowedByMe,
    this.avatarUrl,
  });

  factory TraderRef.fromJson(Map<String, dynamic> j) => TraderRef(
    traderId: j['traderId'] as String,
    handle: j['handle'] as String,
    avatarUrl: j['avatarUrl'] as String?,
    isFollowedByMe: j['isFollowedByMe'] as bool,
  );

  final String traderId;
  final String handle;
  final String? avatarUrl;
  final bool isFollowedByMe;

  TraderRef followed(bool on) => TraderRef(
    traderId: traderId,
    handle: handle,
    avatarUrl: avatarUrl,
    isFollowedByMe: on,
  );
}

/// The periods a record is kept for.
enum StatsPeriod {
  week('7d', '7D'),
  month('30d', '30D'),
  all('all', 'All');

  const StatsPeriod(this.wire, this.label);

  final String wire;
  final String label;
}

/// A trader's record over a period (`TraderStats`).
class TraderStats {
  const TraderStats({
    required this.period,
    required this.winRatePct,
    required this.avgReturnPct,
    required this.callCount,
    required this.avgHoldSeconds,
  });

  factory TraderStats.fromJson(Map<String, dynamic> j) => TraderStats(
    period: StatsPeriod.values.firstWhere(
      (p) => p.wire == j['period'],
      orElse: () => throw FormatException('Unknown period', j['period']),
    ),
    winRatePct: WireDecimal.parse(j['winRatePct']),
    avgReturnPct: WireDecimal.parse(j['avgReturnPct']),
    callCount: j['callCount'] as int,
    avgHoldSeconds: j['avgHoldSeconds'] as int,
  );

  final StatsPeriod period;
  final WireDecimal winRatePct;

  /// Signed.
  final WireDecimal avgReturnPct;
  final int callCount;
  final int avgHoldSeconds;
}

/// A public profile (`TraderProfile`); [stats] are all-time.
class TraderProfile {
  const TraderProfile({
    required this.ref,
    required this.bio,
    required this.followerCount,
    required this.followingCount,
    required this.stats,
  });

  factory TraderProfile.fromJson(Map<String, dynamic> j) => TraderProfile(
    ref: TraderRef.fromJson(j),
    bio: j['bio'] as String,
    followerCount: j['followerCount'] as int,
    followingCount: j['followingCount'] as int,
    stats: TraderStats.fromJson(j['stats'] as Map<String, dynamic>),
  );

  final TraderRef ref;
  final String bio;
  final int followerCount;
  final int followingCount;
  final TraderStats stats;
}

/// A trader suggested to follow (`PeopleToKnowItem`): who, why, and their
/// signed 7-day return.
class PersonToKnow {
  const PersonToKnow({
    required this.trader,
    required this.reasonCode,
    required this.reasonParams,
    required this.returnPct,
  });

  factory PersonToKnow.fromJson(Map<String, dynamic> j) {
    final reason = j['reason'] as Map<String, dynamic>;
    return PersonToKnow(
      trader: TraderRef.fromJson(j['trader'] as Map<String, dynamic>),
      reasonCode: reason['code'] as String,
      reasonParams: (reason['params'] as Map?)?.cast<String, dynamic>() ?? {},
      returnPct: WireDecimal.parse(j['returnPct']),
    );
  }

  final TraderRef trader;

  /// An open vocabulary (`MUTUAL_FOLLOWS`, `SHARED_ASSETS`, …); the app
  /// words the ones it knows and leaves the rest unsaid.
  final String reasonCode;
  final Map<String, dynamic> reasonParams;
  final WireDecimal returnPct;

  /// The reason in words, or null for a code this app doesn't know.
  String? get reason => switch (reasonCode) {
    'MUTUAL_FOLLOWS' => switch (reasonParams['count']) {
      final int n when n == 1 => 'Followed by 1 person you follow',
      final int n => 'Followed by $n people you follow',
      _ => null,
    },
    'SHARED_ASSETS' => switch (reasonParams['symbols']) {
      final List s when s.isNotEmpty => 'Trades ${_and(s.cast<String>())}',
      _ => null,
    },
    _ => null,
  };

  static String _and(List<String> s) => s.length == 1
      ? s.first
      : '${s.sublist(0, s.length - 1).join(', ')} and ${s.last}';
}

/// A page of people; [nextCursor] is null on the last page.
typedef TradersPage = ({List<TraderRef> items, String? nextCursor});

/// Other users and the follow graph. Every route is staged in the client
/// contract. Handles there are 3–20 letters, digits or underscores, so the
/// demo's dotted handles (`maya.eth`) can never be the Gateway's.
abstract interface class TradersRepository {
  /// `GET /v1/traders?handle=`: deep-link lookup. Unknown → 404.
  Future<TraderProfile> byHandle(String handle);

  /// `GET /v1/traders/{traderId}`.
  Future<TraderProfile> profile(String traderId);

  /// `GET /v1/traders/{traderId}/stats?period=`.
  Future<TraderStats> stats(String traderId, StatsPeriod period);

  /// `PUT` / `DELETE /v1/traders/{traderId}/follow`. Idempotent.
  Future<void> follow(String traderId);
  Future<void> unfollow(String traderId);

  /// `GET /v1/accounts/me/followers` and `/following`, a page at a time.
  Future<TradersPage> myFollowers({String? cursor, int? limit});
  Future<TradersPage> myFollowing({String? cursor, int? limit});

  /// `GET /v1/social/suggestions`: up to 20 traders to follow, best fit
  /// first (onboarding's "Build your feed").
  Future<List<PersonToKnow>> peopleToKnow();
}

/// The contract's handle rule; anything else is never looked up.
bool isGatewayHandle(String handle) =>
    RegExp(r'^[A-Za-z0-9_]{3,20}$').hasMatch(handle);
