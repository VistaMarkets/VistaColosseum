import '../../design_system/design_system.dart';

/// One trader in the demo: who they are and their market. Explore's trader
/// markets, the People tab, profiles and market prices all read the same
/// list, so a trader on one page is the same trader on every other.
class RosterTrader {
  const RosterTrader({
    required this.handle,
    required this.symbol,
    required this.color,
    required this.tag,
    required this.calls,
    required this.open,
    required this.holders,
    required this.newHolders,
    required this.days,
    required this.capM,
    required this.change24,
    required this.spark,
    this.avatar,
    this.record,
    this.private = false,
  });

  final String handle;

  /// Their market's ticker.
  final String symbol;

  /// A photo, where they have one; otherwise their initial on [color].
  final String? avatar;
  final int color;

  /// What they trade, in a few words (People rows, profile).
  final String tag;

  /// Settled calls and calls still open.
  final int calls;
  final int open;

  /// Who holds their market, how many joined this week, and how many days
  /// it has been open.
  final int holders;
  final int newHolders;
  final int days;

  /// Their market's cap in millions (price × 100M units) and its signed
  /// 24-hour change in percent.
  final double capM;
  final double change24;

  /// Explore's spark line for the market.
  final String spark;

  /// The People tab's curated record; null to derive it from their profile.
  final ({double return90, double return30, int mostRight, int followers})?
  record;

  /// A private account: a market on Explore, but not ranked on People.
  final bool private;

  /// The market's unit price: its cap over 100M units, e.g. "0.4120".
  String get price => (capM / 100).toStringAsFixed(4);
}

/// Every trader in the demo but you, biggest market first. Mock.
abstract final class TraderRoster {
  static const _dir = 'assets/figma';

