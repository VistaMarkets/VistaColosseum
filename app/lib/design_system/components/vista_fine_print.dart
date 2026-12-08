import 'package:flutter/widgets.dart';

import '../tokens/vista_colors.dart';
import '../tokens/vista_metrics.dart';
import '../tokens/vista_typography.dart';

/// A line of fine print at the foot of a list: small, muted, centred, with
/// room above it.
class VistaFinePrint extends StatelessWidget {
  const VistaFinePrint(this.text, {super.key});

  /// Under every record and ranking (Terms §10.2).
  const VistaFinePrint.pastResults({super.key})
    : text = "Past results don't predict future results.";

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: VistaSpace.gutter,
      vertical: VistaSpace.xl,
    ),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: VistaType.meta.copyWith(color: VistaColors.textMuted),
    ),
  );
}
