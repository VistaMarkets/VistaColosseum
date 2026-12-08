import 'dart:async';

import 'package:flutter/material.dart';

import '../design_system/design_system.dart';
import '../features/settings/support_links.dart';
import 'auth_notice.dart';
import 'auth_session.dart';
import 'auth_step.dart';
import 'auth_widgets.dart';
import 'before_you_start.dart';

enum BlockedKind { region, locked }

/// The two holds the user cannot act on, only wait out: Vista is not offered
/// where they are (`regionAllowed == false`, or `REGION_BLOCKED` from any
/// call), or the account is locked. Both offer **Check again**, because
/// neither is sticky: it reads the account once more and the gate lets the
/// user through if it comes back clean ([onCheck] returns false when the read
/// itself failed). The locked view also offers the configured support email.
/// A region block shows the attested country without an edit action.
class AccountBlockedScreen extends StatefulWidget {
  const AccountBlockedScreen({
    super.key,
    required this.kind,
    required this.session,
    required this.onCheck,
    this.country,
  });

  final BlockedKind kind;
  final AuthSession session;

  /// Reads the account again; true when the Gateway answered.
  final Future<bool> Function() onCheck;

  /// The country the account attests to, named only for a region block that
  /// came from the account itself (an IP block says nothing about it).
  final String? country;

  @override
  State<AccountBlockedScreen> createState() => _AccountBlockedScreenState();
}

class _AccountBlockedScreenState extends State<AccountBlockedScreen> {
  bool _busy = false;
  String? _notice;

  Future<void> _check() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    bool answered;
    try {
      answered = await widget.onCheck();
    } on Object {
      answered = false;
    }
    // On a clean read the gate swaps this screen away on the coming frame.
    if (!mounted) return;
    setState(() {
      _busy = false;
      _notice = answered
          ? switch (widget.kind) {
              BlockedKind.region => 'Still not available. Try again later.',
              BlockedKind.locked =>
                'Still locked. Contact support to unlock it.',
            }
          : "Couldn't check. Check your connection.";
    });
  }

  void _signOut() => unawaited(LogOut.run(widget.session));

  @override
  Widget build(BuildContext context) {
    final country = widget.country;
    final name = countryName(country);
    final locked = widget.kind == BlockedKind.locked;
    final canContact = locked && SupportLinks.hasEmail;
    final (title, body) = switch (widget.kind) {
      BlockedKind.region => (
        name == null
            ? "Vista isn't available where you live"
            : "Vista isn't available in $name",
        'Because of sanctions and other legal restrictions, we can\'t offer '
            'Vista to people who live ${name == null ? 'there' : 'in $name'}.',
      ),
      BlockedKind.locked => (
        'Your account is locked',
        'Trading is paused on this account for your safety. Your funds stay '
            'in your wallet. Contact support to unlock it.',
      ),
    };
    void checkAgain() => unawaited(_check());

    return AuthNotice(
      onBackBlocked: _signOut,
      title: title,
      description: body,
      label: locked ? null : 'NOT AVAILABLE',
      illustration: locked
          ? Image.asset(
              VistaAssets.accountLockedTiles,
              width: 150,
              height: 167,
              fit: BoxFit.contain,
              excludeFromSemantics: true,
            )
          : null,
      details: [
        if (!locked && country != null && name != null)
          _Residence(code: country, name: name),
        if (canContact)
          Center(
            child: AuthTopLink(
              _busy ? 'Checking…' : 'Check again',
              onTap: _busy ? null : checkAgain,
            ),
          ),
        if (_notice case final notice?) AuthErrorLine(notice),
      ],
      actions: [
        if (canContact)
          VistaPillButton(
            label: 'Contact support',
            variant: VistaPillVariant.accent,
            foreground: VistaColors.onAccent,
            onPressed: () => unawaited(
              SupportLinks.write(context, subject: 'Vista account locked'),
            ),
          )
        else
          AuthButton(
            label: 'Check again',
            color: VistaColors.accent,
            foreground: VistaColors.onAccent,
            busy: _busy,
            busyLabel: 'Checking',
            onTap: _busy ? null : checkAgain,
          ),
        const SizedBox(height: VistaSpace.xl),
        VistaPillButton(label: 'Log out', onPressed: _signOut),
      ],
    );
  }
}

/// Figma's residence row (439:4575) as a read-only fact on a blocked account.
class _Residence extends StatelessWidget {
  const _Residence({required this.code, required this.name});

  final String code, name;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Country of residence',
        style: VistaType.rowRegular.copyWith(color: VistaColors.textSecondary),
      ),
      const SizedBox(height: VistaSpace.sm),
      Container(
        constraints: const BoxConstraints(minHeight: 50),
        padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
        decoration: BoxDecoration(
          color: VistaColors.surface,
          borderRadius: BorderRadius.circular(VistaRadius.pill),
        ),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Text(countryFlag(code), style: VistaType.tab),
            ),
            const SizedBox(width: VistaSpace.lg),
            Expanded(child: Text(name, style: VistaType.rowRegular)),
          ],
        ),
      ),
    ],
  );
}
