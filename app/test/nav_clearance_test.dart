import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/design_system/design_system.dart';
import 'package:vista_colosseum/main.dart';

/// Lists scroll beneath the floating nav, but each tab's last line must come
/// to rest above it: the shell hands every tab the nav's height as bottom
/// padding (app_shell.dart). Checked at the end of each tab's list, with and
/// without the demo's simulation pill.
void main() {
  for (final pill in [true, false]) {
    for (final tab in ['Home', 'Explore', 'People', 'Account']) {
      testWidgets('$tab ends above the nav (pill: $pill)', (t) async {
        t.view
          ..physicalSize = const Size(402, 874) * 3
          ..devicePixelRatio = 3
          ..padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
        addTearDown(t.view.reset);
        await t.pumpWidget(VistaApp(simulationPill: pill));
        await t.pumpAndSettle();
        await t.tap(find.bySemanticsLabel(tab).first);
        await t.pumpAndSettle();
        final navTop = t.getRect(find.byType(VistaBottomNav)).top;
        ScrollableState? list;
        for (final e
            in find
                .byWidgetPredicate(
                  (w) =>
                      w is Scrollable && w.axisDirection == AxisDirection.down,
                )
                .hitTestable()
                .evaluate()) {
          final s = (e as StatefulElement).state as ScrollableState;
          if (list == null ||
              s.position.viewportDimension > list.position.viewportDimension) {
            list = s;
          }
        }
        expect(list, isNotNull, reason: tab);
        list!.position.jumpTo(list.position.maxScrollExtent);
        await t.pumpAndSettle();
        var lowest = 0.0;
        for (final e
            in find
                .descendant(
                  of: find.byWidget(list.widget),
                  matching: find.byType(Text),
                )
                .evaluate()) {
          final box = e.renderObject as RenderBox?;
          if (box == null || !box.attached) continue;
          final rect = box.localToGlobal(Offset.zero) & box.size;
          if (rect.top < 874 && rect.bottom > lowest) lowest = rect.bottom;
        }
        expect(lowest, lessThanOrEqualTo(navTop), reason: tab);
      });
    }
  }
}
