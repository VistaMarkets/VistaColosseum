import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../calls/call_card.dart' show PersonInitial;
import '../trade/caller_thread.dart' show CallOrderBox, ThreadPost;
import 'profile_mock.dart';
import 'trader_profile.dart';

/// A trader's full record ("All receipts"), from their profile, trader
/// market or your own market: right / wrong / open counts, filters, and
/// every receipt; a receipt opens its detail. Every profile shows the same
/// sample receipts under its own handle (mock).
class ReceiptsScreen extends StatefulWidget {
  const ReceiptsScreen({super.key, required this.handle});

  final String handle;

  static Route<void> route(String handle) =>
      MaterialPageRoute(builder: (_) => ReceiptsScreen(handle: handle));

  @override
  State<ReceiptsScreen> createState() => _ReceiptsScreenState();
}

class _ReceiptsScreenState extends State<ReceiptsScreen> {
  /// 0 All, 1 Open.
  int _filter = 0;

  static const _filters = ['All', 'Open'];

  @override
  Widget build(BuildContext context) {
    final profile = TraderProfile.of(widget.handle);
    final receipts = [
      for (final r in profile.receipts)
        if (_filter == 0 || r.open) r,
    ];
    final settled = profile.settled;
    final right = profile.right;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: VistaSize.tapTarget,
              child: VistaTitleBar(
                onBack: () => Navigator.of(context).maybePop(),
                title: "${widget.handle}'s record",
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  VistaSpace.gutter,
                  VistaSpace.gutter,
                  VistaSpace.gutter,
                  VistaSpace.gutter + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  // The headline: how often they're right.
                  Text(
                    '${(right / settled * 100).round()}% right',
                    style: VistaType.displayMedium,
                  ),
                  const SizedBox(height: VistaSpace.xs),
                  Text(
                    '$right of $settled settled calls   '
                    '${profile.recordSince}',
                    style: VistaType.bodyMedium.copyWith(
                      color: VistaColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: VistaSpace.lg),
                  Wrap(
                    spacing: VistaSpace.xl,
                    children: [
                      for (final (text, color) in profile.summary)
                        Text(
                          text,
                          style: VistaType.body.copyWith(color: color),
                        ),
                    ],
                  ),
                  const SizedBox(height: VistaSpace.gutter),
                  Wrap(
                    spacing: VistaSpace.md,
                    runSpacing: VistaSpace.md,
                    children: [
                      for (final (i, f) in _filters.indexed)
                        VistaFilterChip(
                          label: f,
                          accent: true,
                          selected: i == _filter,
                          onPressed: () => setState(() => _filter = i),
                        ),
                    ],
                  ),
                  const SizedBox(height: VistaSpace.md),
                  if (receipts.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: VistaSpace.section),
                      child: Text(
                        'Nothing here yet',
                        style: VistaType.bodyRegular.copyWith(
                          color: VistaColors.textMuted,
                        ),
                      ),
                    ),
                  // The same call cards as a profile's Calls (owner,
                  // 2026-11-30): their words, then the call's box with its
                  // side, entry, where it stands and the detail line. A
                  // receipt carries no time of its own, so no age.
                  for (final (i, r) in receipts.indexed) ...[
                    const SizedBox(height: VistaSpace.lg),
                    ThreadPost(
                      handle: widget.handle,
                      age: '',
                      avatar: PersonInitial(
                        widget.handle,
                        size: ThreadPost.avatarSize,
                      ),
                      threaded: i < receipts.length - 1,
                      // Already on their record.
                      onCaller: () {},
                      message: r.title,
                      children: [
                        CallOrderBox(
                          label: 'Open the receipt for ${r.title}',
                          value: '${r.side.label}, entry ${r.entry}, ${r.lead}',
                          head: r.side.label.toUpperCase(),
                          headColor: r.side.color,
                          entry: r.entry,
                          result: r.lead,
                          resultColor: r.leadColor,
                          foot: r.detail,
                          onTap: () => showReceiptSheet(context, r),
                        ),
                      ],
                    ),
                  ],
                  if (receipts.isNotEmpty) const VistaFinePrint.pastResults(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The open call behind a shared holding, as a receipt.
ProfileReceipt holdingReceipt(Holding h) => ProfileReceipt(
  rail: VistaAssets.railCallOpen,
  title: '${h.ticker} ${h.side.label.toLowerCase()} ${h.leverage}x',
  lead: '${h.pnl} so far',
  leadColor: h.inProfit ? VistaColors.long : VistaColors.short,
  detail: 'Shared live while the position is open.',
  side: h.side,
  entry: h.entry,
  close: 'Now ${h.current}',
);

/// Slides a receipt's detail up: what was called, the side, entry, how it
/// ended (or where it stands) and the verdict.
Future<void> showReceiptSheet(BuildContext context, ProfileReceipt r) =>
    showVistaSheet<void>(
      context,
      color: VistaColors.background,
      builder: (_) => ReceiptSheet(receipt: r),
    );

/// One receipt in full. Open calls show where they stand; settled ones
/// their verdict.
class ReceiptSheet extends StatelessWidget {
  const ReceiptSheet({super.key, required this.receipt});

  final ProfileReceipt receipt;

  @override
  Widget build(BuildContext context) {
    final r = receipt;
    final label = VistaType.bodyMedium.copyWith(color: VistaColors.textMuted);
    Widget row(String name, Widget value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: VistaSpace.lg),
      child: Row(
        children: [
          Expanded(child: Text(name, style: label)),
          value,
        ],
      ),
    );
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        VistaSpace.gutter + VistaSpace.xs,
        VistaSpace.lg,
        VistaSpace.gutter + VistaSpace.xs,
        bottom > 0 ? bottom : VistaSpace.gutter,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('CALL', style: VistaType.capsLabel),
          const SizedBox(height: VistaSpace.xs),
          Text(r.title, style: VistaType.title),
          const SizedBox(height: VistaSpace.lg),
          // The verdict, or that it's still live.
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: VistaSpace.xl,
                vertical: VistaSpace.sm,
              ),
              decoration: BoxDecoration(
                color: r.leadColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(VistaRadius.pill),
              ),
              child: Text(
                r.open ? 'Open   ${r.lead}' : r.lead,
                style: VistaType.subhead.copyWith(color: r.leadColor),
              ),
            ),
          ),
          const SizedBox(height: VistaSpace.md),
          row(
            'Side',
            Text(
              r.side.label.toUpperCase(),
              style: VistaType.subhead.copyWith(color: r.side.color),
            ),
          ),
          const VistaHairline(),
          row(
            'Called at',
            Text(r.entry, style: VistaType.figures(VistaType.subhead)),
          ),
          const VistaHairline(),
          row(
            r.open
                ? 'Now'
                : r.close.startsWith('Closed')
                ? 'Closed at'
                : 'Settled at',
            Text(
              r.close.replaceFirst(RegExp(r'^(Now|Settled|Closed) '), ''),
              style: VistaType.figures(VistaType.subhead),
            ),
          ),
          const VistaHairline(),
          const SizedBox(height: VistaSpace.lg),
          Text(
            r.detail.isEmpty
                ? ''
                : r.detail[0].toUpperCase() + r.detail.substring(1),
            style: label,
          ),
          const SizedBox(height: VistaSpace.xs),
          Text(
            'Verdicts come from the price at the deadline, and only count '
            'calls made from a position.',
            style: VistaType.caption.copyWith(color: VistaColors.textMuted),
          ),
        ],
      ),
    );
  }
}
