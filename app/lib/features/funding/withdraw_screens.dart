import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app_shell.dart';
import '../../design_system/design_system.dart';
import '../portfolio/portfolio_screen.dart';
import '../share/system_share.dart';
import 'cashout_screens.dart';
import 'funding.dart';
import 'funding_repository.dart';
import 'funding_receipt.dart';
import 'funding_widgets.dart';
import 'scan_address_screen.dart';
import 'step_up.dart';
import 'withdrawal_intent.dart';

String _short(String a) =>
    a.length <= 9 ? a : '${a.substring(0, 4)}…${a.substring(a.length - 4)}';

/// [d] without trailing zeros, at most [places] places.
String _amount(Decimal d, {int places = 6}) {
  final s = d.round(scale: places).toString();
  if (!s.contains('.')) return s;
  return s.replaceFirst(RegExp(r'\.?0+$'), '');
}

String _money(Decimal d, FundingAsset a) {
  final places = a == FundingAsset.usdc ? 2 : 6;
  final fixed = d.round(scale: places).toStringAsFixed(places);
  final parts = fixed.split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final frac = a == FundingAsset.usdc
      ? parts[1]
      : parts[1].replaceFirst(RegExp(r'0+$'), '');
  return frac.isEmpty ? whole : '$whole.$frac';
}

/// [d] to the asset's on-chain decimals, trailing zeros dropped: exactly
/// what is sent, for the Review screen and Max.
String _exact(Decimal d, FundingAsset a) => _amount(d, places: a.decimals);

String _fee(Withdrawable w) => '${_amount(w.feeSol, places: 9)} SOL';

/// "Usable in 23h 59m" for an address still in its wait.
String waitLabel(Duration left) {
  if (left.inMinutes < 1) return 'Usable in under a minute';
  final h = left.inHours;
  final m = left.inMinutes % 60;
  return h > 0 ? 'Usable in ${h}h ${m}m' : 'Usable in ${m}m';
}

/// Withdraw, from Settings. Where cash-out is offered, a choice comes first:
/// cash out to a card or bank, or send to a wallet. The wallet path opens
/// the first-time sheet when nothing is saved yet, else the amount screen.
Future<void> openWithdraw(BuildContext context, {FundingRepository? repo}) {
  final r = repo ?? Funding.repository;
  if (r.supportsCashOut) {
    return showWithdrawChooser(
      context,
      repository: repo,
      toWallet: (c) => _toWallet(c, repo),
    );
  }
  return _toWallet(context, repo);
}

Future<void> _toWallet(BuildContext context, FundingRepository? repo) async {
  final r = repo ?? Funding.repository;
  final nav = Navigator.of(context);
  List<SavedAddress> saved;
  try {
    saved = await r.addresses();
  } catch (e) {
    if (!context.mounted) return;
    await showFundingProblem(context, FundingProblem.of(e));
    return;
  }
  if (!context.mounted) return;
  if (saved.isEmpty) {
    await showWithdrawIntro(context, repository: repo);
  } else {
    await nav.push(WithdrawAmountScreen.route(repository: repo));
  }
}

/// A refusal that stops the flow (B9, C7, C8 and the gate tokens).
Future<void> showFundingProblem(BuildContext context, FundingProblem p) =>
    showVistaSheet<void>(
      context,
      color: VistaColors.control,
      builder: (sheet) => FundingSheetBody(
        children: [
          Text(p.title, style: VistaType.sectionCalm),
          fundingNote(p.body),
          if (p.isOrdersOpen) ...[
            VistaPrimaryButton(
              label: 'View orders',
              action: true,
              onPressed: () {
                final nav = Navigator.of(sheet);
                nav.popUntil((r) => r.isFirst);
                AppShell.tab.value = AppShell.portfolio;
                nav.push(PortfolioListsScreen.route(initialTab: 1));
              },
            ),
            VistaPillButton(
              label: 'Not now',
              onPressed: () => Navigator.of(sheet).pop(),
            ),
          ] else
            VistaPrimaryButton(
              label: 'OK',
              action: true,
              onPressed: () => Navigator.of(sheet).pop(),
            ),
        ],
      ),
    );

/// B1 · Withdraw, first time: how saved addresses work.
Future<void> showWithdrawIntro(
  BuildContext context, {
  FundingRepository? repository,
}) => showVistaSheet<void>(
  context,
  color: VistaColors.background,
  builder: (sheet) => FundingSheetBody(
    brand: true,
    gap: 16,
    children: [
      Text('Withdraw', style: VistaType.sectionCalm),
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 220),
        child: FundingCard(
          color: FundingCard.inset,
          gap: 16,
          children: const [
            _Point(
              1,
              'Add your wallet address',
              'Paste the Solana address of the wallet or exchange you’re '
                  'sending to.',
            ),
            _Point(
              2,
              'Save it',
              'We email you whenever an address is added.',
            ),
            _Point(
              3,
              'Send USDC or SOL',
              'Use it straight away. We email you each time money leaves your '
                  'wallet.',
            ),
          ],
        ),
      ),
      VistaPrimaryButton(
        height: 52,
        label: 'Add an address',
        action: true,
        onPressed: () {
          final nav = Navigator.of(sheet);
          nav.pop();
          nav.push(AddAddressScreen.route(repository: repository));
        },
      ),
      fundingFine(
        'Saving an address needs a verified email.',
        align: TextAlign.center,
      ),
    ],
  ),
);

class _Point extends StatelessWidget {
  const _Point(this.n, this.title, this.detail);

