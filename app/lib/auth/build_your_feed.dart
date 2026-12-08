import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/repositories.dart';
import '../design_system/design_system.dart';
import '../features/account/account_session.dart';
import '../features/assets/assets_repository.dart';
import '../features/market/trader_market_mock.dart';
import '../features/markets/markets_mock.dart';
import '../features/people/follow_state.dart';
import '../features/people/traders_repository.dart';
import '../features/people/traders_session.dart';
import '../scenario/scenario.dart';
import 'auth_session.dart';
import 'auth_step.dart';
import 'auth_widgets.dart';
import 'onboarding_steps.dart';

/// How far a signed-in user has got through onboarding, for the part the
/// Gateway doesn't record yet: the account's `onboardingStep` doesn't move
/// on when the feed is built (2026-10-24), so for now this lasts the
/// session; sign out and back in and the feed step shows again.
abstract final class OnboardingProgress {
  /// "Build your feed" is done.
  static final feedBuilt = ValueNotifier<bool>(false);

  /// "Add funds" is behind: a deposit opened, or skipped.
  static final fundsDone = ValueNotifier<bool>(false);

  /// The deposit sheet was opened on "Add funds" (not that money arrived).
  static final openedDeposit = ValueNotifier<bool>(false);

  /// "You're in" has been seen: sign-up is over.
  static final welcomed = ValueNotifier<bool>(false);

  static void reset() {
    feedBuilt.value = false;
    fundsDone.value = false;
    openedDeposit.value = false;
    welcomed.value = false;
  }
}

/// Says only what the picks do. A part reaches the account only when its
/// Gateway route is on (`API_STAGED`); otherwise it lives in memory and is
/// gone when the app closes. Nothing here promises what Home will show.
@visibleForTesting
String feedSubtitle({required bool marketsLive, required bool tradersLive}) {
  const lost =
      'not saved to your account yet and are lost when you close '
      'the app';
  if (marketsLive && tradersLive) {
    return 'Follow markets and traders. Your picks are saved to your '
        'account. You can change this anytime.';
  }
  if (!marketsLive && !tradersLive) {
    return 'Follow markets and traders to start with. Your picks are $lost.';
  }
  return marketsLive
      ? 'Your markets are saved to your account. Traders you follow are '
            '$lost.'
      : 'Your markets are $lost. Traders you follow are saved to your '
            'account.';
}

/// Onboarding 2 of 4 (Figma 1757:1209, 1757:1098): follow at least
/// [minMarkets] markets, and any traders, so Home opens on calls the user
/// cares about. Markets are chips, a tap each; traders are the app's person
/// rows with its Follow button. Continue stays pinned under the list.
///
/// Wired to the client contract, so each part goes live with its
/// `API_STAGED` feature and the demo's data stands in until then:
///
/// - markets: `GET /v1/assets` ([Repositories.assets]), saved together on
///   Continue with `PUT /v1/accounts/me/markets`, which also enforces the
///   minimum; the demo's starred assets (Explore's Favorites) follow suit;
/// - traders to suggest: `GET /v1/social/suggestions`
///   ([Repositories.traders]) with each one's reason, or the demo's traders;
///   a live list that's empty or fails leaves the section out rather than
///   filling it with made-up names;
/// - trader follows: `PUT /v1/traders/{id}/follow` for each one picked, or
///   the demo's follow list ([FollowState]).
///
/// Nothing starts picked or followed: this is a new account. Picks stay on
/// the page until Continue.
class BuildYourFeedScreen extends StatefulWidget {
  const BuildYourFeedScreen({super.key, this.suggestedTraders, this.session});

  /// Signed in, so Log out is offered (the gate passes it). Null in the
  /// screen's own tests.
  final AuthSession? session;

  /// Who to suggest, for tests; otherwise the Gateway's suggestions when
  /// traders are live, else the demo's traders.
  final List<Suggestion>? suggestedTraders;

  /// The Gateway's minimum (MoonPay spec, step 4).
  static const minMarkets = 3;

  /// Chips shown before "Show all markets".
  static const firstMarkets = 12;

  /// The demo's traders, less the viewer's own market, with their call
  /// counts.
  static List<Suggestion> get demoTraders => [
    for (final t in MarketsMock.traders)
      if (t.id != TraderMarketMock.own)
        (id: t.id, handle: t.id, detail: t.subline),
  ].take(5).toList();

  /// A live suggestion as a row: the reason when the app can word it, else
  /// the 7-day return.
  static Suggestion fromPerson(PersonToKnow p) {
    // Rounded as the decimal the Gateway sent; a double reads 0.15 as 0.1.
    final pct = p.returnPct.value;
    return (
      id: p.trader.traderId,
      handle: p.trader.handle,
      detail: p.reason ?? '${signedPctOf(pct)} this week',
    );
  }

  @override
  State<BuildYourFeedScreen> createState() => _BuildYourFeedScreenState();
}