  static const all = [
    RosterTrader(
      handle: 'Orion',
      symbol: 'ORION',
      avatar: '$_dir/people_orion.png',
      color: 0xFF3A3550,
      tag: 'Macro, higher conviction',
      calls: 312,
      open: 2,
      holders: 1840,
      newHolders: 64,
      days: 420,
      capM: 41.2,
      change24: 12.6,
      spark: VistaAssets.spark24UpA,
      record: (
        return90: 286.4,
        return30: 24.1,
        mostRight: 71,
        followers: 112000,
      ),
    ),
    RosterTrader(
      handle: '0xreal',
      symbol: 'REAL',
      color: 0xFF2B4A3F,
      tag: 'Fades crowded trades',
      calls: 240,
      open: 0,
      holders: 640,
      newHolders: 22,
      days: 300,
      capM: 38.2,
      change24: 1.1,
      spark: VistaAssets.spark24UpB,
    ),
    RosterTrader(
      handle: 'Zenith',
      symbol: 'ZENITH',
      avatar: '$_dir/people_zenith.png',
      color: 0xFF2B3D4A,
      tag: 'Funding and basis',
      calls: 288,
      open: 0,
      holders: 1460,
      newHolders: 12,
      days: 510,
      capM: 35.1,
      change24: -2.1,
      spark: VistaAssets.spark24Down,
      record: (return90: 118.7, return30: 9.8, mostRight: 77, followers: 64000),
    ),
    RosterTrader(
      handle: 'lunaq',
      symbol: 'LUNQ',
      color: 0xFF4A3B2B,
      tag: 'Scalps, tight stops',
      calls: 118,
      open: 1,
      holders: 388,
      newHolders: 4,
      days: 210,
      capM: 31.5,
      change24: -2.4,
      spark: VistaAssets.spark24Down,
    ),
    RosterTrader(
      handle: 'Kairo',
      symbol: 'KAIRO',
      avatar: '$_dir/people_kairo.png',
      color: 0xFF4A2B36,
      tag: 'Momentum on majors',
      calls: 205,
      open: 1,
      holders: 1210,
      newHolders: 38,
      days: 360,
      capM: 28.6,
      change24: 8.9,
      spark: VistaAssets.spark24UpB,
      record: (
        return90: 154.2,
        return30: 18.6,
        mostRight: 64,
        followers: 86000,
      ),
    ),
    RosterTrader(
      handle: 'deltaone',
      symbol: 'DELTA',
      color: 0xFF2B3D4A,
      tag: 'Delta-neutral, leans hard',
      calls: 402,
      open: 2,
      holders: 1180,
      newHolders: 31,
      days: 400,
      capM: 26.1,
      change24: 0.7,
      spark: VistaAssets.spark24UpB,
    ),
    RosterTrader(
      handle: 'Atlas',
      symbol: 'ATLAS',
      avatar: '$_dir/people_atlas.png',
      color: 0xFF2E3A33,
      tag: 'Swing trades, weekly',
      calls: 142,
      open: 1,
      holders: 1020,
      newHolders: 21,
      days: 300,
      capM: 22.4,
      change24: 4.4,
      spark: VistaAssets.spark24UpA,
      record: (return90: 76.3, return30: 7.2, mostRight: 69, followers: 48000),
    ),
    RosterTrader(
      handle: 'Nova',
      symbol: 'NOVA',
      avatar: '$_dir/people_nova.png',
      color: 0xFF44324A,
      tag: 'Fades the crowd',
      calls: 176,
      open: 1,
      holders: 930,
      newHolders: 47,
      days: 240,
      capM: 19.8,
      change24: 15.3,
      spark: VistaAssets.spark24UpA,
      record: (return90: 93.1, return30: 12.4, mostRight: 58, followers: 51000),
    ),
    RosterTrader(
      handle: 'kestrel',
      symbol: 'KSTRL',
      color: 0xFF333333,
      tag: 'Higher timeframes',
      calls: 87,
      open: 0,
      holders: 132,
      newHolders: 2,
      days: 90,
      capM: 19.8,
      change24: -3.1,
      spark: VistaAssets.spark24Down,
    ),
    RosterTrader(
      handle: 'kilo.sol',
      symbol: 'KILO',
      color: 0xFF4A2B36,
      tag: 'SOL and unlocks',
      calls: 54,
      open: 1,
      holders: 96,
      newHolders: 14,
      days: 24,
      capM: 17.2,
      change24: 2.2,
      spark: VistaAssets.spark24UpA,
    ),
    RosterTrader(
      handle: 'nara',
      symbol: 'NARA',
      color: 0xFF33363D,
      // Public with her market (owner, 2026-12-01): an account is private
      // or has a market, never both.
      tag: 'Swing trades on the majors',
      calls: 31,
      open: 0,
      holders: 58,
      newHolders: 11,
      days: 19,
      capM: 14.1,
      change24: -0.9,
      spark: VistaAssets.spark24Down,
    ),
    RosterTrader(
      handle: 'Vexa',
      symbol: 'VEXA',
      avatar: '$_dir/people_renatafx.png',
      color: 0xFF44324A,
      tag: 'Short-biased',
      calls: 14,
      open: 2,
      holders: 73,
      newHolders: 52,
      days: 6,
      capM: 8.8,
      change24: 11.2,
      spark: VistaAssets.spark24UpA,
      record: (return90: 36.2, return30: 31.0, mostRight: 57, followers: 1400),
    ),
    RosterTrader(
      handle: 'Lyra',
      symbol: 'LYRA',
      avatar: '$_dir/people_lyra.png',
      color: 0xFF2B3F4A,
      tag: 'Breakouts on SOL',
      calls: 48,
      open: 2,
      holders: 310,
      newHolders: 74,
      days: 21,
      capM: 6.7,
      change24: 21.8,
      spark: VistaAssets.spark24UpA,
      record: (return90: 51.0, return30: 42.1, mostRight: 62, followers: 2300),
    ),
    RosterTrader(
      handle: 'pip.eth',
      symbol: 'PIP',
      color: 0xFF2B3F4A,
      tag: 'New, process first',
      calls: 9,
      open: 1,
      holders: 41,
      newHolders: 41,
      days: 3,
      capM: 6.2,
      change24: 18.4,
      spark: VistaAssets.spark24UpB,
    ),
    RosterTrader(
      handle: 'Mako',
      symbol: 'MAKO',
      avatar: '$_dir/people_mako.png',
      color: 0xFF4A3B2B,
      tag: 'Scalps the open',
      calls: 39,
      open: 1,
      holders: 260,
      newHolders: 58,
      days: 17,
      capM: 5.4,
      change24: 17.2,
      spark: VistaAssets.spark24UpB,
      record: (return90: 44.6, return30: 38.3, mostRight: 60, followers: 2000),
    ),
    RosterTrader(
      handle: 'orca.sol',
      symbol: 'ORCA',
      color: 0xFF2E3A33,
      tag: 'SOL beta, patient',
      calls: 6,
      open: 0,
      holders: 29,
      newHolders: 29,
      days: 11,
      capM: 4.7,
      change24: 7.6,
      spark: VistaAssets.spark24UpA,
    ),
  ];

  /// The trader called [handle], if they're on the roster.
  static RosterTrader? of(String handle) =>
      all.where((t) => t.handle == handle).firstOrNull;
}
