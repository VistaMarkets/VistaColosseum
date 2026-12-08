import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../moderation/blocked_accounts_screen.dart';
import '../moderation/moderation.dart';
import '../../api/gateway_client.dart';
import '../../api/repositories.dart';
import '../../auth/auth_session.dart';
import '../../charting/charting.dart';
import '../account/account_repository.dart';
import '../account/account_session.dart';
import '../notifications/notifications_session.dart';
import '../people/traders_session.dart';
import '../../design_system/design_system.dart';
import '../funding/liquid_balance.dart';
import '../funding/withdraw_screens.dart';
import 'settings_mock.dart';
import '../portfolio/portfolio_widgets.dart' show PortfolioInvite;
import '../profile/edit_profile_screen.dart';
import 'settings_state.dart';
import 'support_links.dart';
import '../../scenario/scenario.dart';
import '../notifications/price_alerts.dart';
import '../notifications/push.dart';
import '../security/app_lock.dart';
import 'delete_account_sheet.dart';
import 'how_vista_works_screen.dart';
import 'legal_screen.dart';

/// Settings (Figma 248:4566), with sections that expand in place.
class SettingsScreen extends StatefulWidget {
  /// What Log out says in the demo, which has no sign-in to return to.
  static const demoLogOut =
      "The demo has no signed-in account, so there's nothing to log out of";

  const SettingsScreen({super.key, this.notificationsOpen = false});

  /// Opens with the Notifications section expanded (the inbox's gear).
  final bool notificationsOpen;

  /// Under trade visibility: what it does and doesn't cover.
  static const callsAlwaysPublic =
      'Calls you post are always public. This controls your other trades.';

  /// Slides in from the right on both platforms (Figma "Settings 1").
  static Route<void> route({bool notificationsOpen = false}) =>
      CupertinoPageRoute(
        builder: (_) => SettingsScreen(notificationsOpen: notificationsOpen),
      );

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

enum _Section { notifications, display, security, legal, help }

class _SettingsScreenState extends State<SettingsScreen> {
  late final _open = <_Section>{
    if (widget.notificationsOpen) _Section.notifications,
  };

  /// The installed build, e.g. "1.0.0 (1)"; empty until read, or if it
  /// can't be (tests, unsupported platforms).
  String _version = '';

  @override
  void initState() {
    super.initState();
    _readVersion();
  }

