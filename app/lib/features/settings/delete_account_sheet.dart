import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'support_links.dart';
import '../../api/gateway_client.dart';
import '../../app_shell.dart';
import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../account/account_session.dart';
import 'settings_state.dart';

/// Settings › Delete account (Figma 248:4741): what goes and what stays,
/// what to do first, then Delete account or Cancel. A deletion lands on
/// [AccountDeletedScreen].
///
/// The backend decides: `DELETE /v1/accounts/me` checks for open orders,
/// a pending deposit and funds, and the sheet shows its refusal. The app
/// checks nothing itself; the demo, with no backend, simply deletes.
Future<void> showDeleteAccountSheet(BuildContext context) {
  return showVistaSheet<void>(
    context,
    color: VistaColors.background,
    builder: (_) => const DeleteAccountSheet(),
  );
}

/// What the Gateway's refusals mean to the user (`DELETE /v1/accounts/me`).
String deleteRefusal(GatewayException e) => switch (e.error) {
  'ORDERS_OPEN' => 'Cancel your open orders first.',
  'BALANCE_NONZERO' => 'Withdraw your funds to your own wallet first.',
  'ONRAMP_PENDING' => 'Wait for your deposit to finish first.',
  'ACCOUNT_LOCKED' => 'This account is locked. Contact support to delete it.',
  _ => "Couldn't delete your account. Try again in a moment.",
};

class DeleteAccountSheet extends StatefulWidget {
  const DeleteAccountSheet({super.key});

  @override
  State<DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends State<DeleteAccountSheet> {
  bool _deleting = false;
  String? _refused;

  Future<void> _delete() async {
    final navigator = Navigator.of(context, rootNavigator: true);
    if (AccountSession.live) {
      setState(() {
        _deleting = true;
        _refused = null;
      });
      try {
        await AccountSession.delete();
      } on GatewayException catch (e) {
        if (!mounted) return;
        setState(() {
          _deleting = false;
          _refused = deleteRefusal(e);
        });
        return;
      }
    }
    navigator.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const AccountDeletedScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    const side = VistaSpace.gutter;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          side,
          VistaSpace.gutter,
          side,
          VistaSpace.gutter,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Delete your account?', style: VistaType.sectionCalm),
            const SizedBox(height: VistaSpace.xs),
            Text(
              'Your profile, handle and settings are removed. Your public '
              'record of calls stays, shown as an anonymous trader, so a '
              'record can never be erased to hide losses.',
              style: VistaType.bodyRegular.copyWith(
                color: VistaColors.textSecondary,
              ),
            ),
            const SizedBox(height: VistaSpace.md),
            Container(
              padding: const EdgeInsets.all(VistaSpace.lg),
              decoration: BoxDecoration(
                color: VistaColors.surface,
                borderRadius: BorderRadius.circular(VistaRadius.md * 2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('BEFORE YOU GO', style: VistaType.capsLabel),
                  const SizedBox(height: VistaSpace.md),
                  const _Step('Close your open positions'),
                  const _Step('Cancel your open orders'),
                  const _Step('Withdraw your funds to your own wallet'),
                ],
              ),
            ),
            if (_refused case final why?) ...[
              const SizedBox(height: VistaSpace.lg),
              Text(
                why,
                style: VistaType.bodyRegular.copyWith(color: VistaColors.short),
              ),
            ],
            // Deleting outside the app too, once that page exists (Terms
            // §14; Google Play requires it).
            if (SupportLinks.web(SupportLinks.deletionUrl) case final web?) ...[
              const SizedBox(height: VistaSpace.lg),
              VistaPressable(
                onTap: () =>
                    launchUrl(web, mode: LaunchMode.externalApplication),
                child: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'You can also ask on the web at '),
                      TextSpan(
                        text: web.host + web.path,
                        style: const TextStyle(color: VistaColors.accent),
                      ),
                    ],
                  ),
                  style: VistaType.bodyRegular.copyWith(
                    color: VistaColors.textSecondary,
                  ),
                ),
              ),
            ],
            const SizedBox(height: VistaSpace.gutter),
            Opacity(
              opacity: _deleting ? 0.4 : 1,
              child: VistaPillButton(
                label: _deleting ? 'Deleting…' : 'Delete account',
                variant: VistaPillVariant.short,
                onPressed: _deleting ? null : _delete,
              ),
            ),
            const SizedBox(height: VistaSpace.md),
            VistaPillButton(
              label: 'Cancel',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

/// One thing to do before deleting: guidance, not a check.
class _Step extends StatelessWidget {
  const _Step(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: VistaSpace.xs),
      child: Text(
        text,
        style: VistaType.bodyRegular.copyWith(color: VistaColors.textSecondary),
      ),
    );
  }
}

/// After a deletion (the layout of Figma 659:317): nothing else in the app
/// is reachable. The demo can start over from the fixture.
class AccountDeletedScreen extends StatelessWidget {
  const AccountDeletedScreen({super.key});

  void _startOver(BuildContext context) {
    Scenario.reset();
    SettingsState.reset();
    AppShell.tab.value = AppShell.home;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const AppShell()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(VistaSpace.gutter),
            child: Column(
              children: [
                const Spacer(),
                Container(
                  width: 72,
                  height: 72,
                  decoration: const BoxDecoration(
                    color: VistaColors.surfaceRaised,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.person_off_outlined,
                    color: VistaColors.textPrimary,
                    size: 30,
                  ),
                ),
                const SizedBox(height: VistaSpace.xl),
                Text(
                  'Your account is deleted',
                  style: VistaType.titleDense,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: VistaSpace.md),
                Text(
                  'Your profile, handle and settings are gone. Your record '
                  'of calls stays, shown as an anonymous trader.',
                  style: VistaType.secondary,
                  textAlign: TextAlign.center,
                ),
                const Spacer(),
                if (!AccountSession.live)
                  VistaPillButton(
                    label: 'Start the demo over',
                    variant: VistaPillVariant.accent,
                    onPressed: () => _startOver(context),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
