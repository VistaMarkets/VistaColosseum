import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:image_picker/image_picker.dart';

import '../../app_shell.dart';
import '../../design_system/design_system.dart';
import '../profile/edit_profile_screen.dart';
import '../../scenario/scenario.dart';
import '../account/account_state.dart';
import '../market/market_mock.dart';
import '../market/your_market_screen.dart';
import '../share/share_actions.dart';
import 'make_market_mock.dart';

/// Make a market: create (248:4393), before you list (439:4405), then
/// the success screen (439:4468). Creating lists the market on [AccountState]; nothing is
/// actually listed, minted or signed.
class MakeMarketFlow extends StatefulWidget {
  const MakeMarketFlow({super.key});

  static Route<void> route() => MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => const MakeMarketFlow(),
  );

  @override
  State<MakeMarketFlow> createState() => _MakeMarketFlowState();
}

enum _Step { create, consent, live }

class _MakeMarketFlowState extends State<MakeMarketFlow> {
  _Step _step = _Step.create;

  /// The last step change went back (consent → create).
  bool _back = false;
  final _ticker = TextEditingController(text: AccountState.ticker.value);
  final _pitch = TextEditingController(text: MakeMarketMock.defaultPitch);
  final _agreed = List<bool>.filled(MakeMarketMock.consents.length + 1, false);

  /// The new market's cap, read once when it is listed: what the live
  /// step shows, unchanged by a later reset.
  late final int _capCents;

  @override
  void initState() {
    super.initState();
    _ticker.addListener(() => setState(() {}));
    _pitch.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _ticker.dispose();
    _pitch.dispose();
    super.dispose();
  }

  String get _symbol => _ticker.text;
  bool get _taken => MakeMarketMock.taken.contains(_symbol);
  bool get _tickerOk => _symbol.length >= 2 && !_taken;

