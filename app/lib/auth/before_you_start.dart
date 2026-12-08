import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../api/gateway_client.dart';
import '../design_system/design_system.dart';
import '../features/account/account_session.dart';
import '../features/settings/legal_screen.dart';
import 'auth_session.dart';
import 'auth_step.dart';
import 'auth_widgets.dart';
import 'countries.dart';
import 'onboarding_steps.dart';

/// Countries where Vista is not offered (Terms §3, and the Gateway's
/// `region_denylist`). Crimea, Donetsk and Luhansk are blocked too, by IP
/// location: they are regions of Ukraine, not choices here.
const restrictedCountries = {'CU', 'IR', 'KP', 'SY', 'RU', 'BY'};

/// The flag emoji for an ISO 3166-1 alpha-2 [code], from its two regional
/// indicator letters: no image assets, and it follows the platform's style.
String countryFlag(String code) => String.fromCharCodes(
  code.toUpperCase().codeUnits.map((c) => 0x1F1E6 + c - 0x41),
);

String? countryName(String? code) {
  for (final (c, name) in countries) {
    if (c == code) return name;
  }
  return null;
}

/// Onboarding 1 of 4, the first page after a new user signs in: where they
/// live, the five confirmations the Terms (§3, §8) require, and agreement to
/// the Terms and Privacy Policy, in one checkbox. Continue creates the
/// account (`POST /v1/accounts/me`), and the gate moves on to the profile.
///
/// One checkbox for all five, not five: they are conditions of the Terms
/// the user affirms together, as Coinbase and the exchanges ask; five boxes
/// add taps without adding meaning. A marketing-email choice would join this
/// page once the Gateway takes one (vbe#314): until then, asking would
/// collect a consent nothing records.
///
/// There's nothing behind this page, so back (and the top-left link) signs
/// out.
class BeforeYouStartScreen extends StatefulWidget {
  const BeforeYouStartScreen({super.key, required this.session});

  final AuthSession session;

  /// Waits between automatic retries when the Gateway answers "not yet"
  /// (the wallet is still being made, or Privy or the network is slow).
  static const retryDelays = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
  ];

  @override
  State<BeforeYouStartScreen> createState() => _BeforeYouStartScreenState();
}

class _BeforeYouStartScreenState extends State<BeforeYouStartScreen> {
  String? _country;
  bool _confirmed = false;
  bool _sending = false;
  String? _error;

  /// Why the user can't continue: a restricted country they picked
  /// ([_blockedByServer] false, so they can pick again), or the Gateway's
  /// `REGION_BLOCKED` (true: nothing else is offered).
  String? _blocked;
  bool _blockedByServer = false;

  String? _termsVersion;

  @override
  void initState() {
    super.initState();
    // The phone's region, as a starting point the user can change. Not a
    // restricted country: a traveller's phone settings shouldn't open on a
    // dead end, and anyone who lives there is stopped by IP anyway.
    final region = WidgetsBinding.instance.platformDispatcher.locale.countryCode
        ?.toUpperCase();
    if (countryName(region) != null && !restrictedCountries.contains(region)) {
      _country = region;
    }
    _loadTerms();
  }

  Future<void> _loadTerms() async {
    final terms = await AccountSession.currentTerms();
    if (mounted && terms != null) setState(() => _termsVersion = terms.version);
  }

  bool get _ready => _country != null && _confirmed && !_sending;

