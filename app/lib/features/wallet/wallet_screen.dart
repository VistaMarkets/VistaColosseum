import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/repositories.dart';
import '../../app_config.dart';
import '../../auth/auth_session.dart';
import '../../charting/charting.dart';
import '../../design_system/design_system.dart';
import 'address_qr.dart';
import 'deposit_receive_panel.dart';
import 'wallet_controller.dart';
import 'wallet_repository.dart';

/// The user's embedded Solana wallets as the sign-in SDK reports them. A
/// real one reads Privy's `embeddedSolanaWallets[].address`; `vista/app`
/// has no Privy SDK yet, so none ships and the screen is given null.
///
/// A plain getter, as `PrivyUser.embeddedSolanaWallets` is in the root
/// app's `privy_flutter` 0.11.0 (changes arrive on its `authStateStream`).
/// Polling is decided only when the screen opens or resumes, and an empty
/// list is a mismatch. A list that changes while the screen is up hides or
/// shows the address at the next rebuild, but polling neither stops nor
/// starts until the next resume (review QP4R2-11). Whether the real port is
/// observable or reports a wallet still being created is settled with that
/// SDK work (spec §7, separate and open).
abstract interface class EmbeddedWalletsPort {
  List<String> get solanaAddresses;
}

/// Whether the served address may be shown for deposits (spec 2026-10-28
/// §7). Funds sent to a wrong address are gone, so the server's word alone
/// is not enough: it must equal, byte for byte, a wallet the SDK reports.
enum ReceiveCheck {
  /// Matches an SDK wallet: show it.
  verified,

  /// No SDK on a dev build's dev-token session: show it under the dev
  /// banner. Any non-release build of the dev env counts, profile included
  /// ([AppConfig.devTools] is `!kReleaseMode && env == AppEnv.dev`); which
  /// builds demos and QA hand out, against mainnet, is the owner's open
  /// decision (spec, "Unverified receive address in dev builds").
  devUnverified,

  /// The SDK reports other wallets: hard error, no address.
  mismatch,

  /// No SDK and not a dev session: hard error, no address.
  unverifiable,
}

ReceiveCheck receiveCheck({
  required String address,
  required EmbeddedWalletsPort? embeddedWallets,
  required AuthSession? session,
  required bool devTools,
}) {
  if (embeddedWallets case final port?) {
    return port.solanaAddresses.contains(address)
        ? ReceiveCheck.verified
        : ReceiveCheck.mismatch;
  }
  return session is DevTokenAuthSession && devTools
      ? ReceiveCheck.devUnverified
      : ReceiveCheck.unverifiable;
}

/// What to tell the sender, word for word (spec §7).
const depositWarning =
    'Send only USDC or SOL on the Solana network. Other tokens will show as '
    'unsupported and cannot be traded.';

/// Settings › Deposit: the receive address, the live balance and the
/// deposit history.
///
/// Fail-closed: until the address passes [receiveCheck] the whole screen
/// is an error and nothing else is read, since a balance or history for an
/// address the user cannot verify is no safer to show than the address.
/// Polls only while visible: from show to dispose, paused while the app is
/// not in the foreground.
///
/// A `401` goes through `GatewayClient.onError` as everywhere else (spec
/// §7), and signing out pops no pushed route, so this screen stays up until
/// Back: the address stays shown and the failing polls leave the balance
/// stale. Closing it on sign-out is app-wide navigation (`AppGate`).
class WalletScreen extends StatefulWidget {
  const WalletScreen({
    super.key,
    required this.repository,
    this.session,
    this.embeddedWallets,
    this.devTools,
    this.frames,
    this.receiveOnly = false,
  });

  final WalletRepository repository;

  /// The `/v1/ws` `balances` subscription, held while the screen polls
  /// ([WalletController.frames]); null keeps it REST only.
  final Stream<String> Function()? frames;

