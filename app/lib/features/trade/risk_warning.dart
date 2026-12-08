part of 'order_ticket.dart';

/// Before an account's first order (Terms §8, §15): what leverage can do,
/// and a box the trader ticks to say they understand. Continue stays off
/// until it's ticked, and closing the sheet any other way places nothing.
/// Shown once per account; true once accepted, so the order goes ahead.
/// Wording to be confirmed by counsel (store plan 3.5).
Future<bool> _confirmRisk(BuildContext context) async {
  if (!Scenario.needsRiskWarning) return true;
  final ok = await showVistaSheet<bool>(
    context,
    builder: (_) => const RiskWarningSheet(),
  );
  if (ok != true) return false;
  Scenario.acceptRisk();
  return true;
}

/// The first-trade leverage warning's sheet. Pops true on Continue.
class RiskWarningSheet extends StatefulWidget {
  const RiskWarningSheet({super.key});

  static const title = 'Before your first trade';
  static const body =
      'Leverage can wipe out your trade. At 10x, a 10% move against you '
      'closes your position and you lose the money you put in. Prices can '
      'move that far in minutes. Stops can fill at a worse price.';
  static const understand =
      'I understand I can lose the full amount of each trade.';

  @override
  State<RiskWarningSheet> createState() => _RiskWarningSheetState();
}

class _RiskWarningSheetState extends State<RiskWarningSheet> {
  bool _understood = false;

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context).bottom;
    return Container(
      decoration: const BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(VistaRadius.sheet),
        ),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          VistaSpace.gutter,
          10,
          VistaSpace.gutter,
          VistaSpace.gutter + safe,
        ),
        // Figma done 248:3313 "Risk warning".
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: VistaDragHandle(color: VistaColors.line)),
            const SizedBox(height: 13),
            Text(
              RiskWarningSheet.title,
              style: VistaType.sectionCalm.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              RiskWarningSheet.body,
              style: VistaType.bodyDense.copyWith(
                fontWeight: FontWeight.w500,
                color: VistaColors.textSecondary,
              ),
            ),
            const SizedBox(height: VistaSpace.xl),
            Semantics(
              checked: _understood,
              label: RiskWarningSheet.understand,
              excludeSemantics: true,
              child: VistaPressable(
                onTap: () => setState(() => _understood = !_understood),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: AnimatedContainer(
                        duration: VistaMotion.state,
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: _understood ? VistaColors.textPrimary : null,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: _understood
                                ? VistaColors.textPrimary
                                : VistaColors.textSecondary,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        RiskWarningSheet.understand,
                        style: VistaType.bodyDense.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: VistaSpace.md),
            Semantics(
              button: true,
              enabled: _understood,
              label: 'Continue',
              excludeSemantics: true,
              child: VistaPressable(
                onTap: _understood
                    ? () => Navigator.of(context).pop(true)
                    : null,
                child: AnimatedContainer(
                  duration: VistaMotion.state,
                  height: 54,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    // Figma: black at 35% until it is ticked.
                    color: _understood
                        ? VistaColors.action
                        : const Color(0x59000000),
                    borderRadius: BorderRadius.circular(VistaRadius.pill),
                  ),
                  child: Text(
                    'Continue',
                    style: VistaType.headline.copyWith(
                      color: _understood
                          ? VistaColors.onAction
                          : VistaColors.line,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Under both tickets' Place: the risk, in a line (Terms §15).
class RiskFooter extends StatelessWidget {
  const RiskFooter({super.key});

  static const text =
      'Trading involves risk. Leverage can lose your full margin fast.';

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    // Figma: 13 Regular in the secondary colour.
    style: VistaType.bodyRegular.copyWith(color: VistaColors.textSecondary),
  );
}

/// On the review of an order that copies or joins someone's call (Terms §10):
/// it's your own trade, their past results don't predict anything, and
/// what the copy fee is and who it goes to. Wording to be confirmed by
/// counsel (store plan 3.5).
class CopyDisclosure extends StatelessWidget {
  const CopyDisclosure({super.key, required this.author, this.fee = true});

  /// Whether a ticket for [author]'s call needs the header: someone else's
  /// call, never your own.
  static bool applies(String? author) =>
      author != null && author != Scenario.activePersona.value.handle;

  final String author;

  /// Whether it names the copy fee. Off on the order review, whose receipt
  /// already has the fee as its own Copy fee row.
  final bool fee;

  @override
  Widget build(BuildContext context) {
    final note = VistaType.bodyRegular.copyWith(
      color: VistaColors.textSecondary,
    );
    return Container(
      padding: const EdgeInsets.all(VistaSpace.lg),
      decoration: BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('This is your own trade', style: VistaType.bodyStrong),
          const SizedBox(height: VistaSpace.xs),
          Text(
            "You're copying @$author's call with your money, at your risk. "
            "@$author's past results don't predict theirs or yours.",
            style: note,
          ),
          if (fee) ...[
            const SizedBox(height: VistaSpace.xs),
            Text(
              '${formatCents(kCopyFeeCents)} copy fee to @$author, '
              'paid when it fills.',
              style: note.copyWith(color: VistaColors.textPrimary),
            ),
          ],
        ],
      ),
    );
  }
}