  final int n;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: VistaColors.surfaceRaised,
          shape: BoxShape.circle,
        ),
        child: Text('$n', style: VistaType.bodyStrong),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: VistaType.bodyDense.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 3),
            Text(
              detail,
              style: VistaType.bodyMedium.copyWith(
                color: VistaColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

/// B2 · Add an address. The phone's own Face ID check that used to follow
/// (B3) is gone (owner, 2026-12-07): the save is confirmed by the step-up
/// proof alone.
class AddAddressScreen extends StatefulWidget {
  const AddAddressScreen({
    super.key,
    this.repository,
    this.stepUp,
    this.scan,
  });

  final FundingRepository? repository;

  /// Where the step-up proof comes from; [Funding.stepUp] unless a test
  /// says otherwise.
  final StepUpPort? stepUp;

  /// Reads an address off a QR code; the camera unless a test says otherwise.
  final Future<String?> Function(BuildContext context)? scan;

  static Route<void> route({FundingRepository? repository}) =>
      CupertinoPageRoute(
        builder: (_) => AddAddressScreen(repository: repository),
      );

  @override
  State<AddAddressScreen> createState() => _AddAddressScreenState();
}

class _AddAddressScreenState extends State<AddAddressScreen> {
  FundingRepository get _repo => widget.repository ?? Funding.repository;
  final _address = TextEditingController();
  final _label = TextEditingController();
  bool _busy = false;
  FundingProblem? _problem;

  bool get _isSolana => solanaAddress.hasMatch(_address.text.trim());

  @override
  void dispose() {
    _address.dispose();
    _label.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (!mounted || text == null || text.isEmpty) return;
    setState(() {
      _address.text = text;
      _problem = null;
    });
  }

  Future<void> _scan() async {
    FocusScope.of(context).unfocus();
    final address =
        await (widget.scan ??
            (c) => Navigator.of(c).push(ScanAddressScreen.route()))(context);
    if (address == null || !mounted) return;
    setState(() {
      _address.text = address;
      _problem = null;
    });
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    final stepUp = widget.stepUp ?? Funding.stepUp;
    if (!await stepUp.available()) {
      if (mounted) {
        setState(() {
          _busy = false;
          _problem = FundingProblem.stepUpUnavailable;
        });
      }
      return;
    }
    try {
      final address = _address.text.trim();
      // The save needs a step-up proof (VBE audit F-01). With none to give,
      // say so and send nothing: the Gateway would refuse it anyway.
      final proof = await stepUp.proofForSave(address);
      if (proof == null) {
        if (mounted) {
          setState(() {
            _busy = false;
            _problem = FundingProblem.stepUpUnavailable;
          });
        }
        return;
      }
      final label = _label.text.trim();
      final saved = await _repo.saveAddress(
        address,
        label: label.isEmpty ? null : label,
        stepUpProof: proof,
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      // Saved, not usable yet: straight on to how much to send. The Gateway
      // holds a new address for a cooling-off, and the amount screen keeps
      // Review off while `SavedAddress.readyAt` is false. Once it is true, a
      // withdrawal can still be refused `409 DESTINATION_COOLING_OFF`.
      Navigator.of(context).pushReplacement(
        WithdrawAmountScreen.route(
          repository: widget.repository,
          addressId: saved.id,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _problem = FundingProblem.of(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final filled = _address.text.trim().isNotEmpty;
    return FundingScaffold(
      title: 'Add an address',
      contentTop: 22,
      contentGap: 0,
      content: [
        Text('SOLANA ADDRESS', style: VistaType.monoLabel),
        const SizedBox(height: 6),
        _Field(
          controller: _address,
          hint: 'Paste or scan an address',
          multiline: true,
          action: 'Paste',
          onAction: _paste,
          onScan: _scan,
          onChanged: (_) => setState(() => _problem = null),
        ),
        if (filled) ...[
          const SizedBox(height: 10),
          _Check(
            ok: _isSolana,
            text: _isSolana
                ? 'A Solana wallet address'
                : 'Not a Solana address. Check you copied the whole thing.',
          ),
        ],
        const SizedBox(height: 24),
        Text('NAME (OPTIONAL)', style: VistaType.monoLabel),
        const SizedBox(height: 6),
        _Field(controller: _label, hint: 'For example, Coinbase'),
        const SizedBox(height: 16),
        if (_problem != null)
          FundingCallout(
            title: _problem!.title,
            body: _problem!.body,
            tone: CalloutTone.danger,
          )
        else
          const FundingCallout(
            title: 'What happens next',
            body:
                'We email you that this address was added. Then choose how '
                'much to send.',
          ),
        const SizedBox(height: 12),
        fundingFine(
          'Check the address against the one your exchange or wallet shows. '
          'Sending to the wrong address can’t be undone.',
        ),
      ],
      footer: [
        VistaPrimaryButton(
          height: 52,
          label: _busy ? 'Saving…' : 'Save address',
          action: true,
          enabled: _isSolana && !_busy,
          onPressed: _save,
        ),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.hint,
    this.multiline = false,
    this.action,
    this.onAction,
    this.onScan,
    this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final bool multiline;
  final String? action;
  final VoidCallback? onAction;

  /// Shows a scan button that calls this.
  final VoidCallback? onScan;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minHeight: multiline ? 84 : 52),
    padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
    decoration: BoxDecoration(
      color: VistaColors.surface,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            minLines: multiline ? 2 : 1,
            maxLines: multiline ? 3 : 1,
            textInputAction: multiline
                ? TextInputAction.next
                : TextInputAction.done,
            autocorrect: false,
            enableSuggestions: false,
            style: multiline ? VistaType.monoValue : VistaType.bodyCalm,
            cursorColor: VistaColors.accent,
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: hint,
              // The hint at the size of what's typed, in the text face
              // (a sentence never sets in mono).
              hintStyle: (multiline ? VistaType.monoValue : VistaType.bodyCalm)
                  .copyWith(
                    fontFamily: VistaType.fontFamily,
                    letterSpacing: 0,
                    color: VistaColors.textPlaceholder,
                  ),
            ),
          ),
        ),
        if (action != null)
          TextFieldTapRegion(
            child: VistaPaperPill(
              label: action!,
              raised: true,
              onPressed: onAction,
            ),
          ),
        if (onScan != null)
          IconButton(
            onPressed: onScan,
            tooltip: 'Scan a QR code',
            icon: const Icon(
              Icons.qr_code_scanner_rounded,
              color: VistaColors.accent,
            ),
          ),
      ],
    ),
  );
}

class _Check extends StatelessWidget {
  const _Check({required this.ok, required this.text});

  final bool ok;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(
        ok ? Icons.check_rounded : Icons.error_outline_rounded,
        size: 16,
        color: ok ? VistaColors.paper : VistaColors.ember,
      ),
      const SizedBox(width: 4),
      Expanded(
        child: Text(
          text,
          style: VistaType.secondary.copyWith(
            color: ok ? VistaColors.textMuted : VistaColors.ember,
          ),
        ),
      ),
    ],
  );
}

/// A saved address with its state (FundingAddressRow).
class SavedAddressRow extends StatelessWidget {
  const SavedAddressRow({
    super.key,
    required this.address,
    required this.now,
    this.onTap,
    this.trailing,
    this.brand = false,
  });

  final SavedAddress address;
  final DateTime now;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool brand;

  @override
  Widget build(BuildContext context) {
    final ready = address.readyAt(now);
    final row = Container(
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: brand ? 14 : 16),
      decoration: BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.circular(16),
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
            alignment: Alignment.center,
            child: brand
                ? Text(
                    address.name.characters.firstOrNull?.toUpperCase() ?? '–',
                    style: VistaType.bodyCalm.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  )
                : const Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 20,
                    color: VistaColors.textPrimary,
                  ),
          ),
          const SizedBox(width: VistaSpace.xl),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  address.name,
                  style: VistaType.rowStrong.copyWith(fontSize: 15),
                ),
                const SizedBox(height: 2),
                Text(
                  _short(address.address),
                  style: VistaType.bodyMedium.copyWith(
                    color: VistaColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (brand && ready)
            Text(
              'READY',
              style: VistaType.monoLabel.copyWith(fontSize: VistaType.minSize),
            )
          else
            Flexible(
              child: FundingStatusChip(
                ready ? 'Ready' : waitLabel(address.usableAt.difference(now)),
                tone: ready ? FundingTone.positive : FundingTone.waiting,
              ),
            ),
          ?trailing,
        ],
      ),
    );
    return onTap == null
        ? row
        : Semantics(
            button: true,
            child: VistaPressable(onTap: onTap!, child: row),
          );
  }
}

