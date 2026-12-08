import '../../api/wire_decimal.dart';
import '../people/traders_repository.dart';

/// Who wrote a call (`CallAuthor` in the staged client contract): a user,
/// or the house (`VISTA_MARKETS`), which has no profile and can't be
/// followed.
class CallAuthor {
  const CallAuthor({
    required this.handle,
    required this.isHouse,
    required this.isFollowedByMe,
    this.traderId,
  });

  factory CallAuthor.fromJson(Map<String, dynamic> j) => CallAuthor(
    traderId: j['traderId'] as String?,
    isHouse: switch (j['kind']) {
      'TRADER' => false,
      'VISTA_MARKETS' => true,
      final v => throw FormatException('Unknown author kind', v),
    },
    handle: j['handle'] as String,
    isFollowedByMe: j['isFollowedByMe'] as bool,
  );

  /// Null for the house.
  final String? traderId;
  final bool isHouse;
  final String handle;
  final bool isFollowedByMe;

  /// The author as a person to open and follow; null for the house.
  TraderRef? get ref => traderId == null
      ? null
      : TraderRef(
          traderId: traderId!,
          handle: handle,
          isFollowedByMe: isFollowedByMe,
        );
}

/// One published call (`Call`).
class LiveCall {
  const LiveCall({
    required this.id,
    required this.author,
    required this.assetId,
    required this.symbol,
    required this.assetName,
    required this.long,
    required this.thesis,
    required this.entryPrice,
    required this.markPrice,
    required this.performancePct,
    required this.createdAt,
    required this.likeCount,
    required this.likedByMe,
    required this.tradedCount,
    required this.participantCount,
    required this.openParticipantCount,
    required this.shareUrl,
    this.closedAt,
  });

  factory LiveCall.fromJson(Map<String, dynamic> j) {
    final asset = j['asset'] as Map<String, dynamic>;
    return LiveCall(
      id: j['id'] as String,
      author: CallAuthor.fromJson(j['author'] as Map<String, dynamic>),
      assetId: asset['assetId'] as String,
      symbol: asset['symbol'] as String,
      assetName: asset['name'] as String,
      long: switch (j['direction']) {
        'LONG' => true,
        'SHORT' => false,
        final v => throw FormatException('Unknown direction', v),
      },
      thesis: j['thesis'] as String,
      entryPrice: WireDecimal.parse(j['entryPrice']),
      markPrice: WireDecimal.parse(j['markPrice']),
      performancePct: WireDecimal.parse(j['performanceSincePostedPct']),
      createdAt: DateTime.parse(j['createdAt'] as String),
      closedAt: j['closedAt'] == null
          ? null
          : DateTime.parse(j['closedAt'] as String),
      likeCount: j['likeCount'] as int,
      likedByMe: j['likedByMe'] as bool,
      tradedCount: j['tradedCount'] as int,
      participantCount: j['participantCount'] as int,
      openParticipantCount: j['openParticipantCount'] as int,
      shareUrl: j['shareUrl'] as String,
    );
  }

  final String id;
  final CallAuthor author;
  final String assetId;
  final String symbol;
  final String assetName;
  final bool long;
  final String thesis;

  /// Stamped from the mark at publish; never changes.
  final WireDecimal entryPrice;
  final WireDecimal markPrice;

  /// Signed; frozen once the call closes.
  final WireDecimal performancePct;
  final DateTime createdAt;
  final DateTime? closedAt;

  /// Includes the viewer's own like when [likedByMe].
  final int likeCount;
  final bool likedByMe;
  final int tradedCount;

  /// Distinct traders who took it; never goes down.
  final int participantCount;

  /// Of those, still in.
  final int openParticipantCount;
  final String shareUrl;
}

/// A page of calls; [nextCursor] is null on the last page.
typedef CallsPage = ({List<LiveCall> items, String? nextCursor});

/// The two Home feeds.
enum FeedType {
  forYou('for-you'),
  following('following');

  const FeedType(this.wire);

  final String wire;
}

/// Calls: the feeds, a call and its likes, and the link from an order to
/// the call it was taken from. All routes are staged in the client
/// contract.
abstract interface class CallsRepository {
  /// `GET /v1/feed?type=`. For You is ranked by the server and is the only
  /// place house calls appear; Following is newest first.
  Future<CallsPage> feed(FeedType type, {String? cursor, int? limit});

  /// `GET /v1/assets/{assetId}/calls` and `/v1/traders/{traderId}/calls`;
  /// [status] is `open`, `closed` or `all`.
  Future<CallsPage> assetCalls(String assetId, {String status = 'open'});
  Future<CallsPage> traderCalls(String traderId, {String status = 'all'});

  /// `PUT` / `DELETE /v1/calls/{callId}/like`. Idempotent.
  Future<void> like(String callId);
  Future<void> unlike(String callId);

  /// `POST /v1/calls/{callId}/participation`: after an order placed from
  /// the call exists. Retry with the same [idempotencyKey].
  Future<void> participate(
    String callId,
    String orderId, {
    required String idempotencyKey,
  });
}
