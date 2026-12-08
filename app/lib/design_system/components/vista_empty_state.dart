import 'package:flutter/widgets.dart';

import '../tokens/vista_colors.dart';
import '../tokens/vista_metrics.dart';
import '../tokens/vista_typography.dart';
import 'vista_buttons.dart';

/// What a list shows when it has nothing to show, or failed to load: one
/// line, an optional sub-line, and at most one action. Put it inside the
/// list, so it scrolls and keeps clear of the bottom strip like any row.
///
/// Figma's `Empty state` component (types Empty and Error, done section):
/// 17 Semibold Paper line, 13 Medium sub-line in [VistaColors.textMuted],
/// then a full-width Paper pill. It replaced the 15pt line over a small grey
/// pill: an empty list is a moment to point somewhere, so the action is the
/// screen's main action, not a secondary one. Some empties have nowhere to
/// point (Notifications: "Nothing yet"), so the action is optional.
///
/// No illustration. Pages that earn a picture (Portfolio's "Your market")
/// place their ASCII scene above this themselves.
class VistaEmptyState extends StatelessWidget {
  const VistaEmptyState({
    super.key,
    required this.message,
    this.detail,
    this.actionLabel,
    this.onAction,
  }) : _detailColor = VistaColors.textMuted;

  /// Figma's Error type: the load failed, so the one action is Retry.
  /// [what] names the thing that failed ("markets" → "Couldn’t load
  /// markets"); the sub-line says what to do, never why it failed, because
  /// the screen rarely knows.
  const VistaEmptyState.error({
    super.key,
    required String what,
    required VoidCallback onRetry,
    this.detail = 'Check your connection and try again',
  }) : message = 'Couldn’t load $what',
       actionLabel = 'Retry',
       _detailColor = VistaColors.textMuted,
       onAction = onRetry;

  /// The connection failure in Figma 664:5887, using the same Retry pill.
  const VistaEmptyState.offline({super.key, required VoidCallback onRetry})
    : message = "You're offline",
      detail = 'Vista needs a connection to load prices and trade',
      actionLabel = 'Retry',
      _detailColor = VistaColors.textSecondary,
      onAction = onRetry;

  final String message;
  final String? detail;
  final Color _detailColor;

  /// The one action. Shown only with both a label and a handler.
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: VistaSpace.gutter,
        vertical: VistaSpace.sectionLg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(message, textAlign: TextAlign.center, style: VistaType.tab),
          if (detail != null) ...[
            const SizedBox(height: VistaSpace.md),
            Text(
              detail!,
              textAlign: TextAlign.center,
              style: VistaType.bodyMedium.copyWith(color: _detailColor),
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            // Figma: the 8 gap, an 8-tall spacer, then another 8.
            const SizedBox(height: VistaSpace.section),
            VistaPillButton(
              label: actionLabel!,
              variant: VistaPillVariant.accent,
              onPressed: onAction,
            ),
          ],
        ],
      ),
    );
  }
}
