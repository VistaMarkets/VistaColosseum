import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../profile/profile_screen.dart';
import '../account/account_session.dart';
import '../profile/real_profile_screen.dart';
import 'follow_mock.dart';
import 'traders_repository.dart';
import 'traders_session.dart';
import '../../app_shell.dart';
import '../calls/make_call.dart';
import '../moderation/moderation.dart';

/// Followers / Following for a profile (Figma 308:102 and 308:244). Opens on
/// [initialTab]: 0 = Followers, 1 = Following. Yours by default; in live
/// mode (`API_STAGED=traders`) the lists are the signed-in user's real ones
/// and a row opens that person's [RealProfileScreen].
///
/// With another trader's [handle], the same page lists theirs, under
/// [counts] (their Followers and Following figures, as their profile shows
/// them). Simulated.
class FollowListScreen extends StatefulWidget {
  const FollowListScreen({
    super.key,
    this.initialTab = 0,
    this.handle,
    this.counts,
  });

  static Route<void> route({
    int initialTab = 0,
    String? handle,
    List<String>? counts,
  }) => MaterialPageRoute(
    builder: (_) => FollowListScreen(
      initialTab: initialTab,
      handle: handle,
      counts: counts,
    ),
  );

  final int initialTab;
  final String? handle;
  final List<String>? counts;

  /// Another trader's lists rather than yours.
  bool get _theirs => handle != null && handle != FollowMock.owner;

  @override
  State<FollowListScreen> createState() => _FollowListScreenState();
}

class _FollowListScreenState extends State<FollowListScreen> {
  late int _tab = widget.initialTab;
  final _search = TextEditingController();
  String _query = '';

  /// The lists and who the user follows: the store's, or live mode's.
  final _follows = Listenable.merge([
    Scenario.followers,
    Scenario.following,
    Scenario.followed,
    TradersSession.changes,
    AccountSession.account,
    Moderation.blocked,
  ]);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _selectTab(int i) {
    if (i == _tab) return;
    setState(() {
      _tab = i;
      _query = '';
      _search.clear();
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _follows,
    builder: (context, _) => _build(),
  );

  bool _matches(String handle) =>
      !Moderation.isBlocked(handle) &&
      handle.toLowerCase().contains(_query.trim().toLowerCase());

  /// The rows: real people in live mode, the demo's otherwise. Each is a
  /// handle and the row widget for it.
  List<Widget> _rows() {
    if (widget._theirs) {
      return [
        for (final p in FollowMock.listsOf(widget.handle!, _tab))
          if (_matches(p.handle)) _demoRow(p),
      ];
    }
    if (TradersSession.live) {
      final real =
          (_tab == 0
                  ? TradersSession.followers.value
                  : TradersSession.following.value)
              .where((t) => _matches(t.handle));
      final followsMe = {
        for (final f in TradersSession.followers.value) f.traderId,
      };
      return [
        for (final t in real) _realRow(t, followsMe.contains(t.traderId)),
      ];
    }
    return [
      for (final p
          in (_tab == 0 ? Scenario.followers.value : Scenario.following.value))
        if (_matches(p.handle)) _demoRow(p),
    ];
  }

  Widget _demoRow(FollowPerson p) {
    final following = Scenario.followed.value.contains(p.handle);
    return VistaPersonRow(
      name: p.handle,
      stats: p.stats,
      emphasis: p.market,
      // Private or a market, nothing between (ProfileScreen.isPrivate).
      locked: p.private || ProfileScreen.isPrivate(p.handle),
      badge: p.followsYou ? 'Follows you' : null,
      onPressed: () =>
          Navigator.of(context).push(ProfileScreen.route(p.handle)),
      trailing: VistaFollowButton(
        following: following,
        onPressed: () => Scenario.toggleFollow(p.handle),
      ),
    );
  }

  /// A real person. Lists carry no record, so the row has no stats line;
  /// the profile has it.
  Widget _realRow(TraderRef t, bool followsYou) => VistaPersonRow(
    name: t.handle,
    stats: '',
    badge: followsYou ? 'Follows you' : null,
    onPressed: () => Navigator.of(context).push(RealProfileScreen.route(t)),
    trailing: VistaFollowButton(
      following: TradersSession.follows(t),
      onPressed: () => TradersSession.toggleFollow(t),
    ),
  );

  Widget _build() {
    final people = _rows();
    final canMakeCall = !AccountSession.live && !TradersSession.live;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            VistaTitleBar(
              title: widget._theirs
                  ? widget.handle!
                  : TradersSession.live
                  ? AccountSession.account.value?.displayName ?? ''
                  : FollowMock.owner,
              onBack: () => Navigator.of(context).maybePop(),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: VistaSpace.gutter,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: VistaTitleTabs(
                  labels: const ['Followers', 'Following'],
                  counts: widget._theirs && widget.counts != null
                      ? widget.counts!
                      : [
                          !TradersSession.live &&
                                  Scenario.followers.value.isEmpty
                              ? '0'
                              : TradersSession.followerLabel,
                          !TradersSession.live &&
                                  Scenario.following.value.isEmpty
                              ? '0'
                              : TradersSession.followingLabel,
                        ],
                  selectedIndex: _tab,
                  onChanged: _selectTab,
                ),
              ),
            ),
            if (people.isNotEmpty || _query.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: VistaSpace.gutter,
                  vertical: VistaSpace.md,
                ),
                child: VistaSearchField(
                  controller: _search,
                  hint: _tab == 0 ? 'Search followers' : 'Search following',
                  onChanged: (q) => setState(() => _query = q),
                ),
              ),
            Expanded(
              child: people.isEmpty
                  ? ListView(
                      padding: EdgeInsets.only(
                        bottom: MediaQuery.paddingOf(context).bottom + 16,
                      ),
                      children: [
                        const SizedBox(height: 126),
                        if (_query.isNotEmpty)
                          VistaEmptyState(
                            message: 'No matches',
                            actionLabel: 'Clear search',
                            onAction: () => setState(() {
                              _query = '';
                              _search.clear();
                            }),
                          )
                        else
                          VistaEmptyState(
                            message: _tab == 0
                                ? 'No followers yet'
                                : 'Not following anyone yet',
                            detail: _tab == 0 && !widget._theirs && canMakeCall
                                ? 'Make a call and people can find you'
                                : null,
                            actionLabel: widget._theirs
                                ? null
                                : _tab == 0 && canMakeCall
                                ? 'Make a call'
                                : 'Find people',
                            onAction: widget._theirs
                                ? null
                                : _tab == 0 && canMakeCall
                                ? () => makeCall(context)
                                : () => AppShell.showPeople(context),
                          ),
                      ],
                    )
                  : ListView.separated(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.only(
                        top: 4,
                        bottom: MediaQuery.paddingOf(context).bottom + 16,
                      ),
                      itemCount: people.length,
                      separatorBuilder: (_, _) => const VistaListDivider(),
                      itemBuilder: (context, i) => people[i],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
