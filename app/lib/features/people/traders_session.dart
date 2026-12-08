import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../api/repositories.dart';
import '../account/account_session.dart';
import '../../charting/charting.dart';
import 'follow_mock.dart';
import 'traders_repository.dart';

/// Live mode's follow graph (`API_STAGED=traders`): the signed-in user's
/// followers and following, their own counts, and follows sent to the
/// Gateway.
///
/// The demo's follow set (`Scenario.followed`) is left alone: it ranks the
/// demo's calls on Home, and no demo trader can exist on the Gateway (see
/// [isGatewayHandle]). Real people live here; demo traders stay demo.
abstract final class TradersSession {
  static final followers = ValueNotifier<List<TraderRef>>(const []);
  static final following = ValueNotifier<List<TraderRef>>(const []);

  /// The user's own profile, for their counts; null without a handle (a
  /// new account) or until it loads.
  static final me = ValueNotifier<TraderProfile?>(null);

  /// Why the last load or follow failed, or null.
  static final problem = ValueNotifier<Object?>(null);

  /// The most people each list loads: one page, at the largest `limit` the
  /// staged contract allows. Nothing reads the next page yet, so a longer
  /// list stops here while its count label shows the profile's total
  /// ([followerLabel], [followingLabel]).
  static const pageSize = 50;

  static bool get live => Repositories.tradersLive;

  /// The follower and following counts the Wallet chips, Settings and the
  /// follow lists show: the user's own profile's in live mode (the loaded
  /// list's length until it arrives), the demo's otherwise.
  static String get followerLabel => !live
      ? FollowMock.followerCount
      : _count(me.value?.followerCount, followers.value.length);
  static String get followingLabel => !live
      ? FollowMock.followingCount
      : _count(me.value?.followingCount, following.value.length);

  static String _count(int? total, int loaded) =>
      groupDigits((total ?? loaded).toDouble(), 0);

  /// Everything the counts and lists depend on, for rebuilding.
  static Listenable get changes => Listenable.merge([followers, following, me]);

  static Future<void> start() async {
    if (!live) return;
    AccountSession.account.addListener(_loadMe);
    await Future.wait([refresh(), _loadMe()]);
  }

  /// Reloads both lists. A failure keeps what was there.
  static Future<void> refresh() async {
    final repo = Repositories.traders;
    try {
      final (f1, f2) = await (
        repo.myFollowers(limit: pageSize),
        repo.myFollowing(limit: pageSize),
      ).wait;
      followers.value = f1.items;
      following.value = f2.items;
      problem.value = null;
    } on ParallelWaitError catch (e) {
      final (a, b) = e.errors as (AsyncError?, AsyncError?);
      _failed((a ?? b)?.error ?? e);
    } catch (e) {
      _failed(e);
    }
  }

  static Future<void> _loadMe() async {
    final handle = AccountSession.account.value?.handle;
    if (handle == null || !isGatewayHandle(handle)) return;
    try {
      me.value = await Repositories.traders.byHandle(handle);
    } catch (e) {
      _failed(e);
    }
  }

  static void _failed(Object e) {
    problem.value = e;
    debugPrint('TradersSession: $e');
  }

  /// Whether the user follows [t]: what the lists last said, or what a tap
  /// set since.
  static bool follows(TraderRef t) {
    for (final list in [following.value, followers.value]) {
      for (final f in list) {
        if (f.traderId == t.traderId) return f.isFollowedByMe;
      }
    }
    return t.isFollowedByMe;
  }

  /// Follows or unfollows [t]. The lists change at once (an unfollowed row
  /// stays, reading Follow, as on X); a failed send puts them back.
  /// Returns whether the user now follows them.
  static bool toggleFollow(TraderRef t) {
    final on = !follows(t);
    final beforeFollowers = followers.value;
    final beforeFollowing = following.value;
    _set(t, on);
    final repo = Repositories.traders;
    (on ? repo.follow(t.traderId) : repo.unfollow(t.traderId)).catchError((
      Object e,
    ) {
      followers.value = beforeFollowers;
      following.value = beforeFollowing;
      _failed(e);
    });
    return on;
  }

  static void _set(TraderRef t, bool on) {
    List<TraderRef> flip(List<TraderRef> list) => [
      for (final f in list) f.traderId == t.traderId ? f.followed(on) : f,
    ];
    followers.value = flip(followers.value);
    final listed = following.value.any((f) => f.traderId == t.traderId);
    following.value = listed || !on
        ? flip(following.value)
        : [...following.value, t.followed(true)];
  }

  @visibleForTesting
  static void reset() {
    AccountSession.account.removeListener(_loadMe);
    followers.value = const [];
    following.value = const [];
    me.value = null;
    problem.value = null;
  }
}