/// A trader to suggest: [id] is what following uses (a trader id live, the
/// handle in the demo); [detail] is the line under the name.
typedef Suggestion = ({String id, String handle, String detail});

class _BuildYourFeedScreenState extends State<BuildYourFeedScreen> {
  List<AssetSummary>? _markets;
  bool _failed = false;
  bool _showAll = false;
  final _picked = <String>{};
  final _followed = <String>{};
  bool _saving = false;
  String? _error;

  /// Null while the Gateway's suggestions load.
  List<Suggestion>? _traders;

  /// The demo's coin glyphs, by symbol; other markets get a lettered disc.
  static final _icons = {for (final a in MarketsMock.assets) a.id: a.rowIcon};

  @override
  void initState() {
    super.initState();
    _load();
    _loadTraders();
  }

  Future<void> _loadTraders() async {
    final given = widget.suggestedTraders;
    if (given != null || !Repositories.tradersLive) {
      _traders = given ?? BuildYourFeedScreen.demoTraders;
      return;
    }
    try {
      final people = await Repositories.traders.peopleToKnow();
      if (!mounted) return;
      setState(() {
        _traders = [
          for (final p in people.take(maxTraders))
            if (!p.trader.isFollowedByMe) BuildYourFeedScreen.fromPerson(p),
        ];
      });
    } catch (e) {
      // Optional: a missing list just leaves the section out.
      debugPrint('BuildYourFeed suggestions: $e');
      if (mounted) setState(() => _traders = const []);
    }
  }

