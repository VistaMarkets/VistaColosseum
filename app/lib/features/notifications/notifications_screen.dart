import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../moderation/moderation.dart';
import '../moderation/moderation_menu.dart';
import '../../design_system/design_system.dart';
import '../calls/call_position_preview.dart';
import '../calls/take.dart';
import '../calls/call_card.dart';
import '../calls/calls_store.dart';
import '../home/home_feed.dart';
import '../live/market_prices.dart';
import 'notifications_session.dart';
import '../trade/caller_play_screen.dart';
import '../trade/order_ticket.dart';
import '../market/trader_market_screen.dart';
import '../people/follow_list_screen.dart';
import '../people/follow_state.dart';
import '../portfolio/portfolio_mock.dart';
import '../profile/profile_screen.dart';
import '../profile/receipts_screen.dart';
import '../settings/settings_screen.dart';
import '../settings/settings_state.dart';
import '../trade/asset_trade_screen.dart';

/// What a notification is about: the filter chips, its icon and the
/// Settings switch that silences it, in that order.
enum NoteKind { positions, calls, people, markets }

/// One notification. [handle] is who it's from (null for market alerts);
/// [lead] is the bold part, [rest] the rest of the sentence.
class Note {
  const Note({
    required this.kind,
    required this.lead,
    required this.rest,
    required this.age,
    required this.open,
    this.handle,
    this.detail,
    this.detailColor,
    this.real = false,
    this.id,
    this.unread = false,
    this.show,
  });

  final NoteKind kind;
  final String? handle;
  final String lead;
  final String rest;

  /// A second line (a result, a price), coloured when it's a gain or loss.
  final String? detail;
  final Color? detailColor;
  final String age;

  /// Where it leads; null when the app has no page for it.
  final Route<void> Function()? open;

  /// Opens what it is about when that is not a page (a sheet, a tab);
  /// used instead of [open].
  final void Function(BuildContext context)? show;

  /// From the Gateway (live mode): no demo follow-back on it.
  final bool real;

  /// The Gateway's id (live mode), so a row keeps its dot across re-reads.
  final String? id;

  /// Live mode: not yet read on the Gateway. Demo notes keep their read
  /// state in [Notifications]; read either through [Notifications.isUnread].
  final bool unread;
}

/// The viewer's notifications: who joined your calls, new followers, your
/// calls settling (with your market's move), and markets you hold moving.
/// New calls from people you follow come live from `CallsStore` and show
/// as call cards. Mock: the backend's
/// `/v1/notifications` and its stream replace it.
abstract final class Notifications {
  /// The bell's count: unread notes, kept in step with [isUnread] (live
  /// mode: the Gateway's count, less what this device has read since).
  static final unread = ValueNotifier<int>(_seedUnread);

  /// Fires on any add, read or clear, so the page redraws.
  static final changes = ValueNotifier<int>(0);

  /// The demo's notes, newest first.
  static final all = <Note>[..._seed];

  /// The demo starts with its newest four notes unread.
  static const _seedUnread = 4;
  static final _unreadNotes = <Note>{..._seed.take(_seedUnread)};

  /// Live notes read or cleared here since the inbox was last read: the
  /// Gateway's next read agrees, until then these keep the dot off.
  static final _readIds = <String>{};
  static final _hiddenIds = <String>{};

  /// Whether [n] still carries its dot.
  static bool isUnread(Note n) =>
      n.real ? n.unread && !_readIds.contains(n.id) : _unreadNotes.contains(n);

  /// Whether [n] was cleared (live mode; a demo note leaves [all]).
  static bool isHidden(Note n) => n.id != null && _hiddenIds.contains(n.id);

  /// Reads one note: its dot goes and the bell drops by one. Live mode
  /// tells the Gateway.
  static void markRead(Note n) {
    if (!isUnread(n)) return;
    if (n.real) {
      _readIds.add(n.id!);
      NotificationsSession.markRead(n.id!);
    } else {
      _unreadNotes.remove(n);
    }
    unread.value = math.max(0, unread.value - 1);
    changes.value++;
  }

  /// Mark all read: every dot goes; live mode marks the Gateway's too.
  static void markAllRead() {
    _unreadNotes.clear();
    for (final n in NotificationsSession.notes.value) {
      if (n.id case final id?) _readIds.add(id);
    }
    unread.value = 0;
    if (NotificationsSession.live) NotificationsSession.markAllRead();
    changes.value++;
  }

