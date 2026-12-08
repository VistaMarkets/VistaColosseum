import '../../design_system/design_system.dart';
import '../home/mock_trade_idea.dart';
import '../trade/trade_mock.dart';

/// One person's call in the feed. A backed call carries the position
/// behind it in [call].
class Take {
  const Take({
    required this.handle,
    required this.side,
    required this.accuracy,
    required this.age,
    required this.ticker,
    required this.body,
    required this.likes,
    this.call,
    this.joined,
    this.idea,
    this.callId,
  });

  final String handle;
  final TradeSide side;

  /// Settled calls they got right, e.g. "82% right".
  final String accuracy;
  final String age;
  final String ticker;
  final String body;
  final int likes;

  /// Their position, when the take is backed.
  final CallerPost? call;

  /// People who joined from this take.
  final int? joined;

  /// The Home card for this call, when it has its own replay (entry,
  /// market events, fills). Calls without one get a card built from their
  /// entry (`HomeFeed.ideaOf`).
  final TradeIdea? idea;

  bool get backed => call != null;

  /// The Gateway's id for a real call (live mode); null for the demo's.
  final String? callId;

  /// Identifies the take: its call id when real, else (mock: no server id)
  /// who, what and when.
  String get id => callId ?? '$handle/$ticker/$age';
}