  /// The signed-in session; only a dev-token session on a dev build may
  /// show an unverified address.
  final AuthSession? session;
  final EmbeddedWalletsPort? embeddedWallets;

  /// [AppConfig.devTools] unless a test says otherwise.
  final bool? devTools;

  /// The deposit entry opens directly on the receive address. The full
  /// wallet still exposes its balance, unsupported tokens, and history.
  final bool receiveOnly;

  static Route<void> route({bool receiveOnly = false}) => CupertinoPageRoute(
    builder: (_) => WalletScreen(
      repository: Repositories.wallet,
      session: Repositories.session,
      frames: Repositories.walletFrames,
      receiveOnly: receiveOnly,
    ),
  );

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen>
    with WidgetsBindingObserver {
  late final _c = WalletController(widget.repository, frames: widget.frames);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _open();
  }

  ReceiveCheck _check(Wallet w) => receiveCheck(
    address: w.walletAddress,
    embeddedWallets: widget.embeddedWallets,
    session: widget.session,
    devTools: widget.devTools ?? AppConfig.devTools,
  );

  bool _shows(ReceiveCheck c) =>
      c == ReceiveCheck.verified || c == ReceiveCheck.devUnverified;

  /// Reads the address if it isn't yet, then polls if it may be shown and
  /// the app is in the foreground.
  Future<void> _open() async {
    if (_c.wallet == null) await _c.loadWallet();
    final w = _c.wallet;
    final state = WidgetsBinding.instance.lifecycleState;
    final visible = state == null || state == AppLifecycleState.resumed;
    if (!widget.receiveOnly &&
        mounted &&
        visible &&
        w != null &&
        _shows(_check(w))) {
      _c.start();
    }
  }