/// B4 · Saved addresses: their state, swipe to remove, add another.
class SavedAddressesScreen extends StatefulWidget {
  const SavedAddressesScreen({
    super.key,
    this.justSaved = false,
    this.repository,
    this.now,
  });

  final bool justSaved;
  final FundingRepository? repository;
  final DateTime Function()? now;

  static Route<void> route({
    bool justSaved = false,
    FundingRepository? repository,
  }) => CupertinoPageRoute(
    builder: (_) =>
        SavedAddressesScreen(justSaved: justSaved, repository: repository),
  );

  @override
  State<SavedAddressesScreen> createState() => _SavedAddressesScreenState();
}

class _SavedAddressesScreenState extends State<SavedAddressesScreen> {
  FundingRepository get _repo => widget.repository ?? Funding.repository;
  DateTime _now() => (widget.now ?? DateTime.now)();
  List<SavedAddress>? _list;
  FundingProblem? _problem;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final l = await _repo.addresses();
      if (mounted) setState(() => _list = l);
    } catch (e) {
      if (mounted) setState(() => _problem = FundingProblem.of(e));
    }
  }

  Future<bool> _confirmRemove(SavedAddress a) async =>
      await showVistaSheet<bool>(
        context,
        color: VistaColors.control,
        builder: (sheet) => FundingSheetBody(
          children: [
            Text('Remove ${a.name}?', style: VistaType.sectionCalm),
            fundingNote(
              'It’s removed straight away. You can add it again any time.',
            ),
            VistaPrimaryButton(
              label: 'Remove',
              onPressed: () => Navigator.of(sheet).pop(true),
            ),
            VistaPillButton(
              label: 'Keep it',
              onPressed: () => Navigator.of(sheet).pop(false),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final now = _now();
    final list = _list;
    final newest = (list == null || list.isEmpty)
        ? null
        : list.reduce((a, b) => a.createdAt.isAfter(b.createdAt) ? a : b);
    return FundingScaffold(
      title: 'Saved addresses',
      content: [
        if (widget.justSaved && newest != null && !newest.readyAt(now))
          FundingCallout(
            title: 'Address saved',
            body:
                'We emailed you about it. It can receive money '
                '${waitLabel(newest.usableAt.difference(now)).replaceFirst('Usable in', 'in')}.',
          ),
        if (_problem != null)
          FundingCallout(
            title: _problem!.title,
            body: _problem!.body,
            tone: CalloutTone.danger,
          ),
        if (list == null && _problem == null)
          const Center(child: CircularProgressIndicator.adaptive()),
        if (list != null && list.isEmpty)
          fundingNote('No saved addresses yet.', align: TextAlign.center),
        for (final a in list ?? const <SavedAddress>[])
          Dismissible(
            key: ValueKey(a.id),
            direction: DismissDirection.endToStart,
            confirmDismiss: (_) => _confirmRemove(a),
            onDismissed: (_) async {
              setState(() => _list = [...list!]..remove(a));
              try {
                await _repo.removeAddress(a.id);
              } catch (e) {
                if (mounted) setState(() => _problem = FundingProblem.of(e));
                _load();
              }
            },
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: VistaSpace.section),
              decoration: BoxDecoration(
                color: VistaColors.short,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                'Remove',
                style: VistaType.rowStrong.copyWith(
                  color: VistaColors.onAccent,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SavedAddressRow(
                  address: a,
                  now: now,
                  onTap: a.readyAt(now)
                      ? () => Navigator.of(context).push(
                          WithdrawAmountScreen.route(
                            repository: widget.repository,
                            addressId: a.id,
                          ),
                        )
                      : null,
                ),
              ],
            ),
          ),
        fundingFine('Swipe left to remove an address. You can save up to 10.'),
      ],
      footer: [
        VistaPillButton(
          label: 'Add an address',
          onPressed: () =>
              Navigator.of(context).pushReplacement(AddAddressScreen.route()),
        ),
      ],
    );
  }
}

/// B5 · Withdraw amount, with its states: over balance (C1), SOL Max (C2),
/// address waiting (C3), loading (C4) and balance unavailable (C10).
class WithdrawAmountScreen extends StatefulWidget {
  const WithdrawAmountScreen({
    super.key,
    this.repository,
    this.addressId,
    this.now,
  });

  final FundingRepository? repository;

  /// The address to start with; else the first ready one.
  final String? addressId;
  final DateTime Function()? now;

  static Route<void> route({
    FundingRepository? repository,
    String? addressId,
  }) => CupertinoPageRoute(
    builder: (_) =>
        WithdrawAmountScreen(repository: repository, addressId: addressId),
  );

  @override
  State<WithdrawAmountScreen> createState() => _WithdrawAmountScreenState();
}

class _WithdrawAmountScreenState extends State<WithdrawAmountScreen> {
  FundingRepository get _repo => widget.repository ?? Funding.repository;
  DateTime _now() => (widget.now ?? DateTime.now)();

  Map<FundingAsset, Withdrawable>? _limits;
  List<SavedAddress> _addresses = const [];
  SavedAddress? _to;
  FundingAsset _asset = FundingAsset.usdc;
  String _text = '';
  bool _max = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final r = await Future.wait([_repo.withdrawable(), _repo.addresses()]);
      if (!mounted) return;
      final limits = {for (final w in r[0] as List<Withdrawable>) w.asset: w};
      final addresses = r[1] as List<SavedAddress>;
      final now = _now();
      setState(() {
        _limits = limits;
        _addresses = addresses;
        _to =
            addresses.where((a) => a.id == widget.addressId).firstOrNull ??
            addresses.where((a) => a.readyAt(now)).firstOrNull ??
            addresses.firstOrNull;
      });
    } catch (e) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Withdrawable? get _w => _limits?[_asset];

  /// What is sent. With Max on, the server's own `sweepAmount`, unrounded:
  /// a sweep must equal the whole ceiling exactly, to the lamport or the
  /// USDC base unit (VBE withdrawal spec FR-9; audit F-02 and F-03).
  Decimal get _value =>
      _max ? _w!.sweepAmount : (Decimal.tryParse(_text) ?? Decimal.zero);
  Decimal get _ceiling => _max ? _w!.sweepAmount : _w!.available;
  bool get _usdcMax => _max && _asset == FundingAsset.usdc;
  bool get _solMax => _max && _asset == FundingAsset.sol;
  bool get _over => _w != null && _value > _ceiling;
  bool get _ready => _to != null && _to!.readyAt(_now());
  bool get _canReview =>
      _w != null && _value > Decimal.zero && !_over && _ready;

  /// A key pressed with Max on starts a new amount: Max's exact sweep can
  /// carry more places than the keypad takes (9 for SOL), so editing it
  /// would leave a number that neither sweeps nor fits (dw-review of PR
  /// #147).
  void _key(String k) => setState(() {
    final from = _max ? '' : _text;
    _max = false;
    _text = applyKey(
      from,
      k,
      decimals: _asset.decimals > 6 ? 6 : _asset.decimals,
    );
  });

  void _tapMax() {
    final w = _w;
    if (w == null) return;
    HapticFeedback.selectionClick();
    // Max sends everything as a sweep, for USDC as for SOL, and shows the
    // exact amount it sends. It used to round to 6 places (SOL) or 2
    // (USDC), so a SOL sweep was refused `SWEEP_AMOUNT_MISMATCH` and USDC
    // either went over the balance or left dust behind.
    setState(() {
      _max = true;
      _text = _exact(w.sweepAmount, _asset);
    });
  }

  Future<void> _pickAddress() async {
    final now = _now();
    final picked = await showVistaSheet<SavedAddress>(
      context,
      color: VistaColors.control,
      builder: (sheet) => FundingSheetBody(
        children: [
          Text('Send to', style: VistaType.sectionCalm),
          for (final a in _addresses)
            SavedAddressRow(
              address: a,
              now: now,
              onTap: () => Navigator.of(sheet).pop(a),
            ),
          VistaPillButton(
            label: 'Add an address',
            onPressed: () {
              final nav = Navigator.of(sheet);
              nav.pop();
              nav.push(AddAddressScreen.route(repository: widget.repository));
            },
          ),
        ],
      ),
    );
    if (picked != null && mounted) setState(() => _to = picked);
  }

  void _review() {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => WithdrawReviewScreen(
          asset: _asset,
          amount: _value,
          sweepAll: _max,
          to: _to!,
          limits: _w!,
          repository: widget.repository,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return FundingScaffold(
        title: 'Withdraw',
        centered: true,
        content: [
          const SizedBox(height: VistaSpace.sectionLg),
          const FundingStatusIcon(
            Icons.sync_rounded,
            color: VistaColors.favorite,
          ),
          Text(
            'Can’t read your balance right now',
            textAlign: TextAlign.center,
            style: VistaType.title,
          ),
          fundingNote(
            'We couldn’t reach Solana to check what you can withdraw. Your '
            'funds haven’t moved.',
            align: TextAlign.center,
          ),
        ],
        footer: [
          VistaPrimaryButton(
            label: 'Try again',
            action: true,
            onPressed: _load,
          ),
        ],
      );
    }
    final w = _w;
    final loading = w == null;
    final now = _now();
    return FundingScaffold(
      title: 'Withdraw',
      contentTop: 2,
      contentGap: 12,
      footerGap: 19,
      content: [
        Center(
          child: SizedBox(
            width: 200,
            child: _AssetSwitch(
              selected: _asset,
              onChanged: (a) => setState(() {
                _asset = a;
                _text = '';
                _max = false;
              }),
            ),
          ),
        ),
        FundingAmount(
          amount: _text.isEmpty ? '0' : _text,
          unit: _asset.symbol,
          error: _over,
          placeholder: _text.isEmpty,
          brand: true,
        ),
        if (loading)
          Center(
            child: Container(
              width: 160,
              height: 14,
              decoration: BoxDecoration(
                color: VistaColors.surfaceRaised,
                borderRadius: BorderRadius.circular(7),
              ),
            ),
          )
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  _over
                      ? 'More than your ${_money(_ceiling, _asset)} ${_asset.symbol}'
                      : _solMax
                      ? 'Everything, minus the fee'
                      : _usdcMax
                      ? 'All your USDC'
                      : 'Available ${_money(w.available, _asset)} ${_asset.symbol}',
                  style: VistaType.rowMedium.copyWith(
                    color: _over
                        ? VistaColors.short
                        : VistaColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: VistaSpace.md),
              Semantics(
                button: true,
                child: VistaPressable(
                  onTap: _tapMax,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: 44,
                      minWidth: 44,
                    ),
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        _max ? 'Max on' : 'Max',
                        style: VistaType.bodyDense.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        if (_to != null)
          SavedAddressRow(
            address: _to!,
            now: now,
            onTap: _pickAddress,
            brand: true,
            trailing: const Padding(
              padding: EdgeInsets.only(left: VistaSpace.sm),
              child: Icon(
                Icons.chevron_right_rounded,
                color: VistaColors.textSecondary,
              ),
            ),
          ),
        if (_to != null && !_ready)
          fundingFine(
            '${_to!.name} can receive money '
            '${waitLabel(_to!.usableAt.difference(now)).replaceFirst('Usable in', 'in')}. '
            'Pick a ready address, or wait.',
            color: VistaColors.favorite,
          ),
        FundingCard(
          color: FundingCard.inset,
          children: [
            VistaReceiptRow(
              label: 'Network fee',
              value: loading ? '…' : _fee(w),
            ),
            const VistaReceiptRow(
              label: 'Paid from',
              value: 'Your SOL balance',
            ),
          ],
        ),
        if (_solMax)
          const FundingCallout(
            title: 'Max empties your SOL',
            body:
                'Without Max, 0.01 SOL stays to pay fees. With none left, you '
                'can’t trade or withdraw USDC until you add SOL.',
            tone: CalloutTone.warning,
          )
        else if (!loading)
          fundingFine(
            _asset == FundingAsset.usdc
                ? 'Network fees are paid in SOL. A USDC withdrawal keeps at '
                      'least ${_amount(w.reserve)} SOL in your wallet.'
                : '${_amount(w.reserve)} SOL stays in your wallet for future '
                      'fees unless you use Max.',
          ),
      ],
      footer: [
        VistaKeypad(onKey: _key, brand: true),
        VistaPrimaryButton(
          height: 52,
          label: 'Review',
          action: true,
          enabled: _canReview,
          onPressed: _review,
        ),
      ],
    );
  }
}

class _AssetSwitch extends StatelessWidget {
  const _AssetSwitch({required this.selected, required this.onChanged});

  final FundingAsset selected;
  final ValueChanged<FundingAsset> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: VistaColors.surface,
      borderRadius: BorderRadius.circular(VistaRadius.pill),
    ),
    child: Row(
      children: [
        for (final a in FundingAsset.values)
          Expanded(
            child: Semantics(
              button: true,
              selected: a == selected,
              child: VistaPressable(
                onTap: () {
                  if (a != selected) HapticFeedback.selectionClick();
                  onChanged(a);
                },
                child: AnimatedContainer(
                  duration: VistaMotion.state,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: a == selected ? VistaColors.action : null,
                    borderRadius: BorderRadius.circular(VistaRadius.pill),
                  ),
                  child: Text(
                    a.symbol,
                    style: VistaType.rowStrong.copyWith(
                      color: a == selected
                          ? VistaColors.onAction
                          : VistaColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// B6 · Review: the full address, the fee, and a final warning.
class WithdrawReviewScreen extends StatefulWidget {
  const WithdrawReviewScreen({
    super.key,
    required this.asset,
    required this.amount,
    required this.sweepAll,
    required this.to,
    required this.limits,
    this.repository,
    this.intents,
    this.now,
  });

  final FundingAsset asset;
  final Decimal amount;
  final bool sweepAll;
  final SavedAddress to;
  final Withdrawable limits;
  final FundingRepository? repository;

  /// Where the confirmed withdrawal and its key are kept; [Funding.intents]
  /// unless a test says otherwise.
  final WithdrawalIntentStore? intents;
  final DateTime Function()? now;

  @override
  State<WithdrawReviewScreen> createState() => _WithdrawReviewScreenState();
}

class _WithdrawReviewScreenState extends State<WithdrawReviewScreen> {
  FundingRepository get _repo => widget.repository ?? Funding.repository;

  WithdrawalIntentStore get _intents => widget.intents ?? Funding.intents;
  bool _busy = false;
  FundingProblem? _problem;

  /// The intent this screen last sent and got no answer for. "Try again"
  /// reuses it whatever its age, as the copy promises; the 24-hour lifetime
  /// only limits what a new screen picks up.
  WithdrawalIntent? _unanswered;

  /// Exactly the amount sent, as the request body carries it: no rounding
  /// to this build's idea of the asset's decimals (no blind signing).
  String get _amountText => '${widget.amount} ${widget.asset.symbol}';

  /// Keeps going when the store can't record the outcome: the key then
  /// lives in memory for this run, which is no worse than before.
  Future<void> _record(Future<void> Function() write) async {
    try {
      await write();
    } on WithdrawalIntentNotSaved catch (e) {
      debugPrint('Withdraw review: $e');
    }
  }

  Future<void> _send() async {
    HapticFeedback.lightImpact();
    setState(() {
      _busy = true;
      _problem = null;
    });
    final nav = Navigator.of(context);
    // The key comes with the withdrawal, not with this screen: the same
    // request sent again, from here, from a new Review or after a restart,
    // reuses it, so the Gateway answers with the first one's result instead
    // of sending twice (VBE audit F-09).
    final WithdrawalIntent intent;
    try {
      intent =
          _unanswered ??
          await withdrawalIntentFor(
            _intents,
            asset: widget.asset,
            amount: widget.amount,
            destinationId: widget.to.id,
            sweepAll: widget.sweepAll,
            now: (widget.now ?? DateTime.now)(),
          );
    } on WithdrawalIntentNotSaved catch (e) {
      // Without a kept key a retry could send twice, so nothing is sent.
      debugPrint('Withdraw review: $e');
      if (mounted) {
        setState(() {
          _busy = false;
          _problem = FundingProblem.intentNotSaved;
        });
      }
      return;
    }
    try {
      final w = await _repo.withdraw(
        asset: widget.asset,
        amount: widget.amount,
        addressId: widget.to.id,
        sweepAll: widget.sweepAll,
        idempotencyKey: intent.key,
      );
      await _record(() => forgetWithdrawalIntent(_intents, intent.key));
      _unanswered = null;
      if (!mounted) return;
      nav.pushAndRemoveUntil(
        CupertinoPageRoute<void>(
          builder: (_) => WithdrawalStatusScreen(
            withdrawal: w,
            addressName: widget.to.name,
            repository: widget.repository,
          ),
        ),
        (r) => r.isFirst,
      );
    } catch (e) {
      // An answer that never came keeps the key, marked, for the next try.
      // A refusal drops it, unless an earlier send under it got no answer
      // and this refusal came before the backend looked the key up: then
      // the earlier send may still have gone out, so the key stays and the
      // outcome is still unknown (dw-review of PR #147, HIGH).
      final FundingProblem p;
      if (FundingProblem.outcomeUnknown(e)) {
        await _record(
          () => markWithdrawalIntentUnanswered(_intents, intent.key),
        );
        _unanswered = intent.markedUnanswered();
        p = FundingProblem.sendUnknown;
      } else if (intent.unanswered &&
          !FundingProblem.answeredAfterKeyLookup(e)) {
        _unanswered = intent;
        p = FundingProblem.sendUnknown;
      } else {
        await _record(() => forgetWithdrawalIntent(_intents, intent.key));
        _unanswered = null;
        p = FundingProblem.ofWithdrawal(e);
      }
      if (!mounted) return;
      setState(() => _busy = false);
      if (p.kind == ProblemKind.sheet) {
        await showFundingProblem(context, p);
      } else {
        setState(() => _problem = p);
      }
    }
  }

  @override
  Widget build(BuildContext context) => FundingScaffold(
    title: 'Review',
    contentTop: 14,
    contentGap: 0,
    footerGap: 12,
    content: [
      FundingAmount(amount: _amountText, brand: true),
      const SizedBox(height: 2),
      fundingNote('to ${widget.to.name}', align: TextAlign.center),
      const SizedBox(height: 16),
      FundingCard(
        color: VistaColors.background,
        children: [
          Text('TO', style: VistaType.monoLabel),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 226),
              child: chunkedAddress(widget.to.address, size: 12, mono: true),
            ),
          ),
          const Divider(height: 1, color: VistaColors.leader),
          const VistaReceiptRow(label: 'Network', value: 'Solana'),
          VistaReceiptRow(label: 'Network fee', value: _fee(widget.limits)),
          VistaReceiptRow(label: 'They receive', value: _amountText),
        ],
      ),
      const SizedBox(height: 12),
      fundingFine(
        'Check the first and last characters match what your wallet shows.',
      ),
      const SizedBox(height: 14),
      if (_problem != null)
        FundingCallout(
          title: _problem!.title,
          body: _problem!.body,
          tone: identical(_problem, FundingProblem.sendUnknown)
              ? CalloutTone.warning
              : CalloutTone.danger,
        )
      else
        const FundingCallout(
          title: 'This can’t be undone',
          body: 'Once it’s sent, Vista can’t get the money back.',
          tone: CalloutTone.warning,
        ),
    ],
    footer: [
      fundingFine('We’ll email you when it’s sent.', align: TextAlign.center),
      VistaPrimaryButton(
        height: 52,
        label: _busy
            ? 'Sending…'
            : identical(_problem, FundingProblem.sendUnknown)
            ? 'Try again'
            : 'Withdraw $_amountText',
        action: true,
        enabled: !_busy,
        onPressed: _send,
      ),
    ],
  );
}

/// B7 / B8 / C5 / C6 · A withdrawal's live state: sent, final, refused,
/// failed, or expired and still being checked. Polls until no later read
/// can change it.
///
/// A withdrawal that expired is the case to get right. Solana had not
/// confirmed it in time, so the backend marks it failed, but keeps looking
/// it up until `recheckUntil` and moves it to confirmed if it landed after
/// all. Until then this screen says the outcome is unknown and offers no
/// retry: the receipt used to say the money never left and offer "Try
/// again", which starts a new withdrawal with a new idempotency key, so
/// both could arrive (VBE contract drift audit, F-10). Only a transfer
/// Solana refused ([Withdrawal.refused]) gets that receipt now; every other
/// failure is shown as unconfirmed.
class WithdrawalStatusScreen extends StatefulWidget {
  const WithdrawalStatusScreen({
    super.key,
    required this.withdrawal,
    this.addressName,
    this.repository,
    this.poll = const Duration(seconds: 2),
    this.recheckPoll = const Duration(seconds: 30),
    this.now,
  });

  final Withdrawal withdrawal;
  final String? addressName;
  final FundingRepository? repository;
  final Duration poll;

  /// How often to re-read a withdrawal that expired and is still being
  /// checked. Slower than [poll]: the backend looks it up once per reconcile
  /// pass at most, and for up to a day, so two seconds would only load the
  /// Gateway.
  final Duration recheckPoll;
  final DateTime Function()? now;

  @override
  State<WithdrawalStatusScreen> createState() => _WithdrawalStatusScreenState();
}

class _WithdrawalStatusScreenState extends State<WithdrawalStatusScreen> {
  FundingRepository get _repo => widget.repository ?? Funding.repository;
  late Withdrawal _w = widget.withdrawal;
  Timer? _timer;
  Duration? _timerPeriod;
  bool _receiptScheduled = false;

  DateTime _now() => (widget.now ?? DateTime.now)();

  /// Failed, and the backend is still looking it up: neither sent nor
  /// failed yet. This is the one terminal state a later read can change, so
  /// it gets its own page, keeps polling, and never gets the failed receipt
  /// or its "Try again".
  ///
  /// [_follow] reads the clock once and stores the answer here. [build] uses
  /// the stored answer, so the page and the timer cannot disagree when the
  /// deadline falls between the two.
  bool _checking = false;

  /// No later read will change what this screen shows.
  bool get _settled => _w.state.terminal && !_checking;

  bool get _hasReceipt =>
      !_checking &&
      (_w.state == WithdrawalState.confirmed ||
          _w.state == WithdrawalState.failed);

  @override
  void initState() {
    super.initState();
    _follow();
  }

  /// Shows the receipt once the outcome is known, and otherwise keeps
  /// reading at the pace the current state needs.
  void _follow() {
    _checking = _w.stillChecking(_now());
    if (_hasReceipt) {
      _timer?.cancel();
      _scheduleReceipt();
    } else if (_settled) {
      _timer?.cancel();
    } else {
      final period = _checking ? widget.recheckPoll : widget.poll;
      if (_timer?.isActive != true || _timerPeriod != period) {
        _timer?.cancel();
        _timerPeriod = period;
        _timer = Timer.periodic(period, (_) => _refresh());
      }
    }
  }

  Future<void> _refresh() async {
    Withdrawal? read;
    try {
      read = await _repo.withdrawal(_w.id);
    } catch (_) {
      // Keep the last state and try again on the next tick.
    }
    if (!mounted || _receiptScheduled) return;
    if (read?.state == WithdrawalState.confirmed &&
        _w.state != WithdrawalState.confirmed) {
      HapticFeedback.mediumImpact();
    }
    // Rebuild even when the read failed or changed nothing: the recheck
    // deadline can pass between two reads, and that alone moves the screen
    // on from "checking" to the receipt.
    setState(() => _w = read ?? _w);
    _follow();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _amountLabel =>
      '${_money(_w.amount, _w.asset)} ${_w.asset.symbol}';
  String get _to =>
      '${widget.addressName ?? 'Saved address'}  ${_short(_w.destinationAddress)}';

  Future<void> _explorer() async {
    final sig = _w.txSignature;
    if (sig == null) return;
    await launchUrl(
      Uri.parse('https://explorer.solana.com/tx/$sig'),
      mode: LaunchMode.inAppBrowserView,
    );
  }

  String get _networkFee =>
      '${_amount((Decimal.fromBigInt(_w.feeLamports) / Decimal.fromInt(1000000000)).toDecimal(scaleOnInfinitePrecision: 9), places: 9)} SOL';

  void _scheduleReceipt() {
    if (_receiptScheduled) return;
    _receiptScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_showReceipt());
    });
  }

  Future<void> _showReceipt() async {
    final nav = Navigator.of(context);
    final sent = _w.state == WithdrawalState.confirmed;
    // Failed with no check still running and no word from Solana that it
    // refused the transfer: nothing proves the money stayed, so this receipt
    // claims neither and offers no retry. Only a refused transfer gets those.
    final unconfirmed = _w.unconfirmed;
    final recipient = widget.addressName ?? 'your wallet';
    final fee = _networkFee;
    final signature = _w.txSignature;
    final retry = await showVistaSheet<bool>(
      context,
      color: VistaColors.background,
      builder: (sheet) => FundingReceipt(
        label: 'WITHDRAWAL RECEIPT',
        status: sent
            ? FundingReceiptStatus.sent
            : unconfirmed
            ? FundingReceiptStatus.unsettled
            : FundingReceiptStatus.failed,
        amount: _amountLabel,
        detail: 'to $recipient',
        rows: [
          if (sent) ...[
            VistaReceiptRow(label: 'To', value: _to),
            const VistaReceiptRow(label: 'Network', value: 'Solana'),
          ] else
            VistaReceiptRow(label: 'Amount', value: _amountLabel),
          VistaReceiptRow(label: 'Network fee', value: fee),
          if (!sent && !unconfirmed)
            VistaReceiptRow(label: 'Still in wallet', value: _amountLabel),
          if (signature != null)
            VistaReceiptRow(label: 'Transaction', value: _short(signature)),
        ],
        note: sent
            ? null
            : unconfirmed
            ? withdrawalUnconfirmedNote
            : 'Solana didn’t accept this transfer, so the money '
                  'never left your wallet. The network fee may have been used.',
        linkLabel: signature == null ? null : 'View on Solana Explorer ›',
        onLink: signature == null ? null : _explorer,
        onDone: () => Navigator.of(sheet).pop(),
        actionLabel: sent
            ? 'Share receipt'
            : unconfirmed
            ? null
            : 'Try again',
        onAction: sent
            ? () => SystemShare.share(
                sheet,
                text:
                    'Withdrawal: $_amountLabel to $_to\n'
                    'Final on Solana\nNetwork fee: $fee'
                    '${signature == null ? '' : '\nTransaction: $signature'}',
              )
            : unconfirmed
            ? null
            : () => Navigator.of(sheet).pop(true),
      ),
    );
    if (!mounted) return;
    if (retry == true) {
      nav.pushReplacement(
        WithdrawAmountScreen.route(
          repository: widget.repository,
          addressId: _w.destinationId,
        ),
      );
    } else {
      nav.popUntil((r) => r.isFirst);
    }
  }

  /// The page for an expired withdrawal the backend is still checking. It
  /// is the sent page with its last step unresolved, because that is what
  /// happened: the transaction was broadcast and is not final.
  Widget _checkingPage(DateTime until, String fee, VoidCallback done) {
    return FundingScaffold(
      title: 'Withdrawal',
      contentTop: 30,
      contentGap: 0,
      centered: true,
      content: [
        Container(
          width: 64,
          height: 64,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: VistaColors.surface,
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.schedule_rounded, size: 22),
        ),
        const SizedBox(height: 24),
        Text(
          'Checking $_amountLabel',
          textAlign: TextAlign.center,
          style: VistaType.sectionCalm,
        ),
        const SizedBox(height: 4),
        fundingNote('to $_to', align: TextAlign.center),
        const SizedBox(height: 24),
        // Above the steps, so it is on screen without scrolling on the
        // smallest phone: it is the one thing here the user must not miss.
        const WithdrawalRecheckCallout(),
        const SizedBox(height: 12),
        FundingCard(
          color: VistaColors.background,
          children: [
            FundingStepList([
              const FundingStep(
                'Sent to Solana',
                'Signed and broadcast. This can’t be stopped now.',
                FundingStepState.done,
              ),
              FundingStep(
                'Final on Solana',
                'Not confirmed yet. We’re checking until '
                    '${fundingStamp(until)}.',
                FundingStepState.current,
              ),
            ]),
          ],
        ),
        const SizedBox(height: 12),
        FundingCard(
          color: FundingCard.inset,
          children: [
            VistaReceiptRow(label: 'Network fee', value: fee),
            if (_w.txSignature case final signature?)
              VistaReceiptRow(label: 'Transaction', value: _short(signature)),
          ],
        ),
        if (_w.txSignature != null)
          TextButton(
            onPressed: _explorer,
            child: Text(
              'View on Solana Explorer',
              style: VistaType.rowStrong.copyWith(color: VistaColors.accent),
            ),
          ),
      ],
      footer: [
        SizedBox(
          height: 52,
          child: VistaPillButton(label: 'Done', onPressed: done),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final fee = _networkFee;
    void done() => Navigator.of(context).popUntil((r) => r.isFirst);
    final until = _w.recheckUntil;
    if (_checking && until != null) return _checkingPage(until, fee, done);
    switch (_w.state) {
      case WithdrawalState.rejected:
      case WithdrawalState.dryRun:
        return FundingScaffold(
          title: 'Withdrawal',
          centered: true,
          content: [
            const SizedBox(height: VistaSpace.xl),
            const FundingStatusIcon(
              Icons.priority_high_rounded,
              color: VistaColors.short,
            ),
            Text('Nothing was sent', style: VistaType.sectionCalm),
            fundingNote(
              'We stopped this withdrawal before it reached Solana. Your '
              '$_amountLabel is still in your wallet.',
              align: TextAlign.center,
            ),
            FundingCard(
              children: [
                FundingDetailRow('Amount', _amountLabel),
                FundingDetailRow('To', _to),
                FundingDetailRow('Reference', _short(_w.id)),
              ],
            ),
            fundingFine('It’s safe to try again.', align: TextAlign.center),
          ],
          footer: [
            VistaPrimaryButton(
              label: 'Try again',
              action: true,
              onPressed: done,
            ),
          ],
        );
      case WithdrawalState.failed:
      case WithdrawalState.confirmed:
        return const Scaffold();
      case WithdrawalState.pending:
      case WithdrawalState.submitted:
        final sent = _w.state == WithdrawalState.submitted;
        return FundingScaffold(
          title: 'Withdrawal',
          contentTop: 30,
          contentGap: 0,
          centered: true,
          content: [
            Container(
              width: 64,
              height: 64,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: VistaColors.surface,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.arrow_forward_rounded, size: 22),
            ),
            const SizedBox(height: 24),
            Text(
              sent ? '$_amountLabel sent' : 'Sending $_amountLabel',
              textAlign: TextAlign.center,
              style: VistaType.sectionCalm,
            ),
            const SizedBox(height: 4),
            fundingNote('to $_to', align: TextAlign.center),
            const SizedBox(height: 24),
            FundingCard(
              color: VistaColors.background,
              children: [
                FundingStepList([
                  FundingStep(
                    'Sent to Solana',
                    sent
                        ? 'Signed and broadcast. This can’t be stopped now.'
                        : 'Checking and signing.',
                    sent ? FundingStepState.done : FundingStepState.current,
                  ),
                  FundingStep(
                    'Final on Solana',
                    'Usually under a minute.',
                    sent ? FundingStepState.current : FundingStepState.next,
                  ),
                ]),
              ],
            ),
            const SizedBox(height: 12),
            FundingCard(
              color: FundingCard.inset,
              children: [
                VistaReceiptRow(label: 'Network fee', value: fee),
                if (_w.txSignature case final signature?)
                  VistaReceiptRow(
                    label: 'Transaction',
                    value: _short(signature),
                  ),
              ],
            ),
          ],
          footer: [
            SizedBox(
              height: 52,
              child: VistaPillButton(label: 'Done', onPressed: done),
            ),
          ],
        );
    }
  }
}