  Future<void> _readVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() => _version = '${info.version} (${info.buildNumber})');
    } catch (_) {
      // No platform plugin (widget tests): leave the row blank.
    }
  }

  void _toggle(_Section s) =>
      setState(() => _open.contains(s) ? _open.remove(s) : _open.add(s));

  void _say(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// A real sign-out when the app runs on a session; the gate then drops this
  /// page with the rest. The demo has none and only pretends.
  Future<void> _logOut() async {
    final session = Repositories.session;
    if (session == null) {
      // Not a pretend log-out: the demo has no account, and saying it
      // logged out while everything stays put read as broken.
      _say(SettingsScreen.demoLogOut);
      return;
    }
    await LogOut.run(session);
    // This page sits over the gate's own notice, so say it here.
    if (mounted && LogOut.failed.value) {
      _say("Couldn't log out. Check your connection.");
    }
  }

  /// The signed-in account in live mode; null in the demo, where every row
  /// shows [SettingsMock].
  Account? get _live => AccountSession.account.value;

  /// Who can see your trades. Live mode saves it and puts the toggle back
  /// if the save fails; the demo only flips it.
  Future<void> _setTradesPublic(bool public) async {
    final before = SettingsState.tradesPublic.value;
    SettingsState.tradesPublic.value = public;
    if (!AccountSession.live) return;
    try {
      await AccountSession.saveTradeVisibility(
        public ? TradeVisibility.public : TradeVisibility.private,
      );
    } on GatewayException catch (e) {
      SettingsState.tradesPublic.value = before;
      if (mounted) _say('Could not save: ${e.detail ?? e.error}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VistaTitleBar(
              title: 'Settings',
              onBack: () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: Listenable.merge([
                  SettingsState.notify,
                  SettingsState.notifyFrom,
                  SettingsState.liquidationWarning,
                  PriceAlerts.all,
                  SettingsState.tradesPublic,
                  AccountSession.account,
                  TradersSession.changes,
                  DisplayPrefs.chartMode,
                  DisplayPrefs.longOnRight,
                  Scenario.marketsLoadFails,
                ]),
                builder: (context, _) => ListView(
                  padding: EdgeInsets.fromLTRB(
                    VistaSpace.gutter,
                    VistaSpace.sm + VistaSpace.xs,
                    VistaSpace.gutter,
                    MediaQuery.paddingOf(context).bottom + VistaSpace.xl,
                  ),
                  children: [
                    _account(),
                    const VistaSettingsDivider(),
                    ValueListenableBuilder(
                      valueListenable: ProfileEdits.bio,
                      builder: (context, bio, _) => Text(
                        bio,
                        style: VistaType.bodyDense.copyWith(
                          color: VistaColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const VistaSettingsDivider(),
                    // Pre-existing, outside spec 2026-10-28 §7: this copies
                    // the server's address with no receiveCheck (the demo's
                    // mock address when no account is loaded), while Deposit
                    // below shows one only once verified. Gating or removing
                    // it is the repo owner's call.
                    VistaSettingRow(
                      title: 'Wallet',
                      subtitle: 'Tap to copy',
                      trailing: VistaSettingValue(
                        _live == null
                            ? SettingsMock.walletShort
                            : shortAddress(_live!.walletAddress),
                      ),
                      onTap: () {
                        Clipboard.setData(
                          ClipboardData(
                            text: _live?.walletAddress ?? SettingsMock.wallet,
                          ),
                        );
                        _say('Wallet address copied');
                      },
                    ),
                    const SizedBox(height: VistaSpace.sm),
                    const SettingsCashCard(),
                    VistaSettingRow(
                      title: 'Saved addresses',
                      trailing: const VistaSettingChevron(),
                      onTap: () =>
                          Navigator.of(context)
                              .push(SavedAddressesScreen.route()),
                    ),
                    const SizedBox(height: VistaSpace.md),
                    const PortfolioInvite(),
                    const SizedBox(height: VistaSpace.section),
                    _notifications(),
                    const VistaSettingsDivider(),
                    _display(),
                    const VistaSettingsDivider(),
                    _security(),
                    const VistaSettingsDivider(),
                    _legal(),
                    const VistaSettingsDivider(),
                    _help(),
                    const VistaSettingsDivider(),
                    const SizedBox(height: VistaSpace.section),
                    VistaSettingRow(
                      title: 'Log out',
                      titleColor: VistaColors.short,
                      verticalPadding: 13,
                      onTap: _logOut,
                    ),
                    // Presenter-only: fails the Explore list until Retry.
                    if (!AccountSession.live)
                      VistaSettingRow(
                        title: 'Simulate load failure',
                        verticalPadding: 10,
                        trailing: VistaSwitch(
                          value: Scenario.marketsLoadFails.value,
                          semanticLabel: 'Simulate load failure',
                          onChanged: (on) =>
                              Scenario.marketsLoadFails.value = on,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _account() {
    final counts = VistaType.secondary;
    final strong = counts.copyWith(
      color: VistaColors.textPrimary,
      fontWeight: FontWeight.w700,
    );
    return Row(
      children: [
        const OwnAvatar(
          size: 44,
          fallback: SizedBox.square(
            dimension: 44,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: VistaColors.surfaceRaised,
                shape: BoxShape.circle,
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
                _live?.displayName ?? Scenario.activePersona.value.handle,
                style: VistaType.bodyCalm.copyWith(fontWeight: FontWeight.w700),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text.rich(
                TextSpan(
                  style: counts,
                  children: [
                    TextSpan(
                      text: TradersSession.followingLabel,
                      style: strong,
                    ),
                    const TextSpan(text: ' Following    '),
                    TextSpan(text: TradersSession.followerLabel, style: strong),
                    const TextSpan(text: ' Followers'),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const SizedBox(width: VistaSpace.md),
        Semantics(
          button: true,
          label: 'Edit profile',
          excludeSemantics: true,
          child: VistaPressable(
            onTap: () async {
              final saved = await Navigator.of(context)
                  .push(EditProfileScreen.route());
              if (mounted && saved == true) _say('Profile updated');
            },
            child: SizedBox(
              height: VistaSize.tapTarget,
              child: Center(
                child: Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(
                    horizontal: VistaSpace.lg,
                  ),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: VistaColors.surfaceRaised,
                    borderRadius: BorderRadius.circular(VistaRadius.pill),
                  ),
                  child: Text('Edit', style: VistaType.bodyDense),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _notifications() {
    final notify = SettingsState.notify.value;
    final from = SettingsState.notifyFrom.value;
    return VistaExpandingSection(
      title: 'Notifications',
      subtitle: SettingsState.notifySummary,
      open: _open.contains(_Section.notifications),
      onToggle: () => _toggle(_Section.notifications),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Said no to the phone's prompt: only the phone's Settings can
          // turn them back on, so say where.
          ValueListenableBuilder(
            valueListenable: Push.permission,
            builder: (context, permission, _) =>
                permission == PushPermission.denied
                ? const Padding(
                    padding: EdgeInsets.only(bottom: VistaSpace.md),
                    child: VistaSettingRow(
                      title: 'Off on this phone',
                      subtitle:
                          "Turn them on in your phone's Settings, under "
                          'Vista, then Notifications',
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          for (final (i, (key, title, subtitle))
              in SettingsMock.categories.indexed) ...[
            if (i > 0) const VistaSettingsDivider(),
            VistaSettingRow(
              title: title,
              subtitle: subtitle,
              trailing: VistaSwitch(
                value: notify[key] ?? false,
                semanticLabel: '$title notifications',
                // Live mode saves the switch; the demo only flips it.
                // Turning one on is the moment to ask the phone.
                onChanged: (on) {
                  NotificationsSession.live
                      ? NotificationsSession.setPref(key, on).then((ok) {
                          if (!ok && mounted) _say('Could not save');
                        })
                      : SettingsState.setNotify(key, on);
                  if (on) {
                    Push.askFor(
                      context,
                      'Get ${title.toLowerCase()} notes on this phone.',
                    );
                  }
                },
              ),
            ),
            if (key == 'positions') _liquidationWarning(),
          ],
          const SizedBox(height: 24),
          const VistaSettingsHeading('Price alerts'),
          if (PriceAlerts.all.value.isEmpty)
            const VistaSettingRow(
              title: 'None yet',
              subtitle: "Set one from the bell on an asset's page",
            ),
          for (final (i, alert) in PriceAlerts.all.value.indexed) ...[
            if (i > 0) const VistaSettingsDivider(),
            VistaSettingRow(
              title: alert.title,
              subtitle: alert.everyTime ? 'Every time' : 'Once',
              trailing: Semantics(
                button: true,
                label: 'Delete alert: ${alert.title}',
                excludeSemantics: true,
                child: VistaPressable(
                  onTap: () => PriceAlerts.remove(alert),
                  child: SizedBox(
                    height: VistaSize.tapTarget,
                    child: Center(
                      child: Text(
                        'Delete',
                        style: VistaType.bodyMedium.copyWith(
                          color: VistaColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          const VistaSettingsHeading('Who notifies you'),
          for (final (i, MapEntry(key: handle, value: on))
              in from.entries.indexed) ...[
            if (i > 0) const VistaSettingsDivider(),
            VistaSettingRow(
              title: handle,
              trailing: VistaSwitch(
                value: on,
                semanticLabel: 'Notifications from $handle',
                onChanged: (v) => SettingsState.setNotifyFrom(handle, v),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Under Positions: how close to liquidation a position warns.
  Widget _liquidationWarning() {
    const options = SettingsState.liquidationWarningOptions;
    final value = SettingsState.liquidationWarning.value;
    return Padding(
      padding: const EdgeInsets.only(bottom: VistaSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const VistaSettingRow(
            title: 'Warn me before liquidation',
            subtitle:
                'How far the price has gone from your entry to '
                'liquidation',
          ),
          VistaSegmentedToggle(
            labels: [for (final o in options) o == null ? 'Off' : '$o%'],
            selectedIndex: options.indexOf(value),
            onChanged: (i) =>
                SettingsState.liquidationWarning.value = options[i],
          ),
        ],
      ),
    );
  }

  Widget _display() {
    return VistaExpandingSection(
      title: 'Display',
      open: _open.contains(_Section.display),
      onToggle: () => _toggle(_Section.display),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VistaSettingRow(
            title: 'Charts',
            subtitle: 'Candles or a line on every chart',
          ),
          VistaSegmentedToggle(
            labels: const ['Candles', 'Line'],
            selectedIndex: DisplayPrefs.chartMode.value == PlotMode.candles
                ? 0
                : 1,
            onChanged: (i) => DisplayPrefs.chartMode.value = i == 0
                ? PlotMode.candles
                : PlotMode.line,
          ),
          const VistaSettingsDivider(),
          VistaSettingRow(
            title: 'Long button',
            subtitle: 'Which side it sits on in a pair',
          ),
          VistaSegmentedToggle(
            labels: const ['Left', 'Right'],
            selectedIndex: DisplayPrefs.longOnRight.value ? 1 : 0,
            onChanged: (i) => DisplayPrefs.longOnRight.value = i == 1,
          ),
        ],
      ),
    );
  }

  Widget _security() {
    return VistaExpandingSection(
      title: 'Security',
      open: _open.contains(_Section.security),
      onToggle: () => _toggle(_Section.security),
      child: Column(
        children: [
          // Face ID (or fingerprint) to open Vista, kept on this phone.
          ListenableBuilder(
            listenable: Listenable.merge([AppLock.enabled, AppLock.biometric]),
            builder: (context, _) {
              final kind = AppLock.biometric.value;
              final none = kind == Biometric.none;
              return VistaSettingRow(
                title: kind.label,
                subtitle: none
                    ? "Set up ${kind.label} in your phone's Settings first"
                    : 'Ask for ${kind.label} when you open Vista',
                trailing: VistaSwitch(
                  value: AppLock.enabled.value,
                  semanticLabel: kind.label,
                  // Turning it on asks for Face ID once, so it's known to
                  // work before it can lock anyone out.
                  onChanged: (on) {
                    if (!none) AppLock.setEnabled(on);
                  },
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _legal() {
    final public = SettingsState.tradesPublic.value;
    return VistaExpandingSection(
      title: 'Legal and privacy',
      open: _open.contains(_Section.legal),
      onToggle: () => _toggle(_Section.legal),
      child: Column(
        children: [
          VistaSettingRow(
            title: 'Who can see your trades',
            subtitle: public
                ? 'Anyone. Needed for the leaderboard'
                : 'Nobody. You can still follow and trade',
            trailing: VistaSegmentedToggle(
              labels: const ['Public', 'Private'],
              selectedIndex: public ? 0 : 1,
              onChanged: (i) => _setTradesPublic(i == 0),
            ),
          ),
          // Posting a call puts it on the public record either way
          // (Terms §9).
          Padding(
            padding: const EdgeInsets.only(bottom: VistaSpace.lg),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                SettingsScreen.callsAlwaysPublic,
                style: VistaType.meta.copyWith(color: VistaColors.textMuted),
              ),
            ),
          ),
          const VistaSettingsDivider(),
          ValueListenableBuilder(
            valueListenable: Moderation.blocked,
            builder: (context, blocked, _) => VistaSettingRow(
              title: 'Blocked accounts',
              subtitle: blocked.isEmpty ? 'None' : '${blocked.length} blocked',
              trailing: const VistaSettingChevron(),
              onTap: () =>
                  Navigator.of(context).push(BlockedAccountsScreen.route()),
            ),
          ),
          const VistaSettingsDivider(),
          VistaSettingRow(
            title: 'Terms of service',
            subtitle: _live == null || _live!.termsCurrent
                ? 'Accepted   version ${_live?.termsVersion ?? SettingsMock.termsVersion}'
                : 'Update needed   you accepted ${_live!.termsVersion}',
            trailing: const VistaSettingChevron(),
            onTap: () => showLegalDoc(context, LegalDoc.terms),
          ),
          const VistaSettingsDivider(),
          VistaSettingRow(
            title: 'Privacy policy',
            trailing: const VistaSettingChevron(),
            onTap: () => showLegalDoc(context, LegalDoc.privacy),
          ),
          const VistaSettingsDivider(),
          VistaSettingRow(
            title: 'Region',
            subtitle: 'Where you told us you live',
            trailing: VistaSettingValue(_live?.country ?? SettingsMock.country),
          ),
          const VistaSettingsDivider(),
          VistaSettingRow(
            title: 'Delete account',
            titleColor: VistaColors.short,
            onTap: () => showDeleteAccountSheet(context),
          ),
        ],
      ),
    );
  }

  Widget _help() {
    return VistaExpandingSection(
      title: 'Help and support',
      open: _open.contains(_Section.help),
      onToggle: () => _toggle(_Section.help),
      child: Column(
        children: [
          VistaSettingRow(
            title: 'How Vista works',
            trailing: const VistaSettingChevron(),
            onTap: () =>
                Navigator.of(context).push(HowVistaWorksScreen.route()),
          ),
          const VistaSettingsDivider(),
          // Only once there is one to open.
          if (SupportLinks.web(SupportLinks.helpUrl) case final help?) ...[
            VistaSettingRow(
              title: 'Help center',
              trailing: const VistaSettingChevron(),
              onTap: () =>
                  launchUrl(help, mode: LaunchMode.externalApplication),
            ),
            const VistaSettingsDivider(),
          ],
          // Both write to support; until this build has its address they
          // say so instead of going nowhere.
          for (final (i, (title, subject)) in const [
            ('Contact support', 'Vista support'),
            ('Report a problem', 'Problem report'),
          ].indexed) ...[
            if (i > 0) const VistaSettingsDivider(),
            VistaSettingRow(
              title: title,
              subtitle: SupportLinks.hasEmail
                  ? SupportLinks.email
                  : 'Support email not set up in this build',
              trailing: SupportLinks.hasEmail
                  ? const VistaSettingChevron()
                  : null,
              onTap: SupportLinks.hasEmail
                  ? () => SupportLinks.write(
                      context,
                      subject: subject,
                      body: i == 1
                          ? SupportLinks.problemReport(version: _version)
                          : '',
                    )
                  : null,
            ),
          ],
          const VistaSettingsDivider(),
          VistaSettingRow(
            title: 'Version',
            trailing: VistaSettingValue(_version),
          ),
        ],
      ),
    );
  }
}
