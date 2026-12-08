import 'package:flutter/foundation.dart';

import '../../api/repositories.dart';
import '../../scenario/scenario.dart';
import 'mock_trade_idea.dart';

/// Calls the viewer has liked, shared by every card showing the same call.
/// The set lives in [Scenario]: the demo sends nothing and likes reset on
/// restart or Reset demo.
abstract final class LikesState {
  static ValueNotifier<Set<String>> get liked => Scenario.liked;

  /// A real call by its id; a demo card by who and what.
  static String _key(TradeIdea i) =>
      i.callId ?? '${i.callerHandle}/${i.ticker}';

  static bool isLiked(TradeIdea i) => liked.value.contains(_key(i));

  /// Likes or unlikes [i]; returns whether it is now liked. A real call's
  /// like is sent too, and undone if the send fails.
  static bool toggle(TradeIdea i) {
    final k = _key(i);
    final on = !liked.value.contains(k);
    _set(k, on);
    final id = i.callId;
    if (id != null && Repositories.callsLive) {
      final repo = Repositories.calls;
      (on ? repo.like(id) : repo.unlike(id)).catchError((Object e) {
        debugPrint('LikesState: like $id failed: $e');
        _set(k, !on);
      });
    }
    return on;
  }

  static void _set(String k, bool on) => liked.value = on
      ? Set.unmodifiable({...liked.value, k})
      : Set.unmodifiable(liked.value.where((e) => e != k));

  /// Marks real calls the viewer has already liked, by id.
  static void seed(Iterable<String> callIds) =>
      liked.value = Set.unmodifiable({...liked.value, ...callIds});

  /// The count with the viewer's like: "980" → "981"; rounded counts
  /// ("4.4k") don't move for one like.
  static String count(TradeIdea i) {
    final n = int.tryParse(i.likes);
    return n != null && isLiked(i) ? '${n + 1}' : i.likes;
  }
}
