import 'markets_mock.dart';

/// The Explore Traders board's figures: what each chip ranks by over each
/// time window. The mock's own figures are the 7d ones (and the all-time
/// cap); other windows are derived. Mock.
abstract final class Leaderboard {
  /// Time windows; 7d (index 1) is the default.
  static const windows = ['24h', '7d', '30d', 'All'];

  /// A steady 0.6–1.4 per trader and window, so other windows reorder the
  /// board without random churn.
  static double _jitter(String id, int window) {
    var h = 0;
    for (final c in '$window/$id'.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    h = ((h ^ (h >> 13)) * 0x5bd1e995) & 0x7fffffff;
    h ^= h >> 15;
    return 0.6 + (h % 1000) / 1000 * 0.8;
  }

  /// What [metric] (a `MarketsMock.traderSorts` chip) is for [m] over
  /// [window]: the figure shown and ranked by. Null when unknown.
  static double? value(MarketItem m, String metric, int window) {
    final c = MarketsMock.traderCards[m.id];
    final j = _jitter(m.id, window);
    switch (metric) {
      // Newest first: fewer days open ranks higher.
      case 'Brand new':
        return c == null ? null : -c.days.toDouble();
      case 'Up and coming':
        if (c == null) return null;
        return switch (window) {
          0 => (c.newHolders / 7 * j).roundToDouble(),
          1 => c.newHolders.toDouble(),
          // Every market here is under 30 days old.
          _ => c.holders.toDouble(),
        };
      // Most held now; holders have no window.
      case 'Holders':
        return c?.holders.toDouble();
      // The market's price change over the window.
      case 'Gainers':
        const scale = [0.25, 1.0, 2.5, 6.0];
        return m.changePct * scale[window] * (window == 1 ? 1 : j);
      default:
        return m.sortValues[metric];
    }
  }
}
