import 'package:flutter/material.dart';

import '../design_system/design_system.dart';
import '../features/funding/deposit_screens.dart';
import 'auth_session.dart';
import 'auth_step.dart';
import 'auth_widgets.dart';
import 'onboarding_steps.dart';

/// Sign-up's last step, 4 of 4 (as-built Figma 449:4608): add money now or
/// skip. Both ways in open the app's own deposit sheet, so the money path is
/// the one Portfolio uses (card through MoonPay, or crypto to the wallet
/// address); this page adds no funding logic of its own. Skippable: nothing
/// here is required to use the app.
///
/// [onDone] is told whether the deposit sheet was opened. Not whether money
/// arrived: that isn't known here, and "You're in" says no more than it knows.
class AddFundsScreen extends StatelessWidget {
  const AddFundsScreen({super.key, this.session, required this.onDone});

  /// For Log out; null in previews.
  final AuthSession? session;
  final ValueChanged<bool> onDone;

  Future<void> _deposit(BuildContext context) async {
    await showDepositSheet(context);
    onDone(true);
  }

  @override
  Widget build(BuildContext context) {
    return AuthStep(
      canPop: false,
      leading: switch (session) {
        final s? => AuthTopLink('Log out', onTap: () => LogOut.run(s)),
        null => const SizedBox.shrink(),
      },
      progress: OnboardingSteps.funds,
      trailing: const OnboardingStepCount(OnboardingSteps.funds),
      title: 'Add funds',
      subtitle: Text(
        'Money goes into your own Vista wallet on Solana. You can do this '
        'later.',
        style: authSubtitle,
      ),
      fields: [
        _Option(
          icon: Icons.attach_money_rounded,
          title: 'Apple Pay or card',
          body: 'Pay in US dollars through MoonPay. Arrives as USDC.',
          // The card flow's own floor, so the two can't disagree.
          tag: 'FROM \$${CardAmountScreen.minimum}',
          onTap: () => _deposit(context),
        ),
        const SizedBox(height: VistaSpace.xl),
        _Option(
          icon: Icons.arrow_downward_rounded,
          title: 'Deposit crypto',
          body: 'Send USDC or SOL on Solana from another wallet or exchange.',
          // Figma draws "USDC ONLY", but the wallet takes USDC or SOL
          // (FundingAsset), as the line above and the deposit sheet's own
          // warning say. The tag says what is true.
          tag: 'USDC OR SOL',
          onTap: () => _deposit(context),
        ),
        const SizedBox(height: VistaSpace.section),
        Text(
          'Funds stay in your own wallet. Vista never holds them.',
          textAlign: TextAlign.center,
          style: VistaType.bodyRegular.copyWith(color: VistaColors.textMuted),
        ),
      ],
      footer: [
        AuthButton(
          label: 'Skip for now',
          color: VistaColors.surfaceRaised,
          onTap: () => onDone(false),
        ),
      ],
    );
  }
}

/// One way to add money: a card with its mark, name, one line, a mono fact
/// tag under it (Figma 449:4608) and a chevron.
///
/// Figma also badges the card row "FASTEST". Not drawn: the app's own copy
/// says a card deposit usually takes a few minutes and a crypto deposit is
/// usually final within a minute, so it isn't a claim the app can stand
/// behind.
class _Option extends StatelessWidget {
  const _Option({
    required this.icon,
    required this.title,
    required this.body,
    required this.tag,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String body;

  /// Upper case already; a ledger fact, so the mono face.
  final String tag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: title,
      excludeSemantics: true,
      child: VistaPressable(
        scale: 0.98,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(VistaSpace.gutter),
          decoration: BoxDecoration(
            color: VistaColors.surface,
            borderRadius: BorderRadius.circular(VistaRadius.card),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: VistaColors.surfaceRaised,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 20, color: VistaColors.textPrimary),
              ),
              const SizedBox(width: VistaSpace.xl),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: VistaType.subhead.copyWith(
                        color: VistaColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: VistaSpace.xxs),
                    Text(
                      body,
                      style: VistaType.bodyRegular.copyWith(
                        color: VistaColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: VistaSpace.sm),
                    // Figma: Geist Mono Medium 10.5, tracked 8%.
                    Text(
                      tag,
                      style: VistaType.monoTag.copyWith(
                        fontWeight: FontWeight.w500,
                        color: VistaColors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: VistaSpace.md),
              const Icon(
                Icons.chevron_right_rounded,
                color: VistaColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
