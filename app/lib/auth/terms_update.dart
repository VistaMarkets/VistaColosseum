import 'dart:async';

import 'package:flutter/material.dart';

import '../api/gateway_client.dart';
import '../design_system/design_system.dart';
import '../features/account/account_repository.dart';
import '../features/account/account_session.dart';
import '../features/settings/legal_screen.dart';
import 'app_gate.dart';
import 'auth_notice.dart';
import 'auth_session.dart';
import 'auth_step.dart';
import 'auth_widgets.dart';

const _failed = "Couldn't save your agreement. Try again.";
const _moved =
    'The Terms changed while you were reading. Check the new '
    'version, then agree again.';

/// "We've updated our Terms": the gate for an account whose accepted version
/// is no longer current (`termsCurrent == false`, or a `TERMS_STALE` answer
/// from a gated call). Read opens the published Terms; Agree sends the
/// version `GET /v1/terms/current` returns now (`PATCH /v1/accounts/me`,
/// D7). It never falls back to the account's own version or a constant: with
/// no version in hand there is nothing to agree to, so Agree gives way to
/// Retry. Log out is always there.
class TermsUpdateScreen extends StatefulWidget {
  const TermsUpdateScreen({super.key, required this.session});

  final AuthSession session;

  @override
  State<TermsUpdateScreen> createState() => _TermsUpdateScreenState();
}

class _TermsUpdateScreenState extends State<TermsUpdateScreen> {
  Terms? _terms;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final user = AccountSession.generation;
    if (!_loading) setState(() => _loading = true);
    Terms? terms;
    try {
      terms = await AccountSession.currentTerms();
    } on Object {
      terms = null;
    }
    if (!mounted || user != AccountSession.generation) return;
    setState(() {
      _terms = terms;
      _loading = false;
    });
  }

  Future<void> _agree() async {
    final terms = _terms;
    if (terms == null || _busy) return;
    final user = AccountSession.generation;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      if (await AccountSession.acceptTerms(terms.version)) {
        // The Gateway's own TERMS_STALE is answered by this save too, but a
        // lock or region block reported meanwhile is not.
        if (user == AccountSession.generation &&
            AccountGate.blocked.value == 'TERMS_STALE') {
          AccountGate.clear();
        }
      } else {
        error = _failed;
      }
    } on GatewayException catch (e) {
      if (user != AccountSession.generation) return;
      if (e.error == 'TERMS_VERSION_UNKNOWN') {
        // Moved on since it was read: show the new one, never send it unseen.
        await _load();
        // No terms to show means Retry and its own line, not two errors.
        error = _terms == null ? null : _moved;
      } else {
        error = _failed;
      }
    } on Object {
      error = _failed;
    }
    if (!mounted || user != AccountSession.generation) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final terms = _terms;
    return AuthNotice(
      title: "We've updated our Terms",
      description: terms == null
          ? 'Agree to the new Terms of Service to keep trading.'
          : 'Agree to version ${terms.version} of the Terms of Service to '
                'keep trading.',
      onBackBlocked: () {
        if (!_busy) unawaited(LogOut.run(widget.session));
      },
      leading: AuthTopLink(
        'Log out',
        onTap: _busy ? null : () => unawaited(LogOut.run(widget.session)),
      ),
      details: [
        AuthButton(
          label: 'Read the Terms',
          color: VistaColors.surfaceRaised,
          onTap: () => unawaited(showLegalDoc(context, LegalDoc.terms)),
        ),
        if (_error != null) ...[
          const SizedBox(height: VistaSpace.lg),
          AuthErrorLine(_error!),
        ],
        if (terms == null && !_loading) ...[
          const SizedBox(height: VistaSpace.lg),
          AuthErrorLine("Couldn't load the Terms. Check your connection."),
        ],
      ],
      actions: [
        if (terms == null)
          AuthButton(
            label: 'Retry',
            color: VistaColors.accent,
            foreground: VistaColors.onAccent,
            busy: _loading,
            busyLabel: 'Loading',
            onTap: _loading ? null : () => unawaited(_load()),
          )
        else
          AuthButton(
            label: 'Agree',
            color: VistaColors.accent,
            foreground: VistaColors.onAccent,
            busy: _busy,
            busyLabel: 'Saving',
            onTap: _busy ? null : () => unawaited(_agree()),
          ),
      ],
    );
  }
}
