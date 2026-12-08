import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/market/market_mock.dart';
import 'package:vista_colosseum/features/notifications/copy_fee_note.dart';
import 'package:vista_colosseum/features/notifications/notifications_screen.dart';
import 'package:vista_colosseum/features/settings/settings_state.dart';
import 'package:vista_colosseum/features/simulation/simulation_indicator.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

/// Credits one fee to the ledger, as a copier's fill does.
void _fee(String id, {String call = 'kilo.sol/SOL', bool copy = true}) {
  Scenario.feeEntries.value = [
    FeeEntry(
      id: id,
      marketId: Scenario.ticker.value,
      eventTitle: copy ? 'Copy fee' : 'Trading fee',
      amountCents: 500,
      at: Scenario.clock.value,
      kind: copy ? FeeKind.copyFee : FeeKind.credit,
      sourceCallId: copy ? call : null,
    ),
    ...Scenario.feeEntries.value,
  ];
}

void main() {
  late int seeded;

  setUp(() {
    Scenario.reset();
    SettingsState.reset();
    Notifications.reset();
    CopyFeeNote.reset();
    CopyFeeNote.start();
    seeded = Notifications.all.length;
  });

  List<Note> notes() => [
    for (final n in Notifications.all)
      if (n.lead.contains('from copies')) n,
  ];

  test('the first copy fee of the day is one new note', () {
    _fee('c1');
    final note = notes().single;
    expect(note.kind, NoteKind.calls);
    expect(note.lead, r'You earned $5.00 from copies today');
    expect(note.rest, '   1 copy of 1 call');
    expect(note.open, isNotNull); // the Fee ledger
    expect(Notifications.all.first, note);
    expect(Notifications.isUnread(note), isTrue);
    expect(Notifications.unread.value, 5);
  });

  test('more fees that day update the same note, not the bell', () {
    _fee('c1');
    _fee('c2');
    expect(notes().single.lead, r'You earned $10.00 from copies today');
    expect(notes().single.rest, '   2 copies of 1 call');
    expect(Notifications.unread.value, 5);
    expect(Notifications.all, hasLength(seeded + 1));

    // Read, then another fee on another call: updated, still read.
    Notifications.markRead(notes().single);
    _fee('c3', call: 'nara/ETH');
    final note = notes().single;
    expect(note.rest, '   3 copies of 2 calls');
    expect(Notifications.isUnread(note), isFalse);
    expect(Notifications.unread.value, 4);
    expect(Notifications.all.first, note); // back on top
  });

  test('a market credit is not a copy fee', () {
    _fee('m1', copy: false);
    expect(notes(), isEmpty);
    _fee('c1');
    _fee('m2', copy: false);
    expect(notes().single.rest, '   1 copy of 1 call');
  });

  test('the next day starts a new note', () {
    _fee('c1');
    Scenario.clock.value = Scenario.clock.value.add(const Duration(days: 1));
    _fee('c2');
    expect(notes(), hasLength(2));
    expect(notes().first.rest, '   1 copy of 1 call');
  });

  test('the Calls switch silences it', () {
    SettingsState.setNotify('calls', false);
    _fee('c1');
    expect(notes(), isEmpty);
  });

  test("the copy story's fee lands in the note", () {
    Scenario.switchPersona(); // act as the copier
    Scenario.placeOrder(presetCopyIntent());
    expect(notes().single.lead, r'You earned $5.00 from copies today');
  });
}
