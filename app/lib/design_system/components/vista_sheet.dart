import 'package:flutter/material.dart';

import '../tokens/vista_colors.dart';
import '../tokens/vista_metrics.dart';
import '../tokens/vista_motion.dart';

/// Shows a bottom sheet the one way the app does: the same scrim, top
/// radius and rise (380ms easeOutQuint in, 240ms out). Pass [color] to have
/// the sheet draw its own surface and corners; otherwise the content draws
/// them. [scrollControlled] lets a tall sheet take the height it needs.
Future<T?> showVistaSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool scrollControlled = true,
  Color? color,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: scrollControlled,
    backgroundColor: color ?? Colors.transparent,
    barrierColor: VistaColors.scrim,
    shape: color == null
        ? null
        : const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(VistaRadius.sheet),
            ),
          ),
    clipBehavior: color == null ? null : Clip.antiAlias,
    sheetAnimationStyle: const AnimationStyle(
      duration: VistaMotion.sheetIn,
      reverseDuration: VistaMotion.sheetOut,
      curve: VistaMotion.sheet,
    ),
    builder: builder,
  );
}

/// A sheet's header rhythm, as Figma draws the sheet (done 637:5185, the
/// price alert): [top] above the grabber, [handleToTitle] under it to the
/// title, [titleToNote] to the line under the title, [noteToBody] to what
/// the sheet is for. The sheets designed in-repo had each picked their own
/// (12/8/12, 10/6/24, 10/6/10…), so two sheets opened one after another
/// started their titles at different heights.
abstract final class VistaSheetSpace {
  static const double top = VistaSpace.lg;
  static const double handleToTitle = 18;
  static const double titleToNote = VistaSpace.xs;
  static const double noteToBody = 22;
}
