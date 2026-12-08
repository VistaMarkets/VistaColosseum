import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/scenario/scenario.dart';

/// A hit rate is shown only once enough calls have settled, and always
/// with its count (PRODUCT_STRATEGY.md §6: nothing that looks verified and
/// isn't).
void main() {
  setUp(Scenario.reset);

  test('below the threshold a record reads as new, with its count', () {
    expect(rightLabelOf(1, 0), 'New · 1 settled');
    expect(rightLabelOf(1, 100), 'New · 1 settled');
    expect(rightLabelOf(minSettledForRate - 1, 67), 'New · 9 settled');
  });

  test('at the threshold the rate shows, with the calls it covers', () {
    expect(rightLabelOf(minSettledForRate, 70), '70% right · 10 calls');
    expect(rightLabelOf(84, 71), '71% right · 84 calls');
  });

  test('nothing settled shows nothing', () {
    expect(rightLabelOf(0, null), isNull);
    expect(rightLabelOf(0, 0), isNull);
  });

  test("a store record gates its own rate: nara's one wrong call is not "
      '"0% right"', () {
    final nara = Scenario.record('nara');
    expect(nara.settled, lessThan(minSettledForRate));
    expect(nara.hitRatePct, isNotNull);
    expect(nara.shownHitRatePct, isNull);
    expect(nara.rightLabel, 'New · ${nara.settled} settled');
  });
}