  /// Clears [n] from the list (read first); returns how to undo it. Live
  /// mode has no dismiss endpoint yet (#888), so a cleared note is hidden
  /// on this device only.
  static VoidCallback clear(Note n) {
    markRead(n);
    if (n.real) {
      _hiddenIds.add(n.id!);
      changes.value++;
      return () {
        _hiddenIds.remove(n.id);
        changes.value++;
      };
    }
    final at = all.indexOf(n);
    all.remove(n);
    changes.value++;
    return () {
      if (all.contains(n)) return;
      all.insert(at.clamp(0, all.length), n);
      changes.value++;
    };
  }

  /// Puts [next] in [previous]'s place, moved to the top: a note that
  /// updates (the day's copy fees). It keeps [previous]'s read state, so
  /// an update after reading it adds no dot.
  static void replace(Note previous, Note next) {
    all
      ..remove(previous)
      ..insert(0, next);
    if (_unreadNotes.remove(previous)) _unreadNotes.add(next);
    changes.value++;
  }

  /// A new note goes on top and lights the bell.
  static void add(Note n) {
    all.insert(0, n);
    _unreadNotes.add(n);
    unread.value++;
    changes.value++;
  }

  static void reset() {
    all
      ..clear()
      ..addAll(_seed);
    _unreadNotes
      ..clear()
      ..addAll(_seed.take(_seedUnread));
    _readIds.clear();
    _hiddenIds.clear();
    unread.value = _seedUnread;
    changes.value++;
  }

  static final List<Note> _seed = [
    Note(
      kind: NoteKind.calls,
      handle: 'kilo.sol',
      lead: 'kilo.sol and 11 others',
      rest: ' joined your ETH long',
      detail: r'$4.8K followed your call',
      age: '12m',
      open: () => ReceiptsScreen.route(PortfolioMock.handle),
    ),
    Note(
      kind: NoteKind.markets,
      lead: 'MAYA ▲4.3% today',
      rest: '   26 new holders of your market',
      detail: r'$0.4400   cap $44.0M',
      detailColor: VistaColors.long,
      age: '40m',
      open: () => TraderMarketScreen.route(PortfolioMock.handle),
    ),
    Note(
      kind: NoteKind.people,
      handle: 'sam.sol',
      lead: 'sam.sol',
      rest: ' started following you',
      age: '1h',
      open: () => ProfileScreen.route('sam.sol'),
    ),
    Note(
      kind: NoteKind.calls,
      lead: 'Your ETH long settled right',
      rest: r'   $2,948 → $3,050',
      detail: '+17.3%   MAYA ▲2.1% as it settled',
      detailColor: VistaColors.long,
      age: '1h',
      open: () => ReceiptsScreen.route(PortfolioMock.handle),
    ),
    Note(
      kind: NoteKind.positions,
      lead: 'SOL ▲3.8%',
      rest: '   against your 10x short',
      detail: r'$214.90   your position −2.1%',
      detailColor: VistaColors.short,
      age: '3h',
      open: () => AssetTradeScreen.route('SOL'),
    ),
    Note(
      kind: NoteKind.people,
      handle: 'nara',
      lead: 'nara and 3 others',
      rest: ' started following you',
      age: '1d',
      open: () => FollowListScreen.route(),
    ),
    Note(
      kind: NoteKind.calls,
      lead: 'Your SOL short settled wrong',
      rest: r'   $201 → $209',
      detail: '−6.0%   MAYA ▼0.8% as it settled',
      detailColor: VistaColors.short,
      age: '2d',
      open: () => ReceiptsScreen.route(PortfolioMock.handle),
    ),
  ];
}