  /// Rows in the traders section.
  static const maxTraders = 8;

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final page = await Repositories.assets.list(limit: 50);
      if (mounted) setState(() => _markets = page.items);
    } catch (e) {
      debugPrint('BuildYourFeed markets: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _toggle(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      _picked.contains(id) ? _picked.remove(id) : _picked.add(id);
      _error = null;
    });
  }

  void _toggleTrader(String id) => setState(
    () => _followed.contains(id) ? _followed.remove(id) : _followed.add(id),
  );

  Future<void> _continue() async {
    if (_picked.length < BuildYourFeedScreen.minMarkets || _saving) return;
    setState(() => _saving = true);
    // A sign-out or a switch of user while the picks are out must not mark the
    // next person's feed as done.
    final generation = AccountSession.generation;
    try {
      final ids = [
        for (final m in _markets!)
          if (_picked.contains(m.assetId)) m.assetId,
      ];
      await Repositories.assets.replaceFollowed(ids);
      if (Repositories.tradersLive) {
        await Future.wait([
          for (final id in _followed) Repositories.traders.follow(id),
        ]);
        if (generation != AccountSession.generation) return;
        // The follow lists read what the follows just changed.
        if (_followed.isNotEmpty) unawaited(TradersSession.refresh());
      } else {
        if (generation != AccountSession.generation) return;
        // A new account follows exactly who was picked here.
        FollowState.following.value = Set.unmodifiable(_followed);
      }
      // Explore's Favorites rail, in the order they appear here.
      Scenario.favoriteAssets.value = List.unmodifiable([
        for (final m in _markets!)
          if (_picked.contains(m.assetId)) m.symbol,
      ]);
      OnboardingProgress.feedBuilt.value = true;
    } catch (e) {
      debugPrint('BuildYourFeed follow: $e');
      if (mounted) {
        setState(() => _error = "Couldn't save your picks. Try again.");
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final picked = _picked.length;
    final ready = picked >= BuildYourFeedScreen.minMarkets;
    return AuthStep(
      // The account exists by now; there's nothing to go back to.
      canPop: false,
      pinFooter: true,
      leading: switch (widget.session) {
        final s? => AuthTopLink('Log out', onTap: () => LogOut.run(s)),
        null => const SizedBox.shrink(),
      },
      progress: OnboardingSteps.feed,
      trailing: const OnboardingStepCount(OnboardingSteps.feed),
      title: 'Build your feed',
      subtitle: Text(
        feedSubtitle(
          marketsLive: Repositories.assetsLive,
          tradersLive: Repositories.tradersLive,
        ),
        style: _subtitle,
      ),
      fields: [
        _SectionHeader(
          'Markets',
          note: ready ? '$picked picked' : 'Pick at least 3',
          noteColor: ready ? VistaColors.accent : VistaColors.textMuted,
        ),
        const SizedBox(height: VistaSpace.xl),
        ..._marketChips(),
        if (_traders?.isNotEmpty ?? false) ...[
          const SizedBox(height: VistaSpace.sectionLg),
          const _SectionHeader('Traders', note: 'Optional'),
          const SizedBox(height: VistaSpace.xs),
          Text('Popular callers on Vista.', style: _small),
          const SizedBox(height: VistaSpace.xs),
          Column(
            children: [
              for (final (i, t) in _traders!.indexed) ...[
                if (i > 0)
                  const Divider(
                    height: 1,
                    thickness: 1,
                    indent: 52,
                    color: VistaColors.hairline,
                  ),
                VistaPersonRow(
                  gutter: 0,
                  name: t.handle,
                  stats: t.detail,
                  trailing: VistaFollowButton(
                    following: _followed.contains(t.id),
                    onPressed: _saving ? () {} : () => _toggleTrader(t.id),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
      footer: [
        if (_error != null) ...[
          AuthErrorLine(_error!),
          const SizedBox(height: VistaSpace.md),
        ],
        Text(
          _summary(picked, _followed.length),
          textAlign: TextAlign.center,
          style: _small.copyWith(color: VistaColors.textSecondary),
        ),
        const SizedBox(height: VistaSpace.xl),
        AuthButton(
          label: 'Continue',
          color: VistaColors.accent,
          foreground: VistaColors.onAccent,
          busy: _saving,
          onTap: ready && !_saving ? _continue : null,
        ),
      ],
    );
  }

  static String _summary(int markets, int traders) {
    const min = BuildYourFeedScreen.minMarkets;
    if (markets == 0) return 'Pick $min markets to continue';
    if (markets < min) return 'Pick ${min - markets} more to continue';
    final m = '$markets market${markets == 1 ? '' : 's'}';
    if (traders == 0) return m;
    return '$m and $traders trader${traders == 1 ? '' : 's'}';
  }

  List<Widget> _marketChips() {
    final markets = _markets;
    if (markets == null) {
      return [
        if (_failed)
          Row(
            children: [
              Expanded(child: Text("Couldn't load markets.", style: _small)),
              _TextLink('Try again', onTap: _load),
            ],
          )
        else
          const SizedBox(
            height: 44,
            child: Center(
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: VistaColors.accent,
                ),
              ),
            ),
          ),
      ];
    }
    final shown = _showAll
        ? markets
        : markets.take(BuildYourFeedScreen.firstMarkets).toList();
    return [
      Wrap(
        spacing: VistaSpace.md,
        runSpacing: VistaSpace.md,
        children: [
          for (final m in shown)
            _MarketChip(
              symbol: m.symbol,
              icon: _icons[m.symbol],
              on: _picked.contains(m.assetId),
              onTap: _saving ? null : () => _toggle(m.assetId),
            ),
        ],
      ),
      if (!_showAll && markets.length > shown.length) ...[
        const SizedBox(height: VistaSpace.xs),
        Align(
          alignment: Alignment.centerLeft,
          child: _TextLink(
            'Show all markets',
            onTap: () => setState(() => _showAll = true),
          ),
        ),
      ],
    ];
  }
}

/// A section title with a note on the right ("Pick at least 3").
class _SectionHeader extends StatelessWidget {
  const _SectionHeader(
    this.title, {
    required this.note,
    this.noteColor = VistaColors.textMuted,
  });

  final String title;
  final String note;
  final Color noteColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(title, style: VistaType.headline),
          ),
        ),
        Text(note, style: VistaType.bodyMedium.copyWith(color: noteColor)),
      ],
    );
  }
}

/// A market to follow: coin, ticker, and a tick when picked. Picked, it
/// takes the accent's tint and outline.
class _MarketChip extends StatelessWidget {
  const _MarketChip({
    required this.symbol,
    required this.icon,
    required this.on,
    required this.onTap,
  });

  final String symbol;
  final String? icon;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: on,
      label: 'Follow $symbol',
      excludeSemantics: true,
      child: VistaPressable(
        scale: 0.95,
        onTap: onTap,
        child: AnimatedContainer(
          duration: VistaMotion.state,
          height: 44,
          padding: const EdgeInsets.only(left: 8, right: 14),
          decoration: BoxDecoration(
            color: on ? VistaColors.accentTint : VistaColors.surface,
            borderRadius: BorderRadius.circular(VistaRadius.pill),
            border: Border.all(
              color: on ? VistaColors.accent : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null)
                VistaIcon(icon!, size: 24)
              else
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: VistaColors.surfaceRaised,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    symbol.characters.first,
                    style: VistaType.labelStrong.copyWith(
                      color: VistaColors.textSecondary,
                    ),
                  ),
                ),
              const SizedBox(width: VistaSpace.md),
              Text(symbol, style: VistaType.subhead),
              // The tick's room is always there and only its opacity
              // changes, so picking a chip never widens it and pushes the
              // next one out from under the finger (seen 2026-11-19).
              const SizedBox(width: VistaSpace.sm),
              AnimatedOpacity(
                opacity: on ? 1 : 0,
                duration: VistaMotion.state,
                child: const Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: VistaColors.accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A text link with a 44pt-tall target.
class _TextLink extends StatelessWidget {
  const _TextLink(this.label, {required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: VistaPressable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Text(
            label,
            style: _small.copyWith(
              color: VistaColors.accent,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

final _subtitle = VistaType.rowRegular.copyWith(
  color: VistaColors.textSecondary,
  height: 1.35,
);

final _small = VistaType.bodyRegular.copyWith(color: VistaColors.textMuted);
