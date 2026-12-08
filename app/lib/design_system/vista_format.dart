import 'package:decimal/decimal.dart';

/// One way to write a signed percentage, so a move reads the same on every
/// screen: "+1.2%", "−3.0%" (a true minus, U+2212, never a hyphen), at
/// [dp] decimals. Before this, 38 screens each built the string by hand
/// and drifted (hyphen vs minus, which side of zero takes the plus).
///
/// Decimals by convention: price moves over a window ("24h") at 2, the
/// way a quote header prints them; a call's or a position's return at 1.
/// Pass [dp] to say which this is.
String signedPct(num pct, {int dp = 1}) =>
    '${pct >= 0 ? '+' : '−'}${pct.abs().toStringAsFixed(dp)}%';

/// One way to write leverage, "5x": a plain x, as the cards, receipts and
/// positions print it. The ticket's keypad had its own "5×" (design review,
/// 2026-12-03). How much an asset allows varies; how it's written doesn't.
String leverageLabel(int leverage) => '${leverage}x';

/// [signedPct] for a [Decimal], rounded the Decimal way.
String signedPctOf(Decimal pct, {int dp = 1}) =>
    '${pct >= Decimal.zero ? '+' : '−'}${pct.abs().toStringAsFixed(dp)}%';
