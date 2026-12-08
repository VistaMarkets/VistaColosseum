import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design_system/design_system.dart';
import '../account/account_session.dart';
import '../portfolio/portfolio_mock.dart';
import '../share/share_actions.dart';

/// Referral: your link and code, what you both get, and who has joined.
/// Simulated; nothing is sent and no reward is paid.
Future<void> showInviteSheet(BuildContext context) => showVistaSheet<void>(
  context,
  color: VistaColors.background,
  builder: (_) => const InviteSheet(),
);

/// The green Invite button. [chip] matches the Followers / Following
/// stat chips it sits beside on Portfolio; otherwise a pill (Settings).
class InviteButton extends StatelessWidget {
  const InviteButton({super.key, this.chip = false});

  final bool chip;

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      padding: chip
          ? const EdgeInsets.symmetric(horizontal: 10, vertical: 5)
          : const EdgeInsets.symmetric(horizontal: VistaSpace.xl, vertical: 5),
      decoration: BoxDecoration(
        color: VistaColors.long,
        borderRadius: BorderRadius.circular(VistaRadius.pill),
      ),
      child: Text(
        chip
            // Short on narrow phones so it stays on the chips' line.
            ? MediaQuery.sizeOf(context).width < 390
                  ? '+ Invite'
                  : '+ Invite friends'
            : 'Invite',
        style: (chip ? VistaType.bodyStrong : VistaType.body).copyWith(
          color: VistaColors.onAccent,
        ),
      ),
    );
    return Semantics(
      button: true,
      label: 'Invite friends',
      excludeSemantics: true,
      child: VistaPressable(
        onTap: () => showInviteSheet(context),
        child: chip
            ? pill
            : SizedBox(
                height: VistaSize.tapTarget,
                child: Center(child: pill),
              ),
      ),
    );
  }
}

/// The referral popup (Figma done 248:4767). The earnings and invite link
/// are available in the demo while the live account has no referral data.
class InviteSheet extends StatelessWidget {
  const InviteSheet({super.key});

  static bool get showDemoReferral => !AccountSession.live;
  static const earned = r'$4,812';
  static const referred = 43;
  static const rewardTitle = r'You both get $20';

  static String get link =>
      'vistamarkets.xyz/${PortfolioMock.handle.split('.').first}';

  static const _cardHeight = 132.0;
  static const _sceneWidth = 300.0;
  static const _cardFill = VistaColors.inset;
  static const _handleFill = VistaColors.line;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          VistaSpace.gutter,
          10,
          VistaSpace.gutter,
          bottom > 0 ? bottom : VistaSpace.section,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: _handleFill,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (showDemoReferral) ...[
              _earningsCard(),
              const SizedBox(height: 20),
              Text(rewardTitle, style: VistaType.titleDense),
              const SizedBox(height: 4),
              Text(
                r'Share your link. When a friend joins, you each get $20.',
                style: VistaType.rowMedium.copyWith(
                  color: VistaColors.textMuted,
                  letterSpacing: -0.25,
                ),
              ),
              const SizedBox(height: 20),
              _linkRow(context),
            ] else
              const VistaEmptyState(
                message: 'Invite links are unavailable',
                detail: 'Check back when referrals are available.',
              ),
          ],
        ),
      ),
    );
  }

  Widget _earningsCard() => Container(
    constraints: const BoxConstraints(minHeight: _cardHeight),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: _cardFill,
      borderRadius: BorderRadius.circular(VistaRadius.sheet),
    ),
    child: Stack(
      children: [
        Positioned(
          top: 0,
          right: 0,
          width: _sceneWidth,
          height: _cardHeight,
          child: Image.asset(
            VistaAssets.referralEarningsAscii,
            fit: BoxFit.contain,
            excludeFromSemantics: true,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'YOU’VE EARNED',
                style: VistaType.monoLabel.copyWith(
                  fontSize: VistaType.minSize,
                  fontWeight: FontWeight.w500,
                  color: VistaColors.textMuted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                earned,
                style: VistaType.figures(VistaType.heroCalm)
                    .copyWith(letterSpacing: -0.8),
              ),
              const SizedBox(height: 4),
              Text(
                '$referred joined',
                style: VistaType.bodyMedium.copyWith(
                  color: VistaColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _linkRow(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 52),
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: VistaColors.surface,
      borderRadius: BorderRadius.circular(VistaRadius.pill),
    ),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            label: 'Copy link',
            child: VistaPressable(
              onTap: () {
                Clipboard.setData(ClipboardData(text: 'https://$link'));
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    const SnackBar(content: Text('Invite link copied')),
                  );
              },
              child: Container(
                constraints: const BoxConstraints(
                  minHeight: VistaSize.tapTarget,
                ),
                padding: const EdgeInsetsDirectional.only(start: 18, end: 4),
                alignment: AlignmentDirectional.centerStart,
                child: Text(link, style: VistaType.rowMedium, softWrap: true),
              ),
            ),
          ),
        ),
        Semantics(
          button: true,
          label: 'Share invite link',
          excludeSemantics: true,
          child: VistaPressable(
            feel: VistaFeel.action,
            onTap: () => shareInvite(context, link: link),
            child: Container(
              constraints: const BoxConstraints(
                minWidth: 96,
                minHeight: VistaSize.tapTarget,
              ),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: VistaColors.action,
                borderRadius: BorderRadius.circular(VistaRadius.pill),
              ),
              child: Text(
                'Share',
                style: VistaType.sectionDense.copyWith(
                  color: VistaColors.onAction,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
