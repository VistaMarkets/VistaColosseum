import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../trade/trade_mock.dart';
import 'take.dart';

/// The demo's calls (Figma 505:204), plus the posts the trade pages'
/// Callers show. `CallsStore` orders them (backed first, newest first).
/// Simulated.
abstract final class CallsMock {
  /// Callers still building a record: fewer settled calls than this and
  /// their backed calls get the new-caller boost (`HomeFeed`).
  static const newCallerUnder = 5;

  /// Settled calls per caller, for the new-caller boost. Anyone not listed
  /// has a long record. Mock.
  static const settledCalls = {'vega': 2};

  static final takes = [
    Take(
      handle: 'renatafx',
      side: TradeSide.long,
      accuracy: '82% right',
      age: '2h',
      ticker: 'BTC',
      body:
          r'ETF bid has absorbed every wick since Tuesday. $71.8k is the last '
          'real supply — one daily close above it and shorts are trapped.',
      call: CallerPost(
        handle: 'renatafx',
        age: '2h',
        side: TradeSide.long,
        leverage: 10,
        entryRatio: d('0.986'),
        size: d('4200'),
        takeProfit: d('1.083'),
        stopLoss: d('0.976'),
        message: '',
      ),
      likes: 48,
      joined: 12,
    ),
    Take(
      handle: 'voskov',
      side: TradeSide.short,
      accuracy: '71% right',
      age: '40m',
      ticker: 'BTC',
      body:
          "Funding is paying longs to hold a level they can't take. I'm "
          'fading the third test of 71.8k.',
      call: CallerPost(
        handle: 'voskov',
        age: '40m',
        side: TradeSide.short,
        leverage: 5,
        entryRatio: d('0.996'),
        size: d('2500'),
        takeProfit: d('0.953'),
        stopLoss: d('1.031'),
        message: '',
      ),
      likes: 31,
      joined: 7,
    ),
    Take(
      handle: 'kilo.sol',
      side: TradeSide.short,
      accuracy: '69% right',
      age: '25m',
      ticker: 'SOL',
      body:
          'Ran 40% in two weeks straight into the unlock. Starter short '
          r'here, adding if it loses $205.',
      call: CallerPost(
        handle: 'kilo.sol',
        age: '25m',
        side: TradeSide.short,
        leverage: 3,
        entryRatio: d('0.99'),
        size: d('1500'),
        takeProfit: d('0.88'),
        stopLoss: d('1.05'),
        message: '',
      ),
      likes: 17,
      joined: 3,
    ),
    Take(
      handle: 'nara',
      side: TradeSide.long,
      accuracy: '64% right',
      age: '15m',
      ticker: 'ETH',
      body:
          'Staking outflows just flipped positive for the first time in a '
          r'month. Not in yet — waiting for a reclaim of $3,000.',
      likes: 9,
    ),
    Take(
      handle: 'lunaq',
      side: TradeSide.long,
      accuracy: '58% right',
      age: '8m',
      ticker: 'BTC',
      body: 'Weekly open held twice. Looking for a long on the next retest.',
      likes: 4,
    ),
    // Callers on the trade pages (plain calls, all backed).
    Take(
      handle: 'vega',
      side: TradeSide.short,
      accuracy: '61% right',
      age: '15m',
      ticker: 'ETH',
      body:
          'Third tap of the same ceiling today and volume is fading each '
          'time. Short with a stop just above it.',
      call: CallerPost(
        handle: 'vega',
        age: '15m',
        side: TradeSide.short,
        leverage: 5,
        entryRatio: d('1.0021'),
        size: d('900'),
        takeProfit: d('0.98'),
        stopLoss: d('1.01'),
        message: '',
        following: false,
      ),
      likes: 6,
    ),
    Take(
      handle: 'lunaq',
      side: TradeSide.long,
      accuracy: '58% right',
      age: '40m',
      ticker: 'ETH',
      body: 'Big bids stacked just under price. Quick one with a tight stop.',
      call: CallerPost(
        handle: 'lunaq',
        age: '40m',
        side: TradeSide.long,
        leverage: 10,
        entryRatio: d('0.9983'),
        size: d('600'),
        takeProfit: d('1.012'),
        stopLoss: d('0.994'),
        message: '',
        // Took the quick one off: closed 0.11% up, +1.1% at 10x.
        exitRatio: d('1.0011'),
        exitAge: '20m',
      ),
      likes: 11,
    ),
    Take(
      handle: 'maya.eth',
      side: TradeSide.long,
      accuracy: '82% right',
      age: '2h',
      ticker: 'ETH',
      body:
          'Reclaimed the range high on real volume. Longing the retest, '
          'stop under the prior low. Not chasing if it loses the level.',
      call: CallerPost(
        handle: 'maya.eth',
        age: '2h',
        side: TradeSide.long,
        leverage: 5,
        entryRatio: d('0.9924'),
        size: d('2400'),
        takeProfit: d('1.03'),
        stopLoss: d('0.985'),
        message: '',
      ),
      likes: 64,
    ),
    Take(
      handle: 'orbit.eth',
      side: TradeSide.long,
      accuracy: '66% right',
      age: '3h',
      ticker: 'ETH',
      body:
          'Bought the dip into support I have been watching all week. '
          'Adding more only if it holds on the daily close.',
      call: CallerPost(
        handle: 'orbit.eth',
        age: '3h',
        side: TradeSide.long,
        leverage: 3,
        entryRatio: d('0.9871'),
        size: d('1800'),
        takeProfit: d('1.05'),
        stopLoss: d('0.975'),
        message: '',
        following: false,
      ),
      likes: 19,
    ),
    Take(
      handle: '0xreal',
      side: TradeSide.short,
      accuracy: '68% right',
      age: '5h',
      ticker: 'BTC',
      body:
          'Funding is running hot and open interest keeps climbing into '
          'resistance. Fading it, small size, out if we close above.',
      call: CallerPost(
        handle: '0xreal',
        age: '5h',
        side: TradeSide.short,
        leverage: 3,
        entryRatio: d('1.008'),
        size: d('1200'),
        takeProfit: d('0.97'),
        stopLoss: d('1.015'),
        message: '',
      ),
      likes: 27,
    ),
    Take(
      handle: 'sam.sol',
      side: TradeSide.long,
      accuracy: '55% right',
      // 1h, not 8h: kilo.sol's Home card is the SOL call 8h back, at
      // $205.30, and SOL's history passes through both entries.
      age: '1h',
      ticker: 'SOL',
      body: 'Scalp. Liquidity swept below the lows and snapped straight back.',
      call: CallerPost(
        handle: 'sam.sol',
        age: '1h',
        side: TradeSide.long,
        leverage: 20,
        entryRatio: d('0.9960'),
        size: d('400'),
        takeProfit: d('1.01'),
        stopLoss: d('0.996'),
        message: '',
        following: false,
      ),
      likes: 5,
    ),
    Take(
      handle: 'deltaone',
      side: TradeSide.short,
      accuracy: '72% right',
      age: '1d',
      ticker: 'BTC',
      body:
          'The weekly close looks weak to me. Holding the short until the '
          'chart proves otherwise.',
      call: CallerPost(
        handle: 'deltaone',
        age: '1d',
        side: TradeSide.short,
        leverage: 2,
        entryRatio: d('0.9909'),
        size: d('3000'),
        takeProfit: d('0.95'),
        stopLoss: d('1.03'),
        message: '',
      ),
      likes: 38,
    ),
    Take(
      handle: 'mirin',
      side: TradeSide.short,
      accuracy: '63% right',
      age: '2d',
      ticker: 'BTC',
      body:
          'Macro short, not a trade for this week. Rates and liquidity both '
          'point the same way to me.',
      call: CallerPost(
        handle: 'mirin',
        age: '2d',
        side: TradeSide.short,
        leverage: 2,
        entryRatio: d('1.0150'),
        size: d('2500'),
        takeProfit: d('0.94'),
        stopLoss: d('1.04'),
        message: '',
        following: false,
      ),
      likes: 14,
    ),
    // Your call.
    Take(
      handle: 'maya.eth',
      side: TradeSide.long,
      accuracy: '82% right',
      age: '3h',
      ticker: 'ETH',
      body: r'$2,900 has held every retest this week. Long into the close.',
      call: CallerPost(
        handle: 'maya.eth',
        age: '3h',
        side: TradeSide.long,
        leverage: 3,
        entryRatio: d('0.985'),
        size: d('800'),
        takeProfit: d('1.03'),
        stopLoss: d('0.97'),
        message: '',
      ),
      likes: 9,
    ),
    // Calls on trader markets (1x: a trader market has no leverage).
    Take(
      handle: 'kaito.eth',
      side: TradeSide.long,
      accuracy: '74% right',
      age: '3h',
      ticker: 'Orion',
      body:
          "Orion's book is all macro, and the macro just turned their way. "
          'Backing them into the CPI print.',
      call: CallerPost(
        handle: 'kaito.eth',
        age: '3h',
        side: TradeSide.long,
        leverage: 1,
        entryRatio: d('0.972'),
        size: d('800'),
        takeProfit: d('1.12'),
        stopLoss: d('0.94'),
        message: '',
      ),
      likes: 64,
      joined: 18,
    ),
    Take(
      handle: 'lunaq',
      side: TradeSide.short,
      accuracy: '58% right',
      age: '50m',
      ticker: 'Orion',
      body:
          'Three green weeks and they sized up on the last one. Fading the '
          'overconfidence, small.',
      call: CallerPost(
        handle: 'lunaq',
        age: '50m',
        side: TradeSide.short,
        leverage: 1,
        entryRatio: d('1.004'),
        size: d('300'),
        takeProfit: d('0.95'),
        stopLoss: d('1.04'),
        message: '',
      ),
      likes: 22,
      joined: 4,
    ),
    Take(
      handle: 'vega',
      side: TradeSide.long,
      accuracy: '61% right',
      age: '6h',
      ticker: 'Nova',
      body:
          "Nova fades the crowd and the crowd is euphoric. That's their "
          'setup; I want to be in that market before it pays.',
      call: CallerPost(
        handle: 'vega',
        age: '6h',
        side: TradeSide.long,
        leverage: 1,
        entryRatio: d('0.968'),
        size: d('600'),
        takeProfit: d('1.10'),
        stopLoss: d('0.95'),
        message: '',
      ),
      likes: 41,
      joined: 9,
    ),
    Take(
      handle: 'kilo.sol',
      side: TradeSide.short,
      accuracy: '69% right',
      age: '1d',
      ticker: 'Nova',
      body:
          'Their last two fades were early by a week. Short the market until '
          'the timing comes back.',
      call: CallerPost(
        handle: 'kilo.sol',
        age: '1d',
        side: TradeSide.short,
        leverage: 1,
        entryRatio: d('1.012'),
        size: d('450'),
        takeProfit: d('0.93'),
        stopLoss: d('1.05'),
        message: '',
      ),
      likes: 17,
      joined: 3,
    ),
    Take(
      handle: 'deltaone',
      side: TradeSide.long,
      accuracy: '72% right',
      age: '2h',
      ticker: 'Lyra',
      body:
          'Lyra keeps compounding small wins with tight stops. Boring is '
          'the edge; I want the curve.',
      call: CallerPost(
        handle: 'deltaone',
        age: '2h',
        side: TradeSide.long,
        leverage: 1,
        entryRatio: d('0.985'),
        size: d('1000'),
        takeProfit: d('1.08'),
        stopLoss: d('0.96'),
        message: '',
      ),
      likes: 38,
      joined: 11,
    ),
    Take(
      handle: 'nara',
      side: TradeSide.long,
      accuracy: '64% right',
      age: '5h',
      ticker: 'maya.eth',
      body:
          'Maya called the SOL range twice this month. The market is cheap '
          'next to the record.',
      call: CallerPost(
        handle: 'nara',
        age: '5h',
        side: TradeSide.long,
        leverage: 1,
        entryRatio: d('0.979'),
        size: d('500'),
        takeProfit: d('1.09'),
        stopLoss: d('0.95'),
        message: '',
      ),
      likes: 29,
      joined: 6,
    ),
    Take(
      handle: '0xreal',
      side: TradeSide.short,
      accuracy: '68% right',
      age: '30m',
      ticker: 'maya.eth',
      body:
          'Up 12% in a week on one trade. Taking the other side until it '
          'happens again.',
      call: CallerPost(
        handle: '0xreal',
        age: '30m',
        side: TradeSide.short,
        leverage: 1,
        entryRatio: d('1.008'),
        size: d('350'),
        takeProfit: d('0.94'),
        stopLoss: d('1.04'),
        message: '',
      ),
      likes: 12,
      joined: 2,
    ),
  ];
}
