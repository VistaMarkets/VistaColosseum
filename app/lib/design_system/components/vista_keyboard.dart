import 'package:flutter/widgets.dart';

/// The app's keyboard behaviour, for every text field at once
/// (docs/MOBILE_INTERACTIONS.md §1, AGENTS.md hard rule 5). Sits once at
/// the root, in `VistaApp`'s builder, so it covers every page, sheet and
/// dialog, and a new field gets it without doing anything.
///
/// - **Tap outside closes the keyboard.** On touch, Flutter's default does
///   not. Every field reports a tap outside itself through
///   [EditableTextTapUpOutsideIntent] (a no-op by default), which this
///   overrides to unfocus. It closes on the finger's *lift*, not its
///   landing: closing on the landing would drop a
///   keyboard-anchored button (Continue, Place order) out from under the
///   finger before the tap could reach it. A tap on another field is not
///   outside (fields share one tap region), so moving between fields keeps
///   the keyboard up.
/// - **Dragging any list or page closes it**, the same as
///   `ScrollViewKeyboardDismissBehavior.onDrag` on every scrollable. A drag
///   inside a field (moving the cursor, scrolling a long reply) doesn't, and
///   neither does the page scrolling a focused field into view, which isn't
///   a drag.
/// - **Return** is already right by default: a single-line field's `done`
///   closes the keyboard, and a chained form sets `next` itself.
///
/// For a control that should be used with the keyboard up (a "Max" chip
/// beside an amount, a show-password eye), wrap it in `TextFieldTapRegion`
/// so a tap on it counts as part of the field.
///
/// Screens no longer set `onTapOutside` or `keyboardDismissBehavior` for
/// this; one that sets its own `onTapOutside` opts out of the shared rule.
class VistaKeyboardDismiss extends StatefulWidget {
  const VistaKeyboardDismiss({super.key, required this.child});

  final Widget child;

  @override
  State<VistaKeyboardDismiss> createState() => _VistaKeyboardDismissState();
}

class _VistaKeyboardDismissState extends State<VistaKeyboardDismiss> {
  bool _onScrollStart(ScrollStartNotification n) {
    if (n.dragDetails == null) return false; // not the user's finger
    final inField =
        n.context?.findAncestorStateOfType<EditableTextState>() != null;
    if (!inField) FocusManager.instance.primaryFocus?.unfocus();
    return false;
  }

  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      EditableTextTapUpOutsideIntent:
          CallbackAction<EditableTextTapUpOutsideIntent>(
            onInvoke: (intent) {
              intent.focusNode.unfocus();
              return null;
            },
          ),
    },
    child: NotificationListener<ScrollStartNotification>(
      onNotification: _onScrollStart,
      child: widget.child,
    ),
  );
}