  void _create() {
    // Listed once: the consent step's Create stays tappable while it fades.
    if (_step == _Step.live) return;
    // Simulated: records the market in app state only.
    AccountState.listMarket(_symbol);
    // listMarket has just set hasMarket and listedAt, so there is a cap.
    _capCents = Scenario.ownCapCents!;
    setState(() {
      _back = false;
      _step = _Step.live;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step != _Step.consent,
      onPopInvokedWithResult: (didPop, _) {
        // canPop lags a build: a back in Create's frame must not rewind.
        if (!didPop && _step == _Step.consent) {
          setState(() {
            _back = true;
            _step = _Step.create;
          });
        }
      },
      child: Scaffold(
        body: AnimatedSwitcher(
          duration: VistaMotion.swap,
          switchInCurve: Curves.easeOutCubic,
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween(
                // Forward steps arrive from the right; going back, from the
                // left.
                begin: Offset(_back ? -0.08 : 0.08, 0),
                end: Offset.zero,
              ).animate(anim),
              child: child,
            ),
          ),
          child: switch (_step) {
            _Step.create => _createStep(),
            _Step.consent => _consentStep(),
            _Step.live => _liveStep(),
          },
        ),
      ),
    );
  }

  // ─── Shared pieces ────────────────────────────────────────────────────

  Widget _topBar({
    required String title,
    required bool close,
    required VoidCallback onLeading,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: VistaSpace.xs),
      child: Row(
        children: [
          close
              ? VistaGlyphButton(
                  glyph: '×',
                  size: 17,
                  semanticLabel: 'Close',
                  onPressed: onLeading,
                )
              : VistaIconButton(
                  asset: VistaAssets.back,
                  semanticLabel: 'Back',
                  iconSize: VistaSize.icon,
                  onPressed: onLeading,
                ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: VistaType.tab,
            ),
          ),
          const SizedBox.square(dimension: VistaSize.tapTarget),
        ],
      ),
    );
  }

  Widget _footer(List<Widget> children) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        VistaSpace.md,
        VistaSpace.gutter,
        MediaQuery.viewInsetsOf(context).bottom > 0
            ? VistaSpace.md
            : bottomInset + VistaSpace.gutter,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  // ─── 1 · Create ───────────────────────────────────────────────────────

  Widget _createStep() {
    const gap = SizedBox(height: VistaSpace.xxl);
    return SafeArea(
      key: const ValueKey(_Step.create),
      bottom: false,
      child: Column(
        children: [
          _topBar(
            title: 'Make a market',
            close: true,
            onLeading: () => Navigator.of(context).maybePop(),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4, bottom: 10),
            child: VistaStepDots(count: 3, index: 0),
          ),
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.symmetric(
                horizontal: VistaSpace.gutter,
              ),
              children: [
                _previewCard(),
                gap,
                _tickerField(),
                // The suggestion chips' 44 tap boxes already hold the
                // [_chipSlack] under each pill, so the gap shrinks by it.
                const SizedBox(height: VistaSpace.xxl - _chipSlack),
                Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: VistaColors.surface,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  // Label over value, as the pitch field below it.
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Name',
                        style: VistaType.bodyMedium.copyWith(
                          color: VistaColors.textMuted,
                        ),
                      ),
                      Text(MakeMarketMock.name, style: VistaType.subhead),
                    ],
                  ),
                ),
                gap,
                _pitchField(),
                gap,
              ],
            ),
          ),
          _footer([
            Text(
              'Free to create · nothing is minted',
              textAlign: TextAlign.center,
              style: VistaType.chip.copyWith(
                fontWeight: FontWeight.w500,
                color: VistaColors.textSecondary,
              ),
            ),
            const SizedBox(height: VistaSpace.lg),
            VistaPrimaryButton(
              label: 'Continue with \$$_symbol',
              trailing: '→',
              height: 52,
              action: true,
              enabled: _tickerOk,
              onPressed: () {
                FocusScope.of(context).unfocus();
                // A no-op once listed: this Continue stays tappable while
                // the step fades out.
                if (_step == _Step.create) {
                  setState(() {
                    _back = false;
                    _step = _Step.consent;
                  });
                }
              },
            ),
          ]),
        ],
      ),
    );
  }

  /// The same illustrated preview opens and closes the listing flow.
  Widget _previewCard({bool listed = false}) {
    final initial = _symbol.isEmpty ? '?' : _symbol[0];
    return ClipRRect(
      borderRadius: BorderRadius.circular(VistaRadius.sheet),
      child: ColoredBox(
        color: VistaColors.surface,
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                VistaAssets.marketListingMountains,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
              ),
            ),
            Container(
              constraints: const BoxConstraints(minHeight: 235),
              padding: const EdgeInsets.fromLTRB(16, 44, 16, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(child: _marketImage(initial, listed: listed)),
                  const SizedBox(height: VistaSpace.md),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '\$$_symbol',
                      style: VistaType.display.copyWith(letterSpacing: -1),
                    ),
                  ),
                  const SizedBox(height: VistaSpace.xl),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 292),
                      child: Text(
                        _pitch.text,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: VistaType.rowMedium.copyWith(
                          color: VistaColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Choose a photo for the market, or go back to your profile photo.
  Future<void> _changePicture() async {
    final choice = await showVistaSheet<String>(
      context,
      builder: (_) => const _PictureSheet(),
    );
    if (choice == null || !mounted) return;
    if (choice == 'profile') {
      ProfileEdits.marketPhoto.value = null;
      return;
    }
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        imageQuality: 85,
      );
      if (picked != null) ProfileEdits.marketPhoto.value = picked.path;
    } on PlatformException {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Allow photo access in Settings to pick a photo'),
          ),
        );
    }
  }

  /// A picked market photo, the profile photo, or the ticker's initial.
  Widget _marketImage(String initial, {required bool listed}) {
    const size = 76.0;
    final badge = Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: listed ? VistaColors.highlighter : VistaColors.surfaceRaised,
        shape: BoxShape.circle,
        border: Border.all(color: VistaColors.background, width: 2),
      ),
      child: listed
          ? const Icon(Icons.check_rounded, size: 16, color: VistaColors.ink)
          : const VistaIcon(VistaAssets.editProfileCamera, size: 16),
    );
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: ListenableBuilder(
              listenable: Listenable.merge([
                ProfileEdits.photo,
                ProfileEdits.marketPhoto,
              ]),
              builder: (context, _) {
                final file =
                    ProfileEdits.marketPhoto.value ?? ProfileEdits.photo.value;
                return ClipOval(
                  child: file == null
                      ? ColoredBox(
                          color: VistaColors.surfaceRaised,
                          child: Center(
                            child: Text(initial, style: VistaType.titleCalm),
                          ),
                        )
                      : Image.file(File(file), fit: BoxFit.cover),
                );
              },
            ),
          ),
          if (listed)
            Positioned(right: 0, bottom: 0, child: badge)
          else
            Positioned(
              right: -VistaSpace.md,
              bottom: -VistaSpace.md,
              child: Semantics(
                button: true,
                label: 'Change market picture',
                onTap: _changePicture,
                excludeSemantics: true,
                child: VistaPressable(
                  onTap: _changePicture,
                  child: SizedBox.square(
                    dimension: VistaSize.tapTarget,
                    child: Center(child: badge),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tickerField() {
    final (status, statusColor) = _symbol.length < 2
        ? ('2–8 letters', VistaColors.textSecondary)
        : _taken
        ? ('× Taken', VistaColors.short)
        : ('✓ Available', VistaColors.long);
    final big = VistaType.displaySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('Ticker', style: VistaType.body),
            const Spacer(),
            Text(status, style: VistaType.chip.copyWith(color: statusColor)),
          ],
        ),
        const SizedBox(height: VistaSpace.md),
        Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
          // A plain box; outlined red only when the ticker is taken.
          decoration: BoxDecoration(
            color: VistaColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: _taken
                ? Border.all(color: VistaColors.short, width: 1.5)
                : null,
          ),
          child: Row(
            children: [
              Text('\$', style: big.copyWith(color: VistaColors.highlighter)),
              const SizedBox(width: VistaSpace.xxs),
              Expanded(
                child: TextField(
                  controller: _ticker,
                  style: big,
                  cursorColor: VistaColors.accent,
                  cursorWidth: 2,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                    LengthLimitingTextInputFormatter(MakeMarketMock.maxTicker),
                    TextInputFormatter.withFunction(
                      (_, v) => v.copyWith(text: v.text.toUpperCase()),
                    ),
                  ],
                  decoration: const InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                  ),
                ),
              ),
              Text(
                '${_symbol.length}/${MakeMarketMock.maxTicker}',
                style: VistaType.chip.copyWith(
                  color: VistaColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        // No spacer: each chip's 44 tap box holds the 8 above its pill.
        Wrap(
          spacing: VistaSpace.md,
          children: [
            for (final s in MakeMarketMock.suggestions)
              Semantics(
                button: true,
                selected: s == _symbol,
                label: 'Use \$$s',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _ticker.text = s,
                  // A 28 pill in a 44 tap box (the bar in
                  // COMPETITIVE_STANDARD §4); the pill looks the same.
                  child: SizedBox(
                    height: VistaSize.tapTarget,
                    child: Center(widthFactor: 1, child: _suggestionPill(s)),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _suggestionPill(String s) => Container(
    height: _chipPill,
    padding: const EdgeInsets.symmetric(horizontal: 10),

    decoration: BoxDecoration(
      color: s == _symbol ? VistaColors.textPrimary : VistaColors.surfaceRaised,
      borderRadius: BorderRadius.circular(VistaRadius.pill),
    ),
    // Centre the label without filling the Wrap's width.
    child: Center(
      widthFactor: 1,
      child: Text(
        '\$$s',
        style: VistaType.chip.copyWith(
          fontWeight: FontWeight.w700,
          color: s == _symbol ? VistaColors.ink : VistaColors.textPrimary,
        ),
      ),
    ),
  );

  /// A suggestion pill's height, and what its 44 tap box adds above and
  /// below it.
  static const double _chipPill = 28;
  static const double _chipSlack = (VistaSize.tapTarget - _chipPill) / 2;

  Widget _pitchField() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'One-line pitch',
                style: VistaType.chip.copyWith(
                  fontWeight: FontWeight.w500,
                  color: VistaColors.textMuted,
                ),
              ),
              const Spacer(),
              Text(
                '${_pitch.text.length}/${MakeMarketMock.maxPitch}',
                style: VistaType.label.copyWith(
                  fontWeight: FontWeight.w500,
                  color: VistaColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: VistaSpace.xs),
          TextField(
            controller: _pitch,
            maxLines: null,
            style: VistaType.subhead.copyWith(fontWeight: FontWeight.w500),
            cursorColor: VistaColors.accent,
            inputFormatters: [
              LengthLimitingTextInputFormatter(MakeMarketMock.maxPitch),
            ],
            decoration: const InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
            ),
          ),
        ],
      ),
    );
  }

  // ─── 2 · Before you list ──────────────────────────────────────────────

  Widget _consentStep() {
    final t = '\$$_symbol';
    Widget side(String arrow, Color c, String title, String sub) => Expanded(
      child: Container(
        constraints: const BoxConstraints(minHeight: 110),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: VistaColors.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(arrow, style: VistaType.headline.copyWith(color: c)),
            const SizedBox(height: VistaSpace.sm),
            Text(title, style: VistaType.rowStrong),
            const SizedBox(height: VistaSpace.sm),
            Text(
              sub,
              style: VistaType.chip.copyWith(
                fontWeight: FontWeight.w500,
                color: VistaColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
    final link = VistaType.bodyMedium.copyWith(
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
    );

    return SafeArea(
      key: const ValueKey(_Step.consent),
      bottom: false,
      child: Column(
        children: [
          _topBar(
            title: 'Before you list',
            close: false,
            // A no-op once listed: this Back stays tappable while the
            // step fades out.
            onLeading: () {
              if (_step == _Step.consent) {
                setState(() {
                  _back = true;
                  _step = _Step.create;
                });
              }
            },
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4, bottom: 8),
            child: VistaStepDots(count: 3, index: 1),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                VistaSpace.gutter,
                4,
                VistaSpace.gutter,
                VistaSpace.gutter,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Your market has two sides',
                    style: VistaType.titleDense,
                  ),
                  const SizedBox(height: VistaSpace.lg),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        side(
                          '▲',
                          VistaColors.long,
                          'Some will buy $t',
                          'betting your price rises',
                        ),
                        const SizedBox(width: VistaSpace.md),
                        side(
                          '▼',
                          VistaColors.short,
                          'Some will short $t',
                          'betting your price falls',
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'You earn ${YourMarketMock.creatorSharePct}% of the '
                      'fees from both',
                      textAlign: TextAlign.center,
                      style: VistaType.rowStrong,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: VistaSpace.gutter,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: VistaColors.surface,
                      borderRadius: BorderRadius.circular(VistaRadius.card),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(
                                color: VistaColors.surfaceRaised,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                _symbol.isEmpty ? '?' : _symbol[0],
                                style: VistaType.chip.copyWith(
                                  color: VistaColors.textPrimary.withValues(
                                    alpha: 0.8,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: VistaSpace.lg),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t,
                                    style: VistaType.subhead.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    MakeMarketMock.name,
                                    style: VistaType.label.copyWith(
                                      fontWeight: FontWeight.w500,
                                      color: VistaColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              'TERMS',
                              style: VistaType.labelStrong.copyWith(
                                color: VistaColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: VistaSpace.md),
                        SizedBox(
                          height: 1,
                          child: SvgPicture.asset(
                            VistaAssets.termsDashedLine,
                            fit: BoxFit.fill,
                          ),
                        ),
                        const SizedBox(height: VistaSpace.md),
                        const VistaReceiptRow(
                          label: 'Supply',
                          value: MakeMarketMock.supply,
                        ),
                        const SizedBox(height: VistaSpace.md),
                        const VistaReceiptRow(
                          label: 'Max anyone loses',
                          value: 'What they put in',
                        ),
                        const SizedBox(height: VistaSpace.md),
                        const VistaReceiptRow(
                          label: 'You trading it',
                          value: 'Not allowed',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: VistaSpace.section),
                  for (var i = 0; i < MakeMarketMock.consents.length; i++)
                    VistaCheckRow(
                      checked: _agreed[i],
                      circular: true,
                      semanticLabel: MakeMarketMock.consents[i],
                      onChanged: (v) => setState(() => _agreed[i] = v),
                      child: Text(
                        MakeMarketMock.consents[i],
                        style: VistaType.bodyMedium.copyWith(
                          fontWeight: i == 0
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  VistaCheckRow(
                    checked: _agreed.last,
                    circular: true,
                    semanticLabel: 'I agree to the Terms of Service and Market Listing Terms',
                    onChanged: (v) => setState(() => _agreed.last = v),
                    child: Text.rich(
                      TextSpan(
                        text: 'I agree to the ',
                        children: [
                          TextSpan(text: 'Terms of Service', style: link),
                          const TextSpan(text: ' and '),
                          TextSpan(text: 'Market Listing Terms', style: link),
                        ],
                      ),
                      style: VistaType.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          ),
          _footer([
            VistaPrimaryButton(
              label: 'Create $t',
              height: 52,
              action: true,
              enabled: _agreed.every((a) => a),
              onPressed: _create,
            ),
          ]),
        ],
      ),
    );
  }

  // ─── 3 · Live ─────────────────────────────────────────────────────────

  Widget _liveStep() {
    final t = '\$$_symbol';
    void open() =>
        Navigator.of(context).pushReplacement(YourMarketScreen.route());
    return SafeArea(
      key: const ValueKey(_Step.live),
      bottom: false,
      child: Column(
        children: [
          _topBar(
            title: '',
            close: true,
            onLeading: () => Navigator.of(context).maybePop(),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4, bottom: 10),
            child: VistaStepDots(count: 3, index: 2),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(
                horizontal: VistaSpace.gutter,
              ),
              children: [
                _previewCard(listed: true),
                const SizedBox(height: VistaSpace.section),
                Text(
                  'DEMO',
                  style: VistaType.monoLabel.copyWith(
                    color: VistaColors.highlighter,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: VistaSpace.sm),
                Text(
                  'Your market is open',
                  style: VistaType.titleDense,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: VistaSpace.lg),
                Text(
                  'Your market cap is',
                  textAlign: TextAlign.center,
                  style: VistaType.rowMedium.copyWith(
                    color: VistaColors.textSecondary,
                  ),
                ),
                Text(
                  formatCap(_capCents),
                  style: VistaType.heroCalm,
                  textAlign: TextAlign.center,
                ),
                Center(
                  child: VistaPressable(
                    onTap: open,
                    child: SizedBox(
                      height: VistaSize.tapTarget,
                      child: Center(
                        widthFactor: 1,
                        child: Text('Open $t', style: VistaType.subhead),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _footer([
            Row(
              children: [
                Expanded(
                  child: _pill('Back to account', () {
                    Navigator.of(context).popUntil((route) => route.isFirst);
                    AppShell.tab.value = AppShell.portfolio;
                  }),
                ),
                const SizedBox(width: VistaSpace.xl),
                Expanded(
                  child: VistaPrimaryButton(
                    label: 'Share $t',
                    height: 52,
                    action: true,
                    onPressed: () => shareMarket(
                      context,
                      symbol: _symbol,
                      capCents: _capCents,
                      series: [_capCents.toDouble(), _capCents.toDouble()],
                    ),
                  ),
                ),
              ],
            ),
          ]),
        ],
      ),
    );
  }

  /// A raised secondary pill on the live step.
  Widget _pill(String label, VoidCallback onTap) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: VistaPressable(
        onTap: onTap,
        child: Container(
          height: 52,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: VistaSpace.xl),
          decoration: BoxDecoration(
            color: VistaColors.surfaceRaised,
            borderRadius: BorderRadius.circular(VistaRadius.pill),
          ),
          child: Text(
            label,
            style: VistaType.subhead.copyWith(fontWeight: FontWeight.w700),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

/// Change the market's picture: a photo of your own, or back to your
/// profile photo once you've picked another.
class _PictureSheet extends StatelessWidget {
  const _PictureSheet();

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context).bottom;
    Widget option(String label, String value) => Semantics(
      button: true,
      child: VistaPressable(
        onTap: () => Navigator.of(context).pop(value),
        child: SizedBox(
          height: 52,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(label, style: VistaType.headline),
          ),
        ),
      ),
    );
    return Container(
      decoration: const BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(VistaRadius.sheet),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        10,
        VistaSpace.gutter,
        VistaSpace.gutter + safe,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: VistaDragHandle()),
          const SizedBox(height: VistaSheetSpace.handleToTitle),
          Text('Market picture', style: VistaType.sectionCalm),
          const SizedBox(height: VistaSpace.md),
          option('Choose a photo', 'pick'),
          if (ProfileEdits.marketPhoto.value != null)
            option('Use my profile photo', 'profile'),
        ],
      ),
    );
  }
}
