import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../calls/calls_session.dart';
import '../portfolio/portfolio_mock.dart';
import 'traders_session.dart';

/// Who the viewer follows, shared by call cards, profiles and the Home
/// feed's Following tab and ranking: a view of [Scenario.followed], the one
/// follow set, so Reset demo clears it with everything else.
abstract final class FollowState {
  static ValueNotifier<Set<String>> get following => Scenario.followed;

  static bool isFollowing(String handle) => following.value.contains(handle);

  static void toggle(String handle) => Scenario.toggleFollow(handle);
}

/// "Follow" on a call card, for callers the viewer doesn't follow yet (and
/// never on their own calls). Tapped, it reads "Following" (tap again to
/// undo) and is gone the next time the card is drawn, as on X.
class FollowChip extends StatefulWidget {
  const FollowChip({super.key, required this.handle});

  final String handle;

  @override
  State<FollowChip> createState() => _FollowChipState();
}

class _FollowChipState extends State<FollowChip> {
  /// A real call's author (live mode); null for a demo handle. A real
  /// author is followed through the Gateway, so the chip is offered only
  /// when that is live (`API_STAGED=traders`), and never for the house.
  late final _real = CallsSession.authorOf(widget.handle)?.ref;
  late final bool _isReal = CallsSession.authorOf(widget.handle) != null;

  /// Shown at all: decided once, so following doesn't make it vanish
  /// under the finger.
  late final bool _offered = _isReal
      ? _real != null && TradersSession.live && !TradersSession.follows(_real)
      : widget.handle != PortfolioMock.handle &&
            !FollowState.isFollowing(widget.handle);

  bool get _on => _real != null
      ? TradersSession.follows(_real)
      : FollowState.isFollowing(widget.handle);

  void _toggle() {
    final real = _real;
    real != null
        ? TradersSession.toggleFollow(real)
        : FollowState.toggle(widget.handle);
  }

  @override
  Widget build(BuildContext context) {
    if (!_offered) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: FollowState.following,
      builder: (context, _, _) => ListenableBuilder(
        listenable: TradersSession.changes,
        builder: (context, _) {
          final on = _on;
          return Semantics(
            button: true,
            toggled: on,
            label: on
                ? 'Following ${widget.handle}'
                : 'Follow ${widget.handle}',
            excludeSemantics: true,
            child: VistaPressable(
              feel: VistaFeel.action,
              onTap: _toggle,
              child: SizedBox(
                height: VistaSize.tapTarget,
                child: Center(
                  child: VistaMorphLabel(
                    on ? 'Following' : 'Follow',
                    style: VistaType.body.copyWith(
                      color: on ? VistaColors.textMuted : VistaColors.accent,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
