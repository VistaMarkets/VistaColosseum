import '../../scenario/scenario.dart';
import '../market/market_mock.dart' show CallOutcome;
import '../moderation/moderation.dart';
import '../people/people_mock.dart';
import '../profile/trader_profile.dart';

/// A caller's settled calls: how many were right, of how many settled.
typedef CallerRecord = ({String handle, int right, int settled});

/// Right as a whole percentage, rounded half up.
int rightRateOf(CallerRecord value) =>
    (value.right * 100 + value.settled ~/ 2) ~/ value.settled;

/// Every caller's record from settled receipts, best rate first, then the
/// bigger sample, then by handle. With [period], only calls that settled
/// in the [period] before [now]; [except] (you, usually) is left out, as
/// is anyone you've blocked. Shared by People ("Top callers", "Your
/// circle") and Explore's Traders ("Best record"), so a rate reads the
/// same everywhere.
List<CallerRecord> rankCallers(
  DateTime now,
  Duration? period, {
  String? except,
}) {
  final results = <String, (int, int)>{};
  final since = period == null ? null : now.subtract(period);
  for (final receipt in Scenario.callReceipts.value) {
    final name = receipt.author;
    if (name == except || Moderation.isBlocked(name)) continue;
    final verdict = Scenario.outcomeAt(receipt, now);
    if (verdict != CallOutcome.right && verdict != CallOutcome.wrong) continue;
    if (since != null &&
        Scenario.outcomeAt(receipt, since) != CallOutcome.open) {
      continue;
    }
    final (right, total) = results[name] ?? (0, 0);
    results[name] = (right + (verdict == CallOutcome.right ? 1 : 0), total + 1);
  }
  return [
    for (final entry in results.entries)
      (handle: entry.key, right: entry.value.$1, settled: entry.value.$2),
  ]..sort((a, b) {
    final rate = (b.right * a.settled).compareTo(a.right * b.settled);
    if (rate != 0) return rate;
    final sample = b.settled.compareTo(a.settled);
    return sample != 0 ? sample : a.handle.compareTo(b.handle);
  });
}

/// A caller's record as the app shows it, or null until it means
/// something: their call receipts once [minSettledForRate] have settled,
/// else their trading record with its count (the order People's Caller of
/// the week reads them in). Null for a record shorter than
/// [minSettledForRate].
({int pct, int settled})? shownRecordOf(String handle) {
  final receipts = Scenario.record(handle);
  if (receipts.shownHitRatePct case final pct?) {
    return (pct: pct, settled: receipts.settled);
  }
  final settled = TraderProfile.of(handle).settled;
  final pct = PeopleMock.byHandle(handle)?.mostRight;
  if (pct == null || settled < minSettledForRate) return null;
  return (pct: pct, settled: settled);
}

/// The caller's record in one line, for where someone decides whether to
/// act on their call (the Home card's caller strip): "77% right · 288
/// calls" once it is established, "New · 3 settled" before that, and "New
/// caller" with nothing settled. Never a rate without its count, and never
/// a figure the record doesn't have.
String callerRecordLine(String handle) {
  if (shownRecordOf(handle) case final r?) {
    return rightLabelOf(r.settled, r.pct)!;
  }
  return Scenario.record(handle).rightLabel ?? 'New caller';
}
