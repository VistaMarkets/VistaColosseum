import 'package:decimal/decimal.dart';

/// One side's level as the Book panel draws it: price, size, and the depth
/// bar's share of the panel's width (0–1).
typedef BookRow = (String price, String size, double depth);

/// The book as the panel shows it. [spread] is the status line when there
/// is no book to show ("Book not available"), and the plain spread for
/// callers that want it; [summary] carries what Figma's footer prints.
typedef BookView = ({
  List<BookRow> bids,
  List<BookRow> asks,
  String spread,
  BookSummary? summary,
});

/// The figures under the levels (Figma done 496:12661): the price grouping,
/// the mid price, and the spread in price and percent.
class BookSummary {
  const BookSummary({
    required this.tick,
    required this.mid,
    required this.spreadAbs,
    required this.spreadPct,
    this.delayed = false,
    this.groupings = const [],
  });

  /// The grouping pill's choices, one per [bookGroupings] multiple of the
  /// book's own tick, written as [tick] is ("0.10", "0.20", …). Empty when
  /// the book can't be regrouped; the pill then only shows [tick].
  final List<String> groupings;

  /// The price grouping, e.g. "0.10".
  final String tick;

  /// e.g. "$2,902.70".
  final String mid;

  /// e.g. "0.20".
  final String spreadAbs;

  /// e.g. "0.007".
  final String spreadPct;

  /// The Gateway marked the book stale.
  final bool delayed;

  /// The spread's figures beside its "SPREAD" label (Figma 1028:6650):
  /// "0.20 / 0.007%".
  String get spreadLine =>
      '$spreadAbs / $spreadPct%${delayed ? '  DELAYED' : ''}';
}

/// The price groupings the Book panel offers, as multiples of the book's own
/// tick: 1, 2, 5 and 10 times it, the steps trading apps' books use.
const bookGroupings = [1, 2, 5, 10];

/// [levels] (price, size), best first, grouped to [step]: a bid joins the
/// step at or below it, an ask the step at or above it, so a group never
/// claims a better price than its levels offer. Sizes add exactly; the
/// order stays best first. [step] at the book's own tick changes nothing.
List<(Decimal, Decimal)> groupLevels(
  List<(Decimal, Decimal)> levels,
  Decimal step, {
  required bool bid,
}) {
  final out = <(Decimal, Decimal)>[];
  for (final (price, size) in levels) {
    final steps = (price / step);
    final at = Decimal.fromBigInt(bid ? steps.floor() : steps.ceil()) * step;
    if (out.isNotEmpty && out.last.$1 == at) {
      out.last = (at, out.last.$2 + size);
    } else {
      out.add((at, size));
    }
  }
  return out;
}
