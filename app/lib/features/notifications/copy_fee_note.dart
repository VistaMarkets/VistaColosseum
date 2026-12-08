import '../../scenario/scenario.dart';
import '../live/live_feed.dart';
import '../market/market_mock.dart';
import '../market/receipt_screens.dart';
import '../settings/settings_state.dart';
import 'notifications_screen.dart';

/// The day's copy fees as one Calls note: "You earned $10.00 from copies
/// today   2 copies of 1 call". A fee later the same day updates that note
/// in place and moves it to the top, without a new dot once it has been
/// read; the next day starts a new one. Opens the Fee ledger. Silenced by
/// the Calls switch.
///
/// Demo only: the fees come from [Scenario.feeEntries] (the copy story,
/// a copier's fill); a real account's come from the Gateway.
abstract final class CopyFeeNote {
  static Note? _note;
  static DateTime? _day;

  /// Today's copy fees as last noted, so a ledger change that is not a
  /// new copy fee leaves the note alone.
  static int _noted = 0;

  static void start() => Scenario.feeEntries.addListener(update);

  /// Notes today's copy fees, if they changed.
  static void update() {
    final day = Scenario.clock.value;
    final fees = [
      for (final e in Scenario.copyFees)
        if (_sameDay(e.at, day)) e,
    ];
    final sameDay = _day != null && _sameDay(_day!, day);
    if (fees.isEmpty || (sameDay && fees.length == _noted)) return;
    if (!(SettingsState.notify.value['calls'] ?? true)) return;
    final note = noteFor(fees);
    final previous = sameDay ? _note : null;
    if (previous != null && Notifications.all.contains(previous)) {
      Notifications.replace(previous, note);
    } else {
      Notifications.add(note);
    }
    _note = note;
    _day = day;
    _noted = fees.length;
  }

  /// The note for one day's [fees] (all copy fees).
  static Note noteFor(List<FeeEntry> fees) {
    final cents = fees.fold(0, (sum, e) => sum + e.amountCents);
    final copies = fees.length;
    final calls = {for (final e in fees) e.sourceCallId ?? e.id}.length;
    return Note(
      kind: NoteKind.calls,
      lead: 'You earned ${formatCents(cents)} from copies today',
      rest:
          '   $copies ${copies == 1 ? 'copy' : 'copies'} of '
          '$calls ${calls == 1 ? 'call' : 'calls'}',
      age: 'now',
      open: LedgerScreen.route,
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static void reset() {
    Scenario.feeEntries.removeListener(update);
    _note = null;
    _day = null;
    _noted = 0;
  }
}