/// Notifications (the bell on the account bar): All, Calls, People or
/// Markets; today first, then earlier. Tapping a note reads it; Mark all
/// read reads the rest; a swipe clears one. The gear opens its Settings.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const NotificationsScreen());

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const _filters = ['All', 'Positions', 'Calls', 'People', 'Markets'];
  int _filter = 0;

  /// What was unread when the page opened. Looking is reading: everything
  /// is marked read as it opens (no Mark all read), and these rows keep
  /// their dot for this visit so what's new still stands out.
  late final Set<Object> _newThisVisit = {
    for (final n in [...Notifications.all, ...NotificationsSession.notes.value])
      if (Notifications.isUnread(n)) _key(n),
  };

  static Object _key(Note n) => n.id ?? n;

  @override
  void initState() {
    super.initState();
    _newThisVisit;
    // After the first frame, so the bell's badge isn't changed mid-build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Notifications.markAllRead();
    });
    NotificationsSession.notes.addListener(_arrived);
    Notifications.changes.addListener(_arrived);
  }

  /// Notes that arrive while the page is open (a live refresh, a position
  /// closing) are new too: they get a dot and are read at once.
  void _arrived() {
    final fresh = [
      for (final n in [
        ...Notifications.all,
        ...NotificationsSession.notes.value,
      ])
        if (Notifications.isUnread(n)) n,
    ];
    if (fresh.isEmpty) return;
    _newThisVisit.addAll(fresh.map(_key));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Notifications.markAllRead();
    });
  }

  @override
  void dispose() {
    NotificationsSession.notes.removeListener(_arrived);
    Notifications.changes.removeListener(_arrived);
    super.dispose();
  }

  void _push(Route<void> route) => Navigator.of(context).push(route);

  /// A swipe clears [n], with Undo.
  void _clear(Note n) {
    final undo = Notifications.clear(n);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Notification cleared'),
          action: SnackBarAction(label: 'Undo', onPressed: undo),
        ),
      );
  }

  /// New calls from people you follow, as call cards (newest first).
  static const _postsShown = 5;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        CallsStore.all,
        FollowState.following,
        // A profile's bell turns someone's calls on or off here.
        SettingsState.notifyFrom,
        NotificationsSession.notes,
        // A note added, read or cleared while the page is open (a
        // position closing) shows at once.
        Notifications.changes,
        Moderation.blocked,
      ]),
      builder: (context, _) =>
          _page(CallsStore.all.value, FollowState.following.value),
    );
  }

  Widget _page(List<Take> calls, Set<String> following) {
    final posts =
        [
          for (final t in calls)
            // Only calls with a position behind them.
            // From people you follow with their bell on.
            if (t.backed &&
                following.contains(t.handle) &&
                SettingsState.notifiesFrom(t.handle) &&
                t.handle != PortfolioMock.handle)
              t,
        ]..sort(
          (a, b) =>
              CallsStore.minutesAgo(a.age)
                  .compareTo(CallsStore.minutesAgo(b.age)),
        );
    // Everything in time order: notes and your follows' calls.
    // Live mode: the Gateway's inbox only; the demo's notes and its
    // follows' demo calls aren't the user's.
    final live = NotificationsSession.live;
    final source = live ? NotificationsSession.notes.value : Notifications.all;
    final items = <(int, Object)>[
      for (final n in source)
        // Nothing from an account you've blocked.
        if ((_filter == 0 || n.kind.index == _filter - 1) &&
            !Notifications.isHidden(n) &&
            !Moderation.isBlocked(n.handle))
          (CallsStore.minutesAgo(n.age), n),
      // A call from someone you follow is a People notification.
      if ((_filter == 0 || _filter == NoteKind.people.index + 1) && !live)
        for (final t in posts.take(_postsShown))
          (CallsStore.minutesAgo(t.age), t),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final today = [
      for (final e in items)
        if (e.$1 < 1440) e,
    ];
    final earlier = [
      for (final e in items)
        if (e.$1 >= 1440) e,
    ];
    // TODAY / EARLIER on the gutter, under the chips' left edge.
    Widget head(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        VistaSpace.sm,
        VistaSpace.gutter,
        VistaSpace.xs,
      ),
      child: Text(t.toUpperCase(), style: VistaType.capsLabel),
    );
    Widget row(Object item) {
      if (item is Take) {
        return _PostNote(
          key: ValueKey(item.id),
          take: item,
          onCaller: () => _push(ProfileScreen.route(item.handle)),
          onMarket: () => _push(TraderMarketScreen.route(item.handle)),
          onPosition: () {
            if (item.call == null) return;
            _push(CallerPlayScreen.route(CallsStore.postOf(item), item.ticker));
          },
          // A copy of their call. Simulated only: joining places nothing
          // real.
          onJoin: () => showCallOrderTicket(
            context,
            idea: HomeFeed.ideaOf(item),
            sourceCallId: item.callId,
            hasCallEntry: item.backed || item.idea != null,
          ),
        );
      }
      final n = item as Note;
      final open = n.open;
      final show = n.show;
      return Dismissible(
        key: ObjectKey(n),
        direction: DismissDirection.endToStart,
        background: const _ClearBackground(),
        onDismissed: (_) => _clear(n),
        child: _NoteRow(
          note: n,
          unread: _newThisVisit.contains(_key(n)),
          onTap: () {
            Notifications.markRead(n);
            if (show != null) {
              show(context);
            } else if (open != null) {
              _push(open());
            }
          },
        ),
      );
    }

    final notes = items;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VistaTitleBar(
              title: 'Notifications',
              onBack: () => Navigator.of(context).maybePop(),
              actions: [
                VistaIconButton(
                  asset: VistaAssets.settings,
                  semanticLabel: 'Notification settings',
                  iconSize: 26,
                  onPressed: () =>
                      _push(SettingsScreen.route(notificationsOpen: true)),
                ),
              ],
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(
                VistaSpace.gutter,
                VistaSpace.gutter,
                VistaSpace.gutter,
                VistaSpace.xs,
              ),
              child: Row(
                children: [
                  for (var i = 0; i < _filters.length; i++) ...[
                    if (i > 0) const SizedBox(width: VistaSpace.sm),
                    VistaFilterChip(
                      label: _filters[i],
                      compactTab: true,
                      horizontalPadding: VistaSpace.lg,
                      selected: i == _filter,
                      onPressed: () => setState(() => _filter = i),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: notes.isEmpty
                  ? const Align(
                      alignment: Alignment(0, -0.5),
                      child: SingleChildScrollView(
                        child: VistaEmptyState(
                          message: 'Nothing yet',
                          detail: 'Follows, replies and results show up here',
                        ),
                      ),
                    )
                  : ListView(
                      padding: EdgeInsets.only(
                        bottom:
                            VistaSpace.gutter +
                            MediaQuery.paddingOf(context).bottom,
                      ),
                      children: [
                        if (today.isNotEmpty) head('Today'),
                        for (final e in today) row(e.$2),
                        if (earlier.isNotEmpty) head('Earlier'),
                        for (final e in earlier) row(e.$2),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where every notification's text starts, whatever the row: a note's 40
/// avatar or a call's 36 on the 16 gutter, then the gap that brings either to
/// 64 (design review, 2026-12-03: notes sat at 74 and calls at 60).
const double _textColumn = 64;
const double _noteAvatar = 40;
const double _postAvatar = 36;

/// One notification: who (or what), the sentence, a detail line, the age,
/// and a dot while it's new. Follows get a Follow back button.
class _NoteRow extends StatelessWidget {
  const _NoteRow({
    required this.note,
    required this.unread,
    required this.onTap,
  });

  final Note note;
  final bool unread;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final n = note;
    final icon = switch (n.kind) {
      NoteKind.positions => Icons.account_balance_wallet_outlined,
      NoteKind.calls => Icons.campaign_outlined,
      NoteKind.people => Icons.person_add_alt_1_outlined,
      NoteKind.markets => Icons.show_chart_rounded,
    };
    final followBack =
        !n.real &&
        n.kind == NoteKind.people &&
        n.handle != null &&
        !n.lead.contains(' ');
    return Semantics(
      button: true,
      label: '${unread ? 'Unread. ' : ''}${n.lead}${n.rest}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          // On the gutter, the text at [_textColumn] like a call's row.
          padding: const EdgeInsets.symmetric(
            horizontal: VistaSpace.gutter,
            vertical: 12,
          ),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: VistaColors.hairline)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Who it's from, with what kind of note on their corner.
              SizedBox.square(
                dimension: _noteAvatar,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (n.handle != null)
                      PersonInitial(n.handle!, size: _noteAvatar)
                    else
                      Container(
                        width: _noteAvatar,
                        height: _noteAvatar,
                        decoration: const BoxDecoration(
                          color: VistaColors.surfaceRaised,
                          shape: BoxShape.circle,
                        ),
                      ),
                    Positioned(
                      right: -1,
                      bottom: -1,
                      child: Container(
                        width: 15,
                        height: 15,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: VistaColors.paper,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: VistaColors.background,
                            width: 1,
                          ),
                        ),
                        child: Icon(icon, size: 9, color: VistaColors.ink),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(
                width: _textColumn - VistaSpace.gutter - _noteAvatar,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: n.lead,
                            style: const TextStyle(
                              color: VistaColors.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          TextSpan(
                            text: n.rest,
                            style: const TextStyle(
                              color: VistaColors.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      style: VistaType.bodyDense.copyWith(height: 1.2),
                    ),
                    if (n.detail != null) ...[
                      const SizedBox(height: VistaSpace.xxs),
                      Text(
                        n.detail!,
                        style: VistaType.bodyDense.copyWith(
                          fontWeight: n.detailColor == null
                              ? FontWeight.w500
                              : FontWeight.w600,
                          color: n.detailColor ?? VistaColors.textPrimary,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: VistaSpace.xxs),
                    Text(n.age, style: VistaType.secondary),
                  ],
                ),
              ),
              if (followBack) ...[
                const SizedBox(width: VistaSpace.md),
                ValueListenableBuilder(
                  valueListenable: FollowState.following,
                  builder: (context, following, _) => VistaFollowButton(
                    following: following.contains(n.handle),
                    followLabel: 'Follow back',
                    onPressed: () => FollowState.toggle(n.handle!),
                  ),
                ),
              ] else if (unread) ...[
                const SizedBox(width: VistaSpace.md),
                Padding(
                  padding: const EdgeInsets.only(top: VistaSpace.md),
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: VistaColors.amber,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The inbox's compact call card (Figma 248:4189).
class _PostNote extends StatelessWidget {
  const _PostNote({
    super.key,
    required this.take,
    required this.onCaller,
    required this.onMarket,
    required this.onPosition,
    required this.onJoin,
  });

  final Take take;
  final VoidCallback onCaller;
  final VoidCallback onMarket;
  final VoidCallback onPosition;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final idea = HomeFeed.ideaOf(take);
    final entry = MarketPrices.formatDecimal(idea.callPrice);
    final holding = idea.exitPrice == null ? 'Holding' : 'Closed';
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: VistaColors.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Semantics(
                button: true,
                label: "${take.handle}'s profile",
                onTap: onCaller,
                excludeSemantics: true,
                child: VistaPressable(
                  onTap: onCaller,
                  child: PersonInitial(take.handle, size: _postAvatar),
                ),
              ),
              const SizedBox(
                width: _textColumn - VistaSpace.gutter - _postAvatar,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    VistaPressable(
                      onTap: onMarket,
                      child: Text.rich(
                        TextSpan(
                          text: take.handle,
                          children: [
                            TextSpan(
                              text: '  ${take.age}',
                              style: VistaType.secondary,
                            ),
                          ],
                        ),
                        style: VistaType.bodyDense,
                      ),
                    ),
                    Text('Entry $entry / $holding', style: VistaType.secondary),
                  ],
                ),
              ),
              ModerationMoreButton(handle: take.handle, what: 'call'),
            ],
          ),
          const SizedBox(height: VistaSpace.md),
          Text(take.body, style: VistaType.bodyCalm),
          const SizedBox(height: VistaSpace.md),
          VistaPressable(
            onTap: onPosition,
            child: CallPositionPreview(
              idea: idea,
              inInbox: true,
              leverage: take.call?.leverage,
            ),
          ),
          const SizedBox(height: VistaSpace.sm),
          Row(
            children: [
              TakeAgreeButton(take: take),
              if (take.joined case final joined? when joined > 0) ...[
                const SizedBox(width: VistaSpace.md),
                Flexible(
                  child: Text('$joined joined', style: VistaType.secondary),
                ),
              ],
              const Spacer(),
              // An exited call has nothing left to join.
              if (!(take.call?.exited ?? false))
                VistaJoinPill(side: take.side, onTap: onJoin),
            ],
          ),
        ],
      ),
    );
  }
}

/// Behind a note as it is swiped away: what letting go does.
class _ClearBackground extends StatelessWidget {
  const _ClearBackground();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: VistaColors.surface,
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
      child: Text(
        'Clear',
        style: VistaType.bodyMedium.copyWith(color: VistaColors.textSecondary),
      ),
    );
  }
}