  Future<void> _pickCountry() async {
    final picked = await showVistaSheet<String>(
      context,
      color: VistaColors.surface,
      builder: (_) => CountrySheet(selected: _country),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _country = picked;
      _error = null;
      if (restrictedCountries.contains(picked)) {
        _blocked = picked;
        _blockedByServer = false;
      }
    });
  }

  Future<void> _continue() async {
    if (!_ready) return;
    final login = widget.session.current.loginMethod;
    if (login == null) {
      setState(() => _error = 'Sign in again to continue.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await _create(login);
      // Created: the gate moves on to the next page.
    } on GatewayException catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.error == 'REGION_BLOCKED') {
          _blocked = _country;
          _blockedByServer = true;
        } else {
          _error = _say(e);
        }
      });
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Creates the account, retrying what is only "not yet": a stale terms
  /// version once (fetched again), and an unready wallet, Privy or network
  /// with [BeforeYouStartScreen.retryDelays]. The request is safe to repeat:
  /// an account that already exists comes back as it is.
  Future<void> _create(String login) async {
    var termsRetried = false;
    for (var attempt = 0; ; attempt++) {
      var version = _termsVersion;
      if (version == null) {
        await _loadTerms();
        version = _termsVersion;
        if (version == null) {
          throw const GatewayException(0, 'network', 'Terms unavailable');
        }
      }
      try {
        await AccountSession.bootstrap(
          termsVersion: version,
          country: _country!,
          loginMethod: login,
        );
        return;
      } on GatewayException catch (e) {
        if (e.error == 'TERMS_VERSION_UNKNOWN' && !termsRetried) {
          termsRetried = true;
          _termsVersion = null;
          continue;
        }
        final delays = BeforeYouStartScreen.retryDelays;
        if (!_notYet(e) || attempt >= delays.length) rethrow;
        await Future<void>.delayed(delays[attempt]);
        if (!mounted) rethrow;
      }
    }
  }

  static bool _notYet(GatewayException e) =>
      e.status == 0 ||
      e.status == 504 ||
      e.error == 'PRIVY_UNAVAILABLE' ||
      e.error == 'WALLET_NOT_READY';

  static String _say(GatewayException e) => switch (e.error) {
    'WALLET_NOT_READY' =>
      "We're still setting up your wallet. Try again in a moment.",
    _ when _notYet(e) =>
      "Couldn't reach Vista. Check your connection and "
          'try again.',
    _ => 'Something went wrong on our side. Try again.',
  };

  void _signOut() => unawaited(LogOut.run(widget.session));

  @override
  Widget build(BuildContext context) {
    final blocked = _blocked;
    if (blocked != null) {
      return NotAvailableScreen(
        country: blocked,
        onChangeCountry: _blockedByServer
            ? null
            : () => setState(() {
                _blocked = null;
                _country = null;
              }),
        onSignOut: _signOut,
      );
    }
    final country = _country;
    return AuthStep(
      canPop: false,
      onPopBlocked: _sending ? null : _signOut,
      leading: AuthTopLink('Log out', onTap: _sending ? null : _signOut),
      progress: OnboardingSteps.beforeYouStart,
      trailing: const OnboardingStepCount(OnboardingSteps.beforeYouStart),
      title: 'Before you start',
      subtitle: Text(
        'A few things to confirm before we open your account.',
        style: authSubtitle,
      ),
      fields: [
        // The row below announces itself as this, with its value.
        ExcludeSemantics(child: Text('Country of residence', style: _label)),
        const SizedBox(height: VistaSpace.sm),
        _CountryRow(code: country, onTap: _sending ? null : _pickCountry),
        const SizedBox(height: VistaSpace.sm),
        Text('Where you live, not where you are right now.', style: _hint),
        const SizedBox(height: VistaSpace.sectionLg),
        _Confirmations(
          confirmed: _confirmed,
          onChanged: _sending
              ? null
              : (v) => setState(() {
                  _confirmed = v;
                  _error = null;
                }),
        ),
      ],
      footer: [
        if (_error != null) ...[
          AuthErrorLine(_error!),
          const SizedBox(height: VistaSpace.lg),
        ],
        AuthButton(
          label: 'Continue',
          color: VistaColors.accent,
          foreground: VistaColors.onAccent,
          busy: _sending,
          onTap: _ready ? _continue : null,
        ),
      ],
    );
  }
}

/// The country, as a 52pt pill like the email field: flag, name, chevron.
class _CountryRow extends StatelessWidget {
  const _CountryRow({required this.code, required this.onTap});

