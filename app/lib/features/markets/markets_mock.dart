import '../../design_system/design_system.dart';
import '../live/market_prices.dart';
import '../market/market_mock.dart';
import '../market/trader_market_mock.dart';
import '../people/trader_roster.dart';

/// One market in the Markets lists (an asset perp or a trader market).
class MarketItem {
  const MarketItem({
    required this.id,
    required this.name,
    required this.rowIcon,
    required this.railIcon,
    required this.subline,
    required this.price,
    required this.changePct,
    required this.third,
    required this.sortValues,
    required this.spark,
    required this.footLeft,
    required this.footRight,
    this.badge,
    this.line,
    this.lineFrom = 0,
    this.lineTo = 1,
    this.catalogName,
  });

  /// A market the Gateway lists that the app has no design for: its catalog
  /// [name] and the placeholder coin, and no figure of any kind. The other
  /// fields are empty or zero, and no live row shows them: it shows the
  /// quote's price and 24h change, or says it has none.
  factory MarketItem.listed({required String id, required String name}) =>
      MarketItem(
        id: id,
        name: id,
        catalogName: name,
        rowIcon: VistaAssets.coinPlaceholder,
        railIcon: VistaAssets.coinPlaceholder,
        subline: '',
        price: '',
        changePct: 0,
        third: '',
        sortValues: const {},
        spark: '',
        footLeft: '',
        footRight: '',
      );

  /// This market with live figures in place of the given fields; a null
  /// argument keeps the current value.
  MarketItem copyWith({
    String? badge,
    String? subline,
    double? changePct,
    String? third,
    Map<String, double>? sortValues,
    String? footLeft,
    String? footRight,
    List<double>? line,
    double? lineFrom,
    double? lineTo,
    String? catalogName,
  }) => MarketItem(
    id: id,
    name: name,
    catalogName: catalogName ?? this.catalogName,
    rowIcon: rowIcon,
    railIcon: railIcon,
    badge: badge ?? this.badge,
    subline: subline ?? this.subline,
    price: price,
    changePct: changePct ?? this.changePct,
    third: third ?? this.third,
    sortValues: sortValues ?? this.sortValues,
    spark: spark,
    footLeft: footLeft ?? this.footLeft,
    footRight: footRight ?? this.footRight,
    line: line ?? this.line,
    lineFrom: lineFrom ?? this.lineFrom,
    lineTo: lineTo ?? this.lineTo,
  );

  final String id;
  final String name;

  /// The Gateway catalog's name for the asset ("Solana"). Set on live
  /// Explore's rows (`LiveAssets.rows`); null elsewhere, in the demo too.
  final String? catalogName;

  /// The asset's full name: the catalog's, else the demo's, else its ticker.
  String get fullName => catalogName ?? MarketsMock.assetNames[id] ?? name;

  final String rowIcon;
  final String railIcon;
  final String? badge;
  final String subline;
  final String price;
  final double changePct;

  /// Last row column: funding (assets) or market cap (traders).
  final String third;

  /// Values each sort chip orders by (descending), keyed by chip label.
  final Map<String, double> sortValues;

  /// Favourite-card spark and footnotes.
  final String spark;
  final String footLeft;
  final String footRight;

  /// Real closes for the line (live mode); null draws the demo's simulated
  /// history.
  final List<double>? line;

  /// Where [line] starts and ends across its period, from 0 (the period's
  /// start) to 1 (now). A line from an hour of a day's data covers only the
  /// last twenty-fourth of the chart, rather than being stretched across it.
  /// The demo's simulated history spans the whole period.
  final double lineFrom;
  final double lineTo;
}

/// Mock content from Figma 185:110 (Assets) and 222:110 (Traders).
/// Simulated; not market data.
abstract final class MarketsMock {
  /// Full names under the tickers on the asset cards.
  static const assetNames = {
    'BTC': 'Bitcoin',
    'ETH': 'Ethereum',
    'SOL': 'Solana',
    'ARB': 'Arbitrum',
    'AVAX': 'Avalanche',
  };

  /// Ticker, holders and avatar colour for the trader market cards (Figma
  /// 546:300), plus holders gained this week and how many days the market
  /// has been open (for the Leaderboard's Up and coming).
  /// maya.eth's ticker matches the one picked in Make a market.
  static final traderCards =
      <
        String,
        ({String symbol, int holders, int avatar, int newHolders, int days})
      >{
        'maya.eth': (
          symbol: 'MAYA',
          holders: 214,
          avatar: 0xFF3A3550,
          newHolders: 18,
          days: 140,
        ),
        for (final t in TraderRoster.all)
          t.handle: (
            symbol: t.symbol,
            holders: t.holders,
            avatar: t.color,
            newHolders: t.newHolders,
            days: t.days,
          ),
      };

  /// Up and coming: trader markets younger than this, by holders gained.
  static const newMarketDays = 30;

  /// A trader market's 24h volume in millions of dollars, for Explore's
  /// "Most traded" (Figma 668:5876). Demo only, like the rest of the trader
  /// figures here: a steady share (6-16%) of the market's cap per handle,
  /// so the board orders the same way every time. Null without a cap. A
  /// live trader market has no volume until TPX serves one (rollout plan,
  /// "Data the design needs"), and shows none.
  static double? traderVolumeM(MarketItem m) {
    final cap = m.sortValues['Market cap'];
    if (cap == null) return null;
    final h = m.id.codeUnits.fold<int>(17, (a, c) => (a * 31 + c) & 0xffff);
    return cap * (0.06 + (h % 100) / 1000);
  }

