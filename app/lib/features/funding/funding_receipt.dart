import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';

/// Settlement states in the approved deposit and withdrawal receipts, and
/// one added for a case they did not draw: [unsettled], a withdrawal Solana
/// never confirmed. It is not [failed], because nothing proves the money
/// stayed, and a receipt headed FAILED answers the user's first question
/// ("did it go through?") with more than is known. The word uses only
/// letters the receipt's matrix already has.
enum FundingReceiptStatus {
  added('ADDED', 'Funds added', VistaColors.long),
  sent('SENT', 'Withdrawal sent', VistaColors.long),
  failed('FAILED', 'Transfer failed', VistaColors.ember),
  unsettled('UNSETTLED', 'Transfer not confirmed', VistaColors.amber);

  const FundingReceiptStatus(this.word, this.spoken, this.color);
  final String word;
  final String spoken;
  final Color color;
}

/// A funding receipt's printed band, dotted ledger, and actions (Figma
/// 431:4285, 431:4450, 431:4608, 431:4745). The caller supplies only facts
/// known from the current transfer.
class FundingReceipt extends StatelessWidget {
  const FundingReceipt({
    super.key,
    required this.label,
    required this.status,
    required this.amount,
    required this.detail,
    required this.rows,
    required this.onDone,
    this.note,
    this.linkLabel,
    this.onLink,
    this.actionLabel,
    this.onAction,
  });

  final String label;
  final FundingReceiptStatus status;
  final String amount;
  final String detail;
  final List<VistaReceiptRow> rows;
  final VoidCallback onDone;
  final String? note;
  final String? linkLabel;
  final VoidCallback? onLink;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 10, 16, bottom > 0 ? bottom : 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: VistaDragHandle(color: VistaColors.lineOnScrim)),
          const SizedBox(height: 20),
          ClipPath(
            clipper: const VistaReceiptPerforation(),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: VistaColors.surface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 17, 20, 18),
                    decoration: BoxDecoration(
                      color: status.color,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(22),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          label,
                          style: VistaType.monoTitle.copyWith(
                            color: VistaColors.ink,
                          ),
                        ),
                        const SizedBox(height: 11),
                        VistaMatrixWord(
                          status.word,
                          color: VistaColors.ink,
                          spoken: status.spoken,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 17, 20, 26),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text.rich(
                          TextSpan(
                            text: amount,
                            children: [
                              const TextSpan(text: ' '),
                              TextSpan(
                                text: detail,
                                style: VistaType.bodyDense.copyWith(
                                  fontWeight: FontWeight.w500,
                                  color: VistaColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                          style: VistaType.figures(VistaType.sectionCalm),
                        ),
                        for (final row in rows) ...[
                          const SizedBox(height: 13),
                          row,
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (onLink != null && linkLabel != null)
            TextButton(
              onPressed: onLink,
              child: Text(linkLabel!, style: VistaType.bodyDense),
            )
          else
            const SizedBox(height: 16),
          if (note case final explanation?) ...[
            Text(
              explanation,
              textAlign: TextAlign.center,
              style: VistaType.bodyRegular,
            ),
            const SizedBox(height: 16),
          ],
          Row(
            children: [
              Expanded(
                child: VistaPillButton(label: 'Done', onPressed: onDone),
              ),
              if (onAction != null && actionLabel != null) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: VistaPrimaryButton(
                    height: 46,
                    label: actionLabel!,
                    onPressed: onAction!,
                    action: true,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
