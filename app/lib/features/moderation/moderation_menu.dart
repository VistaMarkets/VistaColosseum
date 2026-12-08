import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../people/follow_state.dart';
import '../settings/settings_state.dart';
import 'moderation.dart';

/// The ••• on a post or a profile: Share it (when [onShare] is given),
/// Report it, and Block its author (someone else's only). [what] names it in
/// the menu ("call", "profile").
class ModerationMoreButton extends StatelessWidget {
  const ModerationMoreButton({
    super.key,
    required this.handle,
    required this.what,
    this.size = 20,
    this.color = VistaColors.textMuted,
    this.compact = false,
    this.onShare,
  });

  final String handle;

  /// Puts "Share [what]" at the top of the menu. The feed card's share
  /// lives here since the card lost its side rail (2026-11-19).
  final VoidCallback? onShare;
  final String what;
  final double size;
  final Color color;

  /// Only as tall as a line of text, for a post's header row; otherwise a
  /// full tap target.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'More options for $handle\'s $what',
      excludeSemantics: true,
      child: VistaPressable(
        onTap: () => showModerationMenu(
          context,
          handle: handle,
          what: what,
          onShare: onShare,
        ),
        child: SizedBox(
          width: compact ? 32 : VistaSize.tapTarget,
          height: compact ? 20 : VistaSize.tapTarget,
          child: Icon(Icons.more_horiz, size: size, color: color),
        ),
      ),
    );
  }
}

/// The menu itself: Report [what], and Block or Unblock [handle].
Future<void> showModerationMenu(
  BuildContext context, {
  required String handle,
  required String what,
  VoidCallback? onShare,
  BuildContext? anchor,
  String? copyLink,
}) async {
  final mine = handle == Scenario.activePersona.value.handle;
  final choice = anchor != null
      ? await _profileMenu(
          anchor,
          handle: handle,
          canBlock: !mine,
          canShare: onShare != null,
          canCopy: copyLink != null,
        )
      : await showVistaSheet<String>(
          context,
          builder: (sheet) => _Sheet(
            children: [
              if (onShare != null)
                _Row(
                  label: 'Share $what',
                  onTap: () => Navigator.of(sheet).pop('share'),
                ),
              _Row(
                label: 'Report $what',
                onTap: () => Navigator.of(sheet).pop('report'),
              ),
              if (!mine)
                _Row(
                  label: Moderation.isBlocked(handle)
                      ? 'Unblock $handle'
                      : 'Block $handle',
                  color: VistaColors.short,
                  onTap: () => Navigator.of(sheet).pop('block'),
                ),
            ],
          ),
        );
  if (!context.mounted) return;
  switch (choice) {
    case 'share':
      onShare?.call();
    case 'copy':
      if (copyLink != null) {
        await Clipboard.setData(ClipboardData(text: copyLink));
        if (context.mounted) _say(context, 'Profile link copied');
      }
    case 'mute':
      final enabled = !SettingsState.notifiesFrom(handle);
      SettingsState.setNotifyFrom(handle, enabled);
      _say(
        context,
        enabled ? 'Call notifications on' : 'Call notifications muted',
      );
    case 'report':
      await showReportSheet(context, handle: handle, what: what);
    case 'block':
      if (Moderation.isBlocked(handle)) {
        Moderation.unblock(handle);
        _say(context, 'Unblocked $handle');
      } else {
        await confirmBlock(context, handle);
      }
  }
}

/// The profile's anchored menu mirrors the banner controls in 498:5481.
Future<String?> _profileMenu(
  BuildContext anchor, {
  required String handle,
  required bool canBlock,
  required bool canShare,
  required bool canCopy,
}) {
  final overlay =
      Navigator.of(anchor).overlay!.context.findRenderObject()! as RenderBox;
  final button = anchor.findRenderObject()! as RenderBox;
  final position = button.localToGlobal(Offset.zero, ancestor: overlay);
  return showMenu<String>(
    context: anchor,
    position: RelativeRect.fromSize(
      Rect.fromLTWH(
        position.dx,
        position.dy + button.size.height,
        button.size.width,
        0,
      ),
      overlay.size,
    ),
    color: VistaColors.surfaceRaised,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    items: [
      if (canShare) _menuItem('share', 'Share profile'),
      if (canCopy) _menuItem('copy', 'Copy link'),
      if (canShare || canCopy) const PopupMenuDivider(height: 1),
      if (FollowState.isFollowing(handle))
        _menuItem(
          'mute',
          SettingsState.notifiesFrom(handle) ? 'Mute calls' : 'Unmute calls',
        ),
      if (canBlock)
        _menuItem(
          'block',
          Moderation.isBlocked(handle) ? 'Unblock' : 'Block',
          destructive: true,
        ),
      _menuItem('report', 'Report', destructive: true),
    ],
  );
}