  final String? code;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final name = countryName(code);
    return Semantics(
      button: true,
      label: 'Country of residence',
      value: name ?? 'Not chosen',
      excludeSemantics: true,
      child: VistaPressable(
        scale: 0.98,
        onTap: onTap,
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: VistaColors.surface,
            borderRadius: BorderRadius.circular(52),
          ),
          child: Row(
            children: [
              if (code != null) ...[
                Text(countryFlag(code!), style: const TextStyle(fontSize: 20)),
                const SizedBox(width: VistaSpace.md),
              ],
              Expanded(
                child: Text(
                  name ?? 'Choose your country',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: authInput.copyWith(
                    color: name == null
                        ? VistaColors.textPlaceholder
                        : VistaColors.textPrimary,
                  ),
                ),
              ),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: VistaColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the user confirms, and the one checkbox that confirms it with the
/// Terms and Privacy Policy. Plain lines, no markers: each is a short
/// sentence starting "I".
class _Confirmations extends StatefulWidget {
  const _Confirmations({required this.confirmed, required this.onChanged});

  final bool confirmed;
  final ValueChanged<bool>? onChanged;

  static const lines = [
    "I'm 18 or older.",
    "I don't live in, and I'm not using Vista from, a restricted country "
        'or region.',
    "I'm not on a sanctions list, or acting for anyone who is.",
    "I won't use a VPN or anything else to get around location rules.",
    "I'm responsible for following the laws where I live.",
  ];

  @override
  State<_Confirmations> createState() => _ConfirmationsState();
}

class _ConfirmationsState extends State<_Confirmations> {
  late final _terms = TapGestureRecognizer()
    ..onTap = () => showLegalDoc(context, LegalDoc.terms);
  late final _privacy = TapGestureRecognizer()
    ..onTap = () => showLegalDoc(context, LegalDoc.privacy);

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.confirmed;
    final link = _body.copyWith(
      color: VistaColors.textPrimary,
      fontWeight: FontWeight.w600,
    );
    return Container(
      padding: const EdgeInsets.all(VistaSpace.lg),
      decoration: BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.circular(VistaRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('I confirm that', style: VistaType.subhead),
          for (final line in _Confirmations.lines) ...[
            const SizedBox(height: VistaSpace.md),
            Text(line, style: _body),
          ],
          const SizedBox(height: VistaSpace.lg),
          const Divider(height: 1, thickness: 1, color: VistaColors.hairline),
          Semantics(
            checked: on,
            enabled: widget.onChanged != null,
            label:
                'I confirm all of the above and agree to the Terms of Service '
                'and Privacy Policy',
            child: VistaPressable(
              onTap: widget.onChanged == null
                  ? null
                  : () => widget.onChanged!(!on),
              child: Padding(
                padding: const EdgeInsets.only(top: VistaSpace.lg),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Check(on: on),
                    const SizedBox(width: VistaSpace.md),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: 'I confirm all of the above and agree to the ',
                          children: [
                            TextSpan(
                              text: 'Terms of Service',
                              style: link,
                              recognizer: _terms,
                            ),
                            const TextSpan(text: ' and '),
                            TextSpan(
                              text: 'Privacy Policy',
                              style: link,
                              recognizer: _privacy,
                            ),
                            const TextSpan(text: '.'),
                          ],
                        ),
                        style: _body.copyWith(color: VistaColors.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A 24pt round checkbox: an outline when off, the accent with a tick
/// when on.
class _Check extends StatelessWidget {
  const _Check({required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: VistaMotion.state,
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? VistaColors.accent : Colors.transparent,
        border: Border.all(
          color: on ? VistaColors.accent : VistaColors.textMuted,
          width: 1.5,
        ),
      ),
      child: on
          ? const Icon(
              Icons.check_rounded,
              size: 16,
              color: VistaColors.onAccent,
            )
          : null,
    );
  }
}

/// The country list: a search field over every country, flag and name;
/// picking one closes the sheet with its code. Restricted countries are
/// listed like any other, so the user isn't left wondering where theirs
/// went; picking one leads to [NotAvailableScreen].
class CountrySheet extends StatefulWidget {
  const CountrySheet({super.key, this.selected});

  final String? selected;

  @override
  State<CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<CountrySheet> {
  final _query = TextEditingController();

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim().toLowerCase();
    final shown = [
      for (final c in countries)
        if (q.isEmpty ||
            c.$2.toLowerCase().contains(q) ||
            c.$1 == q.toUpperCase())
          c,
    ];
    final height = MediaQuery.sizeOf(context).height * 0.85;
    return SizedBox(
      height: height,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          children: [
            const SizedBox(height: VistaSpace.md),
            Container(
              width: 36,
              height: 5,
              decoration: BoxDecoration(
                color: VistaColors.divider,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
              child: Text('Country of residence', style: VistaType.sectionCalm),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: VistaColors.surfaceRaised,
                  borderRadius: BorderRadius.circular(44),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: VistaColors.textSecondary,
                    ),
                    const SizedBox(width: VistaSpace.md),
                    Expanded(
                      child: TextField(
                        controller: _query,
                        autocorrect: false,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => FocusScope.of(context).unfocus(),
                        style: authInput,
                        cursorColor: VistaColors.accent,
                        decoration: InputDecoration.collapsed(
                          hintText: 'Search countries',
                          hintStyle: authInput.copyWith(
                            color: VistaColors.textPlaceholder,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: VistaSpace.sm),
            Expanded(
              child: shown.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text('No country matches.', style: _hint),
                    )
                  : ListView.builder(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: shown.length,
                      itemBuilder: (context, i) {
                        final (code, name) = shown[i];
                        final selected = code == widget.selected;
                        return Semantics(
                          button: true,
                          selected: selected,
                          child: VistaPressable(
                            onTap: () => Navigator.of(context).pop(code),
                            child: Container(
                              height: 52,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                              ),
                              child: Row(
                                children: [
                                  ExcludeSemantics(
                                    child: Text(
                                      countryFlag(code),
                                      style: const TextStyle(fontSize: 20),
                                    ),
                                  ),
                                  const SizedBox(width: VistaSpace.md),
                                  Expanded(
                                    child: Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: authInput,
                                    ),
                                  ),
                                  if (selected)
                                    const Icon(
                                      Icons.check_rounded,
                                      size: 20,
                                      color: VistaColors.accent,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where Vista can't be offered. From a country the user picked it offers
/// another pick (in case of a mis-tap) and log out; from the Gateway's
/// `REGION_BLOCKED` ([onChangeCountry] null) only log out. No waitlist: it
/// would read as courting people the law says we can't serve.
class NotAvailableScreen extends StatelessWidget {
  const NotAvailableScreen({
    super.key,
    required this.country,
    required this.onSignOut,
    this.onChangeCountry,
  });

  final String country;
  final VoidCallback onSignOut;
  final VoidCallback? onChangeCountry;

  @override
  Widget build(BuildContext context) {
    final name = countryName(country);
    return AuthStep(
      canPop: false,
      onPopBlocked: onChangeCountry ?? onSignOut,
      leading: const SizedBox.shrink(),
      title: name == null
          ? "Vista isn't available where you live"
          : "Vista isn't available in $name",
      subtitle: Text(
        'Because of sanctions and other legal restrictions, we can\'t offer '
        'Vista to people who live ${name == null ? 'there' : 'in $name'}.',
        style: authSubtitle,
      ),
      fields: const [],
      footer: [
        if (onChangeCountry != null) ...[
          AuthButton(
            label: 'Choose a different country',
            color: VistaColors.accent,
            foreground: VistaColors.onAccent,
            onTap: onChangeCountry,
          ),
          const SizedBox(height: VistaSpace.md),
        ],
        AuthButton(
          label: 'Log out',
          color: VistaColors.surfaceRaised,
          onTap: onSignOut,
        ),
      ],
    );
  }
}

final _label = VistaType.rowRegular.copyWith(color: VistaColors.textSecondary);

final _hint = VistaType.bodyRegular.copyWith(color: VistaColors.textMuted);

final _body = VistaType.rowRegular.copyWith(
  color: VistaColors.textSecondary,
  height: 1.35,
);
