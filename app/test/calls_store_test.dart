import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/core/numeric/decimal_ops.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/features/calls/calls_store.dart';
import 'package:vista_colosseum/features/trade/trade_mock.dart';

void main() {
  // A count is read exactly, then rounded once (#4). Past 2^53 a double
  // cannot hold every whole number, and 0.5005 × 1000 is 500.49999… to one.
  test('a count reads exactly', () {
    expect(CallsStore.countOf('4.4k'), 4400);
    expect(CallsStore.countOf('860'), 860);
    expect(CallsStore.countOf('9007199254740993'), 9007199254740993);
    expect(CallsStore.countOf('0.5005k'), 501);
  });

  // A caller's P/L is exact, then rounded once to the place shown (#4):
  // 16 to 16.02 at 10x is 1.25%, which a double makes 1.2499…%.
  test("a caller's P/L rounds its half up", () {
    final post = CallerPost(
      handle: 'test',
      age: 'now',
      side: TradeSide.long,
      leverage: 10,
      entryRatio: d('1'),
      size: d('1000'),
      takeProfit: d('1.1'),
      stopLoss: d('0.9'),
      message: '',
    );
    expect(post.pnlPct(d('16'), d('16.02')).toStringAsFixed(1), '1.3');
  });
}