PopupMenuItem<String> _menuItem(
  String value,
  String label, {
  bool destructive = false,
}) => PopupMenuItem(
  value: value,
  child: Text(
    label,
    style: VistaType.bodyDense.copyWith(
      color: destructive ? VistaColors.short : VistaColors.textPrimary,
    ),
  ),
);

/// Why: tapping a reason sends the report. Simulated: nothing leaves the
/// device.
Future<void> showReportSheet(
  BuildContext context, {
  required String handle,
  required String what,
}) async {
  final reason = await showVistaSheet<ReportReason>(
    context,
    builder: (sheet) => _Sheet(
      title: 'Report $what',
      note:
          "Why are you reporting $handle's $what? "
          'Your report is saved in this demo.',
      filledReasons: true,
      children: [
        for (final r in ReportReason.values)
          _Row(label: r.label, onTap: () => Navigator.of(sheet).pop(r)),
      ],
    ),
  );
  if (reason == null || !context.mounted) return;
  HapticFeedback.lightImpact();
  Moderation.report(Report(handle: handle, what: what, reason: reason));
  _say(context, 'Report sent (simulated).');
}

/// Blocks [handle] once the viewer confirms; true when blocked.
Future<bool> confirmBlock(BuildContext context, String handle) async {
  final ok = await showVistaSheet<bool>(
    context,
    builder: (sheet) => _Sheet(
      title: 'Block $handle?',
      note:
          "Their calls and notifications disappear for you, and "
          "they can't interact with you. They aren't told. You can unblock "
          'them in Settings.',
      children: [
        _Row(
          label: 'Block',
          color: VistaColors.short,
          onTap: () => Navigator.of(sheet).pop(true),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  HapticFeedback.mediumImpact();
  Moderation.block(handle);
  _say(
    context,
    'Blocked $handle',
    action: SnackBarAction(
      label: 'Undo',
      onPressed: () => Moderation.unblock(handle),
    ),
  );
  return true;
}

void _say(BuildContext context, String text, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), action: action));
}

/// A plain sheet of rows, with an optional title and note above them.
class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.children,
    this.title,
    this.note,
    this.filledReasons = false,
  });

  final String? title;
  final String? note;
  final List<Widget> children;
  final bool filledReasons;

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context).bottom;
    return Container(
      decoration: const BoxDecoration(
        color: VistaColors.background,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(VistaRadius.sheet),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        VistaSpace.lg,
        VistaSpace.gutter,
        VistaSpace.gutter + safe,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: VistaDragHandle()),
            const SizedBox(height: VistaSheetSpace.handleToTitle),
            if (title != null) ...[
              Text(title!, style: VistaType.sectionCalm),
              const SizedBox(height: VistaSheetSpace.titleToNote),
            ],
            if (note != null) ...[
              Text(
                note!,
                style: VistaType.bodyRegular.copyWith(
                  color: VistaColors.textSecondary,
                ),
              ),
              const SizedBox(height: VistaSheetSpace.noteToBody),
            ],
            for (final (i, c) in children.indexed) ...[
              if (i > 0)
                filledReasons
                    ? const SizedBox(height: 8)
                    : const VistaHairline(),
              if (filledReasons)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: VistaColors.surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: c,
                  ),
                )
              else
                c,
            ],
          ],
        ),
      ),
    );
  }
}

/// One tappable row of a [_Sheet].
class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.onTap,
    this.color = VistaColors.textPrimary,
  });

  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: VistaPressable(
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(label, style: VistaType.row.copyWith(color: color)),
          ),
        ),
      ),
    );
  }
}