  /// Explore's Markets chips (Figma 63:1742). Movers is the size of the
  /// 24h move either way; Most called counts calls on the market. Open
  /// interest and Funding read [MarketItem.sortValues].
  static const assetSorts = [
    'Movers',
    'Most called',
    'Open interest',
    'Funding',
  ];

  /// The Traders board's chips: market numbers only (who's the better
  /// trader is People's). Up and coming and Brand new narrow the board to
  /// new markets.
  static const traderSorts = [
    'Market cap',
    'Gainers',
    'Holders',
    'Up and coming',
    'Brand new',
  ];

  /// Brand new: trader markets opened within this many days, newest first.
  static const brandNewDays = 14;

  /// Favourites as designed. The Assets rail shows SOL although its row is
  /// unstarred in Figma; favourites here are one list, so SOL is starred.
  static const assetFavorites = ['BTC', 'ETH', 'SOL'];
  static const traderFavorites = ['maya.eth', 'lunaq', 'deltaone'];

  static const assets = [
    MarketItem(
      id: 'BTC',
      name: 'BTC',
      rowIcon: VistaAssets.coinBtcRow,
      railIcon: VistaAssets.coinBtcRail,
      badge: '50x',
      subline: r'OI $412M',
      price: r'$67,412',
      changePct: 1.2,
      third: '+0.009%',
      sortValues: {
        'Volume': 412,
        'Open interest': 412,
        'Change': 1.2,
        'Funding': 0.009,
      },
      spark: VistaAssets.spark24UpA,
      footLeft: 'Funding +0.009%',
      footRight: r'OI $412M',
    ),
    MarketItem(
      id: 'ETH',
      name: 'ETH',
      // Figma 120:2290 draws ETH with its logo (asset/coin_eth) in the row
      // and on the card.
      rowIcon: VistaAssets.coinEth,
      railIcon: VistaAssets.coinEth,
      badge: '50x',
      subline: r'OI $290M',
      price: r'$2,968',
      changePct: -0.4,
      third: '−0.004%',
      sortValues: {
        'Volume': 290,
        'Open interest': 290,
        'Change': -0.4,
        'Funding': -0.004,
      },
      spark: VistaAssets.spark24Down,
      footLeft: 'Funding −0.004%',
      footRight: r'OI $290M',
    ),
    MarketItem(
      id: 'SOL',
      name: 'SOL',
      rowIcon: VistaAssets.coinSolRow,
      railIcon: VistaAssets.coinSolRail,
      badge: '20x',
      subline: r'OI $180M',
      price: r'$214.90',
      changePct: 3.8,
      third: '+0.012%',
      sortValues: {
        'Volume': 180,
        'Open interest': 180,
        'Change': 3.8,
        'Funding': 0.012,
      },
      spark: VistaAssets.spark24UpB,
      footLeft: 'Funding +0.012%',
      footRight: r'OI $180M',
    ),
    MarketItem(
      id: 'ARB',
      name: 'ARB',
      rowIcon: VistaAssets.coinArbRow,
      railIcon: VistaAssets.coinArbRow,
      badge: '10x',
      subline: r'OI $41M',
      price: r'$1.04',
      changePct: 0.9,
      third: '+0.007%',
      sortValues: {
        'Volume': 41,
        'Open interest': 41,
        'Change': 0.9,
        'Funding': 0.007,
      },
      spark: VistaAssets.spark24UpA,
      footLeft: 'Funding +0.007%',
      footRight: r'OI $41M',
    ),
    MarketItem(
      id: 'AVAX',
      name: 'AVAX',
      rowIcon: VistaAssets.coinAvaxRow,
      railIcon: VistaAssets.coinAvaxRow,
      badge: '10x',
      subline: r'OI $30M',
      price: r'$38.20',
      changePct: -1.1,
      third: '−0.002%',
      sortValues: {
        'Volume': 30,
        'Open interest': 30,
        'Change': -1.1,
        'Funding': -0.002,
      },
      spark: VistaAssets.spark24Down,
      footLeft: 'Funding −0.002%',
      footRight: r'OI $30M',
    ),
  ];

  static MarketItem _trader(
    String handle,
    int calls,
    int open,
    String price,
    double change,
    String cap,
    double capM,
    String spark,
  ) => MarketItem(
    id: handle,
    name: handle,
    rowIcon: VistaAssets.traderAvatarRow,
    railIcon: VistaAssets.traderAvatarRail,
    badge: open > 0 ? '$open open' : null,
    subline: '$calls calls',
    price: price,
    changePct: change,
    third: cap,
    sortValues: {
      'Market cap': capM,
      'Change': change,
      'Open calls': open.toDouble(),
    },
    spark: spark,
    footLeft: 'Cap $cap',
    footRight: '$calls calls',
  );

  /// The user's row (maya.eth) reads their market's cap (VC-MKT-001), so
  /// the list is rebuilt on each read.
  static List<MarketItem> get traders {
    final cap = TraderMarketMock.ownCapCents;
    return [
      _trader(
        TraderMarketMock.own,
        62,
        3,
        MarketPrices.formatDecimal(
          TraderMarketMock.ownUnitPrice,
          compact: true,
        ),
        TraderMarketMock.ownDayChangePct,
        formatCap(cap),
        cap / 100000000,
        VistaAssets.spark24UpA,
      ),
      ..._otherTraders,
    ];
  }

  /// Everyone else's market, from the one trader roster (People shows the
  /// same traders).
  static final _otherTraders = [
    for (final t in TraderRoster.all)
      _trader(
        t.handle,
        t.calls,
        t.open,
        '\$${t.price}',
        t.change24,
        '\$${t.capM.toStringAsFixed(1)}M',
        t.capM,
        t.spark,
      ),
  ];
}
