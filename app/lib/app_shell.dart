import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'core/tab_reselect.dart';
import 'design_system/design_system.dart';
import 'features/home/home_screen.dart';
import 'features/people/people_screen.dart';
import 'features/markets/explore_screen.dart';
import 'features/portfolio/portfolio_screen.dart';
import 'features/simulation/simulation_indicator.dart';
import 'features/assets/live_assets.dart';

/// Top-level tabs with the floating capsule nav. Tabs keep their state while
/// hidden.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  /// The selected tab, so a sheet anywhere can switch it (View in
  /// Portfolio).
  static final tab = ValueNotifier<int>(0);
  static const home = 0;
  static const explore = 1;
  static const people = 2;
  static const portfolio = 3;

  /// Back to the app's root, on the People tab: where the empty Following
  /// feed's "Find people" leads.
  static void showPeople(BuildContext context) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    tab.value = people;
  }

  /// Back to the app's root, on the Explore tab: where an empty list's
  /// "Explore markets" leads.
  static void showExplore(BuildContext context) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    tab.value = explore;
  }

  static void showTraderMarkets(BuildContext context) {
    showExplore(context);
    ExploreScreen.openTraderBoard();
  }

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _home = AppShell.home;
  static const _explore = AppShell.explore;
  static const _portfolio = AppShell.portfolio;

  static const _navItems = [
    VistaNavItem(label: 'Home', asset: VistaAssets.navHome),
    VistaNavItem(label: 'Explore', asset: VistaAssets.navExplore),
    VistaNavItem(label: 'People', asset: VistaAssets.navPeople),
    VistaNavItem(label: 'Account', asset: VistaAssets.navPortfolio),
  ];

  /// Opening tab; `--dart-define=START_TAB=portfolio` opens on Portfolio
  /// (handy for screenshots and recording the demo).
  int get _tab => AppShell.tab.value;

  @override
  void initState() {
    super.initState();
    AppShell.tab
      ..value = const String.fromEnvironment('START_TAB') == 'portfolio'
          ? _portfolio
          : _home
      ..addListener(_onTab);
  }

  void _onTab() => setState(() {});

  @override
  void dispose() {
    AppShell.tab.removeListener(_onTab);
    _people.dispose();
    _account.dispose();
    super.dispose();
  }

  void _notBuilt(String what) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$what — not in the demo yet')));
  }

  /// People's and Account's lists scroll on these (they use the primary
  /// controller), so a re-tap can take them to the top.
  final _people = ScrollController();
  final _account = ScrollController();

  void _toTop(ScrollController c) {
    // One list on it, scrolled down: anything else has no single top.
    if (c.positions.length != 1 || c.offset <= 0) return;
    if (MediaQuery.disableAnimationsOf(context)) return c.jumpTo(0);
    c.animateTo(0, duration: VistaMotion.sheetIn, curve: VistaMotion.sheet);
  }

  void _select(int i) {
    // The open tab again: back to its top (MOBILE_INTERACTIONS re-tap).
    if (i == _tab) {
      TabReselect.tap(i);
      if (i == AppShell.people) _toTop(_people);
      if (i == _portfolio) _toTop(_account);
      return;
    }
    // Opening Explore chooses its venues afresh.
    if (i == _explore && i != _tab) LiveAssets.start();
    AppShell.tab.value = i;
  }

  /// Bottom dock timing: the nav stepping aside for the keyboard.
  static const _dock = Duration(milliseconds: 360);
  static const Curve _dockCurve = Cubic(0.2, 0, 0, 1);

  /// How far above the nav's room the fade behind it begins.
  static const double _scrimRise = VistaSpace.section;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    // The nav floats over the tabs with nothing behind it. Tabs are told how
    // much room it takes at the bottom (as safe-area padding) so fixed
    // content keeps clear while lists scroll beneath it.
    // With the simulation pill (browser demo), the nav clears the whole
    // bottom inset: the pill's strip sits just above the home indicator.
    // Without it (the phone app), the nav sinks 12pt into the inset like an
    // iOS tab bar, and keeps a 10pt margin on phones with no inset.
    final pill =
        context.findAncestorWidgetOfExactType<SimulationIndicator>() != null;
    final navBottom = pill
        ? bottomInset + VistaSpace.lg
        : math.max(bottomInset - 12, VistaSpace.lg);
    final navSpace = typing
        ? 0.0
        : VistaSize.navBar + VistaSpace.sm + navBottom;
    final media = MediaQuery.of(context);
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: MediaQuery(
              data: media.copyWith(
                padding: media.padding.copyWith(bottom: navSpace),
                viewPadding: media.viewPadding.copyWith(bottom: navSpace),
              ),
              child: _FadeThroughStack(
                index: _tab,
                children: [
                  HomeScreen(
                    visible: _tab == _home,
                    onNotBuilt: _notBuilt,
                    onExplore: () => _select(_explore),
                  ),
                  const ExploreScreen(),
                  PrimaryScrollController(
                    controller: _people,
                    child: PeopleScreen(onNotBuilt: _notBuilt),
                  ),
                  PrimaryScrollController(
                    controller: _account,
                    child: PortfolioScreen(onNotBuilt: _notBuilt),
                  ),
                ],
              ),
            ),
          ),
          // A fade from clear to the page behind the nav, so rows passing
          // under the floating pill go quiet rather than showing through
          // its edges (design review, 2026-12-03). Taps pass through it.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: navSpace + _scrimRise,
            child: IgnorePointer(
              child: AnimatedOpacity(
                duration: _dock,
                curve: _dockCurve,
                opacity: typing ? 0 : 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        VistaColors.background.withValues(alpha: 0),
                        VistaColors.background.withValues(alpha: .85),
                        VistaColors.background,
                      ],
                      stops: const [0, .45, 1],
                    ),
                  ),
                ),
              ),
            ),
          ),
          // While typing (the bottom search on Explore) the nav
          // steps aside so the field sits right on the keyboard. One nav for
          // every tab, so it never moves between parents (its sliding pill
          // keeps animating).
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AnimatedSlide(
              duration: _dock,
              curve: _dockCurve,
              offset: typing ? const Offset(0, 1.5) : Offset.zero,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  VistaSpace.gutter,
                  VistaSpace.sm,
                  VistaSpace.gutter,
                  navBottom,
                ),
                child: VistaBottomNav(
                  items: _navItems,
                  selectedIndex: _tab,
                  onChanged: _select,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tabs that keep their state, switched with a fade-through: the outgoing
/// page fades out quickly, then the incoming one fades in while growing
/// from 97% to full size. Only the current tab takes input and runs
/// animations; the others stay mounted but offstage.
class _FadeThroughStack extends StatefulWidget {
  const _FadeThroughStack({required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<_FadeThroughStack> createState() => _FadeThroughStackState();
}

class _FadeThroughStackState extends State<_FadeThroughStack>
    with SingleTickerProviderStateMixin {
  /// Out takes the first 35%, in the rest (Material's 90 / 210 ms split).
  static const double _outShare = 0.35;

  late final AnimationController _switch = AnimationController(
    vsync: this,
    duration: VistaMotion.tab,
    value: 1,
  );
  int? _outgoing;

  @override
  void didUpdateWidget(_FadeThroughStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      // Reduce Motion: the new tab is simply there (MOBILE_INTERACTIONS §6).
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
        _outgoing = null;
        _switch.value = 1;
        return;
      }
      _outgoing = old.index;
      _switch.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _switch.dispose();
    _switchRunning.dispose();
    super.dispose();
  }

  // Opacity and scale per role, driven straight off the switch.
  late final Animation<double> _in = _switch.drive(
    CurveTween(curve: const Interval(_outShare, 1, curve: Curves.easeOutCubic)),
  );
  late final Animation<double> _out = _switch.drive(
    Tween<double>(begin: 1, end: 0).chain(
      CurveTween(curve: const Interval(0, _outShare, curve: Curves.easeIn)),
    ),
  );
  late final Animation<double> _grow = _switch.drive(
    Tween<double>(begin: 0.97, end: 1).chain(
      CurveTween(
        curve: const Interval(_outShare, 1, curve: Curves.easeOutCubic),
      ),
    ),
  );
  static const _hidden = AlwaysStoppedAnimation<double>(0);
  static const _full = AlwaysStoppedAnimation<double>(1);

  @override
  Widget build(BuildContext context) {
    // Rebuilds only when a switch starts or ends (to show or hide the
    // outgoing page); the fades themselves run in the transitions.
    return ValueListenableBuilder(
      valueListenable: _switchRunning,
      builder: (context, switching, _) => Stack(
        fit: StackFit.expand,
        children: [
          for (var i = 0; i < widget.children.length; i++)
            _page(
              i,
              current: i == widget.index,
              leaving: switching && i == _outgoing,
            ),
        ],
      ),
    );
  }

  late final _switchRunning = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _switch.addStatusListener(
      (status) => _switchRunning.value = status == AnimationStatus.forward,
    );
  }

  Widget _page(int i, {required bool current, required bool leaving}) {
    // Same wrappers for every page, always, so no page loses its state.
    return Offstage(
      offstage: !current && !leaving,
      child: TickerMode(
        enabled: current,
        child: IgnorePointer(
          ignoring: !current,
          child: FadeTransition(
            opacity: current
                ? _in
                : leaving
                ? _out
                : _hidden,
            child: ScaleTransition(
              scale: current ? _grow : _full,
              child: widget.children[i],
            ),
          ),
        ),
      ),
    );
  }
}
