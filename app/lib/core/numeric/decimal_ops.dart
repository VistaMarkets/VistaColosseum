import 'dart:math' as math;

import 'package:decimal/decimal.dart';

/// Money maths that cannot leak a double (#4), after the repo-root app's
/// `lib/core/numeric/decimal_ops.dart`.
///
/// Money arrives as a string and is `Decimal.parse`d. A quotient stays exact
/// until it is rounded once, here, at the scale it is kept or shown at. Kept
/// money is int cents ([centsOf]). A double comes in only through
/// [quantize], and a Decimal goes out only through [toPixels], to be drawn.

/// A decimal literal, for constants: `d('1.07')`.
Decimal d(String literal) => Decimal.parse(literal);

/// `a / b` rounded once to [scale] places, half away from zero, or with
/// [truncate] toward zero (a size that must not buy more than its dollars).
/// Null when [b] is zero: no answer, not zero and not infinity.
Decimal? divide(
  Decimal a,
  Decimal b, {
  required int scale,
  bool truncate = false,
}) {
  if (b == Decimal.zero) return null;
  final exact = a.shift(scale) / b;
  return Decimal.fromBigInt(truncate ? exact.truncate() : exact.round())
      .shift(-scale);
}

/// [usd] as int cents, rounded once, half away from zero: the one way money
/// enters the order model and the Wallet, which keep int cents
/// (VC-ORD-003). Past the range of an int it clamps.
int centsOf(Decimal usd) => usd.round(scale: 2).shift(2).toBigInt().toInt();

/// A double with no decimal source (a random draw, a slider or drag
/// position, an animation's progress, a mock figure kept as a double)
/// brought into money: scaled and rounded to an int once, half away from
/// zero, so it never goes through a string.
Decimal quantize(double value, {required int scale}) {
  assert(value.isFinite, 'quantize needs a finite value');
  return Decimal.fromBigInt(BigInt.from((value * math.pow(10, scale)).round()))
      .shift(-scale);
}

/// The one way a Decimal becomes a double: to be drawn (a chart, a bar, a
/// slider), printed in a label, or sorted on. Nothing does money maths with
/// what comes back; a figure that is sized, compared, settled or kept stays
/// a Decimal or int cents. With [scale] it is rounded there first, half away
/// from zero, so a formatter printing it at those places has nothing left to
/// round.
double toPixels(Decimal value, {int? scale}) =>
    (scale == null ? value : value.round(scale: scale)).toDouble();
