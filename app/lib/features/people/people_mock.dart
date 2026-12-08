import '../profile/trader_profile.dart';
import 'trader_roster.dart';

/// A trader on the People tab: who they are and their record.
class PeopleTrader {
  const PeopleTrader({
    required this.handle,
    required this.avatar,
    required this.color,
    required this.bio,
    required this.return90,
    required this.return30,
    required this.mostRight,
    required this.followers,
    required this.marketCapMillions,
    required this.change24,
  });

  final String handle;

  /// A photo, where they have one; otherwise their initial on [color].
  final String? avatar;
  final int color;
  final String bio;

  /// Signed percentages.
  final double return90;
  final double return30;

  /// Share of their settled calls that came true, in percent.
  final int mostRight;

  final int followers;

  /// Their market's cap, in millions of dollars (its price × 100M units).
  final double marketCapMillions;

  /// Their market's signed 24-hour change, in percent. Its price is in
  /// `MarketPrices`, with every other market's.
  final double change24;
}

/// What Top Traders ranks by.
enum PeopleSort { gainers, mostRight, marketCap }

/// The People tab's traders: everyone on the one roster
/// ([TraderRoster]) except private accounts, so they are the same traders
/// as Explore's trader markets. Layout from Figma new-pages 15:2
/// ("Showcase 1 · People — Vista style"). Simulated.
abstract final class PeopleMock {
  static const _dir = 'assets/figma';

  static const sorts = [
    ('Top gainers', PeopleSort.gainers),
    ('Most right', PeopleSort.mostRight),
    ('Market cap', PeopleSort.marketCap),
  ];

  /// The trader the For You spotlight leads with, over [spotlightArt].
  static const spotlight = 'Orion';
  static const spotlightArt = '$_dir/people_spotlight_art.png';

  /// Markets younger than this many days are rising rather than
  /// established.
  static const risingDays = 30;

  /// [t] as the People tab shows them: their curated record, or the one
  /// their profile works out.
  static PeopleTrader _from(RosterTrader t) {
    final r = t.record;
    final p = r == null ? TraderProfile.of(t.handle) : null;
    final return30 = r?.return30 ?? p!.return30;
    return PeopleTrader(
      handle: t.handle,
      avatar: t.avatar,
      color: t.color,
      bio: t.tag,
      return90: r?.return90 ?? return30 * 2.4,
      return30: return30,
      mostRight: r?.mostRight ?? p!.mostRight,
      followers: r?.followers ?? p!.followerCount,
      marketCapMillions: t.capM,
      change24: t.change24,
    );
  }

  static List<PeopleTrader> get _public => [
    for (final t in TraderRoster.all)
      if (!t.private) _from(t),
  ];

  /// The established names, ranked on For You.
  static List<PeopleTrader> get top => [
    for (final t in _public)
      if ((TraderRoster.of(t.handle)?.days ?? 0) >= risingDays) t,
  ];

  /// Newer names climbing fast, by their 30-day return.
  static List<PeopleTrader> get rising => [
    for (final t in _public)
      if ((TraderRoster.of(t.handle)?.days ?? 0) < risingDays) t,
  ]..sort((a, b) => b.return30.compareTo(a.return30));

  static List<PeopleTrader> get everyone => _public;

  /// The People trader called [handle], if they're one.
  static PeopleTrader? byHandle(String handle) =>
      everyone.where((t) => t.handle == handle).firstOrNull;

  /// Profile banners for People traders without their own.
  static const banners = {'Orion': '$_dir/profile_hero_orion.jpg'};

  /// [from] ranked by [sort], best first.
  static List<PeopleTrader> ranked(List<PeopleTrader> from, PeopleSort sort) {
    num key(PeopleTrader t) => switch (sort) {
      PeopleSort.gainers => t.change24,
      PeopleSort.mostRight => t.mostRight,
      PeopleSort.marketCap => t.marketCapMillions,
    };
    return [...from]..sort((a, b) => key(b).compareTo(key(a)));
  }
}