  /// Any state but `resumed` stops polling and closes the socket (Phase 4
  /// ruling QP4R3-11), so each `inactive` flap spends one of the Gateway's
  /// 10 upgrades per minute per subject on `resumed`. Past that the upgrade
  /// is refused with `429` and retried at the next tick, while REST polling
  /// carries on. Keeping the socket through `inactive` is an open owner
  /// decision (review QF5-11).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    state == AppLifecycleState.resumed ? _open() : _c.stop();
  }

  void _retry() {
    _c.retry();
    _open();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c.dispose();
    super.dispose();
  }

  void _back() => Navigator.of(context).maybePop();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: VistaSize.tapTarget,
              child: VistaTitleBar(
                onBack: _back,
                title: widget.receiveOnly ? 'Deposit crypto' : 'Wallet',
              ),
            ),
            Expanded(
              child: ListenableBuilder(listenable: _c, builder: _body),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, Widget? _) {
    if (_c.gate case final gate?) {
      // Spec §7: only REGION_UNVERIFIED asks for a retry. Every other gate,
      // WALLET_NOT_READY included, stops polling until the screen reopens.
      return gate == 'REGION_UNVERIFIED'
          ? _message(walletGates[gate]!, action: 'Try again', onAction: _retry)
          : _message(walletGates[gate]!);
    }
    final w = _c.wallet;
    if (w == null) {
      return _c.walletError == null
          ? Center(child: Text('Loading your wallet…', style: _muted))
          : _message(
              "Couldn't load your deposit address",
              action: 'Try again',
              onAction: _open,
            );
    }
    final check = _check(w);
    return switch (check) {
      ReceiveCheck.mismatch => _message(
        "This address doesn't match your wallet",
        detail:
            "For your safety it isn't shown. Don't send funds to an "
            'address from anywhere else; contact support.',
      ),
      ReceiveCheck.unverifiable => _message(
        "This build can't verify your wallet",
        detail:
            'Your deposit address is shown only once the app can match it '
            'to the wallet you signed in with.',
      ),
      ReceiveCheck.verified || ReceiveCheck.devUnverified => ListView(
        padding: EdgeInsets.fromLTRB(
          VistaSpace.gutter,
          widget.receiveOnly ? 14 : VistaSpace.md,
          VistaSpace.gutter,
          MediaQuery.paddingOf(context).bottom + VistaSpace.xl,
        ),
        children: [
          ..._receive(w, dev: check == ReceiveCheck.devUnverified),
          if (!widget.receiveOnly) ...[
            const SizedBox(height: VistaSpace.section),
            ..._balance(),
            ..._unsupported(),
            ..._deposits(),
          ],
        ],
      ),
    };
  }

  /// A full-screen state with one action, Back unless [action] is given.
  Widget _message(
    String message, {
    String? detail,
    String? action,
    VoidCallback? onAction,
  }) => Center(
    child: VistaEmptyState(
      message: message,
      detail: detail,
      actionLabel: action ?? 'Back',
      onAction: onAction ?? _back,
    ),
  );

  List<Widget> _receive(Wallet w, {required bool dev}) => [
    if (!widget.receiveOnly) const VistaSectionHead(title: 'DEPOSIT ADDRESS'),
    if (dev)
      Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: VistaSpace.md),
        padding: const EdgeInsets.all(VistaSpace.md),
        decoration: BoxDecoration(
          color: VistaColors.favorite,
          borderRadius: BorderRadius.circular(VistaRadius.md),
        ),
        child: Text(
          'dev build: address not verified',
          style: VistaType.bodyStrong.copyWith(color: VistaColors.ink),
        ),
      ),
    if (widget.receiveOnly) ...[
      DepositReceivePanel(address: w.walletAddress, warning: depositWarning),
      const SizedBox(height: 16),
      TextButton(
        onPressed: () => Navigator.of(context).push(
          CupertinoPageRoute<void>(
            builder: (_) => WalletScreen(
              repository: widget.repository,
              session: widget.session,
              embeddedWallets: widget.embeddedWallets,
              devTools: widget.devTools,
              frames: widget.frames,
            ),
          ),
        ),
        child: Text('View wallet ›', style: VistaType.bodyDense),
      ),
    ] else ...[
      Center(child: AddressQr(w.walletAddress)),
      const SizedBox(height: VistaSpace.lg),
      // Not selectable: part of a Solana address is almost always another
      // valid one, so it leaves only whole, by Copy or the QR.
      Text(w.walletAddress, style: _mono, textAlign: TextAlign.center),
      const SizedBox(height: VistaSpace.lg),
      VistaPillButton(
        label: 'Copy address',
        onPressed: () async {
          final messenger = ScaffoldMessenger.of(context);
          // Says copied only once the copy lands: a failed one leaves the old
          // clipboard, which may hold a different address.
          var said =
              'Address copied. Check the first and last characters where you '
              'paste it.';
          try {
            await Clipboard.setData(ClipboardData(text: w.walletAddress));
          } on Exception {
            said = "Couldn't copy the address";
          }
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(said)));
        },
      ),
      const SizedBox(height: VistaSpace.lg),
      Text(depositWarning, style: _secondary),
    ],
  ];

  List<Widget> _balance() {
    final view = _c.view;
    final b = _c.balance;
    return [
      Row(
        children: [
          const Expanded(child: VistaSectionHead(title: 'BALANCE')),
          if (view == BalanceView.live) _badge('Live', VistaColors.long),
          if (view == BalanceView.stale) _badge('Stale', VistaColors.favorite),
        ],
      ),
      switch (view) {
        BalanceView.loading => Text('Reading your balance…', style: _muted),
        BalanceView.error => VistaEmptyState(
          message: "Couldn't read your balance",
          detail:
              "We'll keep trying every ${walletPollInterval.inSeconds} "
              'seconds.',
          actionLabel: 'Try again',
          onAction: _c.poll,
        ),
        BalanceView.live || BalanceView.stale => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final a in [b!.sol, b.usdc])
              // One per line, so an amount keeps the user's text size
              // unless it is too long for the full width; then it shrinks
              // rather than being cut off, since an ellipsized figure would
              // hide digits of a balance.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: VistaMetric(
                  label: a.symbol,
                  value: a.amount.text,
                  large: true,
                ),
              ),
            const SizedBox(height: VistaSpace.sm),
            Text('Slot ${b.slot} · ${_time(b.slotTime)}', style: _muted),
            if (view == BalanceView.stale)
              Text(
                'Not up to date. Showing the last good read.',
                style: _muted,
              ),
          ],
        ),
      },
    ];
  }

  List<Widget> _unsupported() {
    final b = _c.balance;
    if (b == null || b.unsupported.isEmpty) return const [];
    return [
      const SizedBox(height: VistaSpace.section),
      const VistaSectionHead(title: 'UNSUPPORTED TOKENS'),
      Text('Not tradeable. Shown by mint only.', style: _muted),
      for (final u in b.unsupported)
        Padding(
          padding: const EdgeInsets.only(top: VistaSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(u.mint, style: _mono),
              Text(
                'Raw amount ${u.amountRaw} · decimals ${u.decimals}',
                style: _muted,
              ),
            ],
          ),
        ),
      if (b.unsupportedTruncated)
        Padding(
          padding: const EdgeInsets.only(top: VistaSpace.md),
          child: Text('More unsupported tokens not shown.', style: _muted),
        ),
    ];
  }

  List<Widget> _deposits() {
    final rows = _c.deposits;
    if (rows == null) return const [];
    return [
      const SizedBox(height: VistaSpace.section),
      const VistaSectionHead(title: 'DEPOSITS'),
      if (_historyBanner(_c.history) case final banner?)
        Padding(
          padding: const EdgeInsets.only(bottom: VistaSpace.md),
          child: Text(
            banner,
            style: VistaType.bodyStrong.copyWith(color: VistaColors.favorite),
          ),
        ),
      if (rows.isEmpty) Text('No deposits yet', style: _muted),
      for (final d in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: VistaSpace.sm),
          child: Row(
            children: [
              // Shrinks rather than wraps: a figure broken across lines
              // reads as two.
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '+${d.amount.text} ${d.asset}',
                    style: VistaType.figures(VistaType.bodyStrong),
                  ),
                ),
              ),
              Text(_date(d.blockTime), style: _muted),
            ],
          ),
        ),
      if (_c.nextBefore != null)
        VistaPillButton(label: 'Load more', onPressed: _c.loadMore),
      if (_c.loadMoreFailed)
        Text("Couldn't load more deposits. Try again.", style: _muted),
    ];
  }

  /// The server's history state as a banner; none when OK.
  static String? _historyBanner(HistoryState? h) => switch (h) {
    HistoryState.degraded => 'Deposit detection delayed',
    HistoryState.catchingUp => 'Deposit history catching up',
    HistoryState.ok || null => null,
  };

  Widget _badge(String label, Color color) =>
      Text(label, style: VistaType.labelStrong.copyWith(color: color));

  static TextStyle get _muted =>
      VistaType.caption.copyWith(color: VistaColors.textMuted);

  static TextStyle get _secondary =>
      VistaType.bodyRegular.copyWith(color: VistaColors.textSecondary);

  /// Addresses and mints in a fixed-width face, so lookalike characters
  /// line up and a reader can compare them.
  static TextStyle get _mono => VistaType.bodyRegular.copyWith(
    fontFamily: VistaType.monoFamily,
    fontFamilyFallback: const [VistaType.numberFamily],
  );

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// "10:00:05", on the phone's clock face (display only, never compared).
  static String _time(DateTime t) {
    final l = t.toLocal();
    return '${_two(l.hour)}:${_two(l.minute)}:${_two(l.second)}';
  }

  /// "Oct 28, 2026, 10:00": with the year, since "Load more" pages back
  /// without limit.
  static String _date(DateTime t) {
    final l = t.toLocal();
    return '${monthAbbrs[l.month - 1]} ${l.day}, ${l.year}, '
        '${_two(l.hour)}:${_two(l.minute)}';
  }
}
