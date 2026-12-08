import 'package:flutter/material.dart';

import '../profile/edit_profile_screen.dart';
import '../../design_system/design_system.dart';
import '../live/live_feed.dart';
import '../portfolio/portfolio_session.dart';
import 'account_session.dart';
import '../../scenario/scenario.dart';
import '../notifications/notifications_screen.dart';
import '../settings/settings_screen.dart';
import '../funding/deposit_screens.dart';

/// The signed-in user's top bar: avatar, handle over portfolio balance, and
/// on the right + Deposit where [showDeposit] (Portfolio only: one place to
/// add money) or search ([onSearch]), then an invite gift where [onInvite] and a
/// settings gear where [showSettings].
/// Shared by Home and Portfolio so the two stay identical (Figma 174:110).
class AccountTopBar extends StatelessWidget {
  const AccountTopBar({
    super.key,
    this.onNotBuilt,
    this.showDeposit = false,
    this.showSettings = false,
    this.showNotifications = false,
    this.onInvite,
    this.onSearch,
    this.searchLabel = 'Search',
  });

  /// Called with a feature name when a control leads somewhere not built yet.
  final ValueChanged<String>? onNotBuilt;

  /// + Deposit, on Portfolio only; other tabs don't repeat it.
  final bool showDeposit;

  /// Adds the settings gear after Deposit (Portfolio only).
  final bool showSettings;

  /// Adds the notifications bell where enabled.
  final bool showNotifications;

  /// Adds a gift that opens the invite popup (Home, Portfolio).
  final VoidCallback? onInvite;

  /// Puts search in Deposit's place instead, for a page that finds things
  /// (People); [searchLabel] names it for screen readers.
  final VoidCallback? onSearch;
  final String searchLabel;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: VistaSize.tapTarget,
      child: Row(
        children: [
          // Your photo once you've picked one in Edit profile. Tapping it
          // opens Settings, as an account avatar does in most apps.
          Semantics(
            button: true,
            label: 'Settings',
            excludeSemantics: true,
            child: VistaPressable(
              scale: 0.92,
              onTap: () => Navigator.of(context).push(SettingsScreen.route()),
              child: const OwnAvatar(
                size: VistaSize.avatarLarge,
                fallback: VistaIcon(
                  VistaAssets.portfolioAvatar,
                  size: VistaSize.avatarLarge,
                ),
              ),
            ),
          ),
          const SizedBox(width: VistaSpace.lg),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The owner of the balance below: the signed-in account in
                // live mode, else the active demo persona.
                ListenableBuilder(
                  listenable: Listenable.merge([
                    AccountSession.account,
                    Scenario.activePersona,
                  ]),
                  builder: (context, _) => Text(
                    AccountSession.account.value?.displayName ??
                        Scenario.activePersona.value.handle,
                    style: VistaType.subhead,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ListenableBuilder(
                  listenable: Listenable.merge([
                    Scenario.cashCents,
                    PortfolioSession.summary,
                  ]),
                  builder: (context, _) {
                    // Live equity does not exist until the first summary.
                    if (PortfolioSession.live &&
                        PortfolioSession.summary.value == null) {
                      return const SizedBox.shrink();
                    }
                    return Semantics(
                      label: 'Portfolio balance',
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: VistaRollingNumber(
                          formatCents(PortfolioSession.balanceCents),
                          style: VistaType.body.copyWith(
                            color: VistaColors.textSecondary,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          if (onSearch case final search?)
            VistaIconButton(
              asset: VistaAssets.search,
              semanticLabel: searchLabel,
              iconSize: 22,
              // The bell's colour, so the two read as a pair.
              color: VistaColors.textPrimary,
              onPressed: search,
            )
          else if (showDeposit)
            VistaCompactButton(
              label: 'Deposit',
              leading: '+',
              // Apple Pay or card, or send crypto (Figma "Funding ·
              // production" A1). The demo simulates both.
              onPressed: () => showDepositSheet(context),
            ),
          if (onInvite case final invite?)
            Semantics(
              button: true,
              label: 'Invite friends',
              excludeSemantics: true,
              child: VistaPressable(
                scale: 0.9,
                onTap: invite,
                child: const SizedBox.square(
                  dimension: VistaSize.tapTarget,
                  // Outlined in the gear's grey, so the two read as a pair.
                  child: Icon(
                    Icons.card_giftcard_outlined,
                    size: 23,
                    color: Color(0xFF85878E),
                  ),
                ),
              ),
            ),
          if (showNotifications) const _NotificationsBell(),
          // Beside the bell too (Account): Settings also opens from the
          // avatar, but nothing says so, and the review found nobody
          // looked there.
          if (showSettings)
            VistaIconButton(
              asset: VistaAssets.settings,
              semanticLabel: 'Settings',
              iconSize: 22,
              onPressed: () =>
                  Navigator.of(context).push(SettingsScreen.route()),
            ),
        ],
      ),
    );
  }
}

/// The notifications bell, with a dot while there's something new. Opens
/// Notifications.
class _NotificationsBell extends StatelessWidget {
  const _NotificationsBell();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: Notifications.unread,
      builder: (context, unread, _) => Stack(
        children: [
          VistaIconButton(
            asset: VistaAssets.bell,
            semanticLabel: unread > 0
                ? 'Notifications, $unread new'
                : 'Notifications',
            iconSize: 22,
            onPressed: () =>
                Navigator.of(context).push(NotificationsScreen.route()),
          ),
          if (unread > 0)
            Positioned(
              right: 11,
              top: 10,
              child: IgnorePointer(
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: VistaColors.short,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: VistaColors.background,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
