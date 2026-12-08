import '../../api/wire_decimal.dart';
import '../people/traders_repository.dart';

/// The four kinds of notification, which are also the four preference
/// switches (`category` / `NotificationPrefs` in the staged contract).
enum NotificationCategory {
  calls('CALLS', 'calls'),
  technicals('TECHNICALS', 'technicals'),
  traders('TRADERS', 'traders'),
  flips('FLIPS', 'flips');

  const NotificationCategory(this.wire, this.pref);

  /// The `category` token.
  final String wire;

  /// The `NotificationPrefs` field, which Settings keys its switches by.
  final String pref;
}

/// One inbox row (`Notification`), kept to what the list shows.
class LiveNotification {
  const LiveNotification({
    required this.id,
    required this.category,
    required this.code,
    required this.occurredAt,
    this.pct,
    this.trader,
    this.symbol,
    this.callId,
    this.readAt,
  });

  factory LiveNotification.fromJson(Map<String, dynamic> j) {
    final source = j['source'] as Map<String, dynamic>;
    final params = j['params'] as Map<String, dynamic>? ?? const {};
    final asset = j['asset'] as Map<String, dynamic>?;
    return LiveNotification(
      id: j['id'] as String,
      category: NotificationCategory.values.firstWhere(
        (c) => c.wire == j['category'],
        orElse: () => throw FormatException('Unknown category', j['category']),
      ),
      code: j['code'] as String,
      pct: WireDecimal.parseOrNull(params['pct']),
      trader: source['trader'] == null
          ? null
          : TraderRef.fromJson(source['trader'] as Map<String, dynamic>),
      symbol: asset?['symbol'] as String?,
      callId: j['callId'] as String?,
      occurredAt: DateTime.parse(j['occurredAt'] as String),
      readAt: j['readAt'] == null
          ? null
          : DateTime.parse(j['readAt'] as String),
    );
  }

  final String id;
  final NotificationCategory category;

  /// A stable machine token from an open vocabulary.
  final String code;

  /// The event's signed percent, when it has one.
  final WireDecimal? pct;

  /// Who, when a followed trader is the source; null for Vista's own.
  final TraderRef? trader;
  final String? symbol;
  final String? callId;
  final DateTime occurredAt;

  /// Null = unread.
  final DateTime? readAt;
}

/// The inbox and its preferences. All routes are staged in the client
/// contract; push delivery (FCM) is separate and not handled here.
abstract interface class NotificationsRepository {
  /// `GET /v1/notifications`, newest first. [unreadCount] covers every
  /// category whatever [category] filters.
  Future<({List<LiveNotification> items, String? nextCursor, int unreadCount})>
  list({NotificationCategory? category, String? cursor, int? limit});

  /// `POST /v1/notifications/{id}/read` and `/read-all`. Idempotent.
  Future<void> markRead(String notificationId);
  Future<void> markAllRead();

  /// `GET` / `PATCH /v1/accounts/me/notification-prefs`, keyed by
  /// [NotificationCategory.pref]. A patch sends only what changes.
  Future<Map<String, bool>> prefs();
  Future<Map<String, bool>> updatePrefs(Map<String, bool> changes);
}
