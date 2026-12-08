import '../profile/profile_screen.dart' show ProfileScreen;
import '../calls/calls_store.dart';
import '../moderation/moderation.dart';
import '../portfolio/portfolio_mock.dart';
import '../profile/profile_mock.dart';
import '../profile/trader_profile.dart';
import 'people_mock.dart';
import 'trader_roster.dart';

/// Someone People search can find: a People trader with their market, or
/// someone without one (a private account, or a caller who only makes
/// calls), whose [note] says which.
class PersonResult {
  const PersonResult({
    required this.handle,
    required this.followers,
    this.trader,
    this.note,
  });

  final String handle;
  final int followers;

  /// Their People row figures; null without a market on People.
  final PeopleTrader? trader;

  /// "Private account", or a caller's record ("74% right").
  final String? note;
}

/// Search on the People tab: everyone whose profile the app can open,
/// found by handle.
abstract final class PeopleSearch {
  /// Everyone findable, most followed first: People traders, private
  /// accounts and callers. Never you (yours is Portfolio's), never anyone
  /// you've blocked.
  static List<PersonResult> everyone() {
    final people = {for (final t in PeopleMock.everyone) t.handle: t};
    final handles = <String>{
      ...people.keys,
      for (final t in TraderRoster.all) t.handle,
      ...privateProfiles.keys,
      for (final t in CallsStore.all.value) t.handle,
    }..removeWhere((h) => h == PortfolioMock.handle || Moderation.isBlocked(h));
    return [
      for (final h in handles)
        if (people[h] case final t?)
          PersonResult(handle: h, followers: t.followers, trader: t)
        else
          PersonResult(
            handle: h,
            followers: TraderProfile.of(h).followerCount,
            note:
                ProfileScreen.isPrivate(h) ||
                    (TraderRoster.of(h)?.private ?? false)
                ? 'Private account'
                : CallsStore.recordOf(h) ?? 'Calls only',
          ),
    ]..sort((a, b) => b.followers.compareTo(a.followers));
  }

  /// [query] against handles, ignoring case and a leading @: an exact
  /// handle first, then ones that start with it, then ones that contain
  /// it, each most followed first. Empty, everyone.
  static List<PersonResult> match(String query) {
    var q = query.trim().toLowerCase();
    if (q.startsWith('@')) q = q.substring(1);
    final all = everyone();
    if (q.isEmpty) return all;
    int rank(PersonResult r) {
      final h = r.handle.toLowerCase();
      if (h == q) return 0;
      if (h.startsWith(q)) return 1;
      return h.contains(q) ? 2 : 3;
    }

    final found = [
      for (final r in all)
        if (rank(r) < 3) r,
    ];
    // Stable: within a rank, most followed first as [everyone] has them.
    return [
      for (var k = 0; k < 3; k++)
        for (final r in found)
          if (rank(r) == k) r,
    ];
  }
}
