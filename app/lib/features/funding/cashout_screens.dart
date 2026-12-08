import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design_system/design_system.dart';
import 'deposit_screens.dart';
import 'funding.dart';
import 'funding_repository.dart';
import 'funding_widgets.dart';

String _usd(Decimal d) {
  final fixed = d.round(scale: 2).toStringAsFixed(2);
  final parts = fixed.split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '\$$whole.${parts[1]}';
}

/// Withdraw's first choice: cash out to a card or bank through MoonPay, or
/// send USDC or SOL to a wallet. [toWallet] runs the wallet path.
Future<void> showWithdrawChooser(
  BuildContext context, {
  required Future<void> Function(BuildContext context) toWallet,
  FundingRepository? repository,
}) => showVistaSheet<void>(
  context,
  color: VistaColors.background,
  builder: (sheet) => FundingSheetBody(
    brand: true,
    gap: 0,
    children: [
      Text('Withdraw', style: VistaType.sectionCalm),
      const SizedBox(height: 6),
      fundingNote('Cash out to your card or bank, or send to a wallet.'),
      const SizedBox(height: 20),
      DepositOptionCard(
        icon: r'$',
        title: 'Cash out to card or bank',
        subtitle: 'Sell USDC for US dollars through MoonPay.',
        meta: 'Debit card or bank account',
        onTap: () {
          final nav = Navigator.of(sheet);
          nav.pop();
          nav.push(CashOutAmountScreen.route(repository: repository));
        },
      ),
      const SizedBox(height: 12),
      DepositOptionCard(
        icon: '↑',
        title: 'Send to a wallet',
        subtitle: 'Send USDC or SOL on Solana to a wallet or exchange.',
        meta: 'USDC and SOL only',
        onTap: () {
          Navigator.of(sheet).pop();
          toWallet(context);
        },
      ),
    ],
  ),
);

/// How many USDC to cash out.
class CashOutAmountScreen extends StatefulWidget {
  const CashOutAmountScreen({super.key, this.repository});

  final FundingRepository? repository;

  static Route<void> route({FundingRepository? repository}) =>
      CupertinoPageRoute(
        builder: (_) => CashOutAmountScreen(repository: repository),
      );

  @override
  State<CashOutAmountScreen> createState() => _CashOutAmountScreenState();
}

class _CashOutAmountScreenState extends State<CashOutAmountScreen> {
  FundingRepository get _repo => widget.repository ?? Funding.repository;
  Decimal? _available;
  bool _failed = false;
  String _text = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final w = await _repo.withdrawable();
      final usdc = w.firstWhere((x) => x.asset == FundingAsset.usdc);
      if (mounted) setState(() => _available = usdc.available);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Decimal get _value => Decimal.tryParse(_text) ?? Decimal.zero;
  bool get _over => _available != null && _value > _available!;
  bool get _ok => _available != null && _value > Decimal.zero && !_over;

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return FundingScaffold(
        title: 'Cash out',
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
            'We couldn’t reach Solana to check your USDC. Your funds haven’t '
            'moved.',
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
    final available = _available;
    return FundingScaffold(
      title: 'Cash out',
      content: [
        const SizedBox(height: VistaSpace.md),
        FundingAmount(
          amount: _text.isEmpty ? '0' : _text,
          unit: 'USDC',
          error: _over,
          placeholder: _text.isEmpty,
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                available == null
                    ? 'Reading your balance…'
                    : _over
                    ? 'More than your ${_usd(available).substring(1)} USDC'
                    : 'Available ${_usd(available).substring(1)} USDC',
                style: VistaType.rowMedium.copyWith(
                  color: _over ? VistaColors.short : VistaColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: VistaSpace.md),
            Semantics(
              button: true,
              child: VistaPressable(
                onTap: available == null
                    ? () {}
                    : () {
                        HapticFeedback.selectionClick();
                        setState(
                          () => _text = available
                              .round(scale: 2)
                              .toString()
                              .replaceFirst(RegExp(r'\.?0+$'), ''),
                        );
                      },
                child: Text(
                  'Max',
                  style: VistaType.rowStrong.copyWith(
                    color: VistaColors.accent,
                  ),
                ),
              ),
            ),
          ],
        ),
        const FundingCard(
          children: [
            FundingDetailRow('You get', 'US dollars'),
            FundingDetailRow('Paid to', 'Debit card or bank account'),
            FundingDetailRow('Fees and final amount', 'Shown by MoonPay'),
          ],
        ),
        fundingFine(
          _repo.simulated
              ? 'Demo: nothing is sold and no money is sent.'
              : 'MoonPay may ask to verify your identity before paying out.',
        ),
      ],
      footer: [
        VistaKeypad(
          onKey: (k) => setState(() => _text = applyKey(_text, k, decimals: 2)),
        ),
        VistaPrimaryButton(
          label: 'Continue',
          action: true,
          enabled: _ok,
          onPressed: () => Navigator.of(context).push(
            CupertinoPageRoute<void>(
              builder: (_) =>
                  DemoPayoutScreen(usdc: _value, repository: widget.repository),
            ),
          ),
        ),
      ],
    );
  }
}

/// The demo's stand-in for MoonPay's sell checkout: where to pay out (a
/// debit card or a US bank account), checked for shape only.
class DemoPayoutScreen extends StatefulWidget {
  const DemoPayoutScreen({
    super.key,
    required this.usdc,
    this.repository,
    this.now,
  });

  final Decimal usdc;
  final FundingRepository? repository;
  final DateTime Function()? now;

  @override
  State<DemoPayoutScreen> createState() => _DemoPayoutScreenState();
}

class _DemoPayoutScreenState extends State<DemoPayoutScreen> {
  FundingRepository get _repo => widget.repository ?? Funding.repository;
  CashOutMethod _method = CashOutMethod.card;
  final _card = TextEditingController();
  final _expiry = TextEditingController();
  final _routing = TextEditingController();
  final _account = TextEditingController();
  bool _busy = false;
  FundingProblem? _problem;

  @override
  void dispose() {
    _card.dispose();
    _expiry.dispose();
    _routing.dispose();
    _account.dispose();
    super.dispose();
  }

  String get _cardDigits => _card.text.replaceAll(' ', '');

  bool get _expiryOk {
    final m = RegExp(r'^(\d{2})/(\d{2})$').firstMatch(_expiry.text);
    if (m == null) return false;
    final month = int.parse(m.group(1)!);
    if (month < 1 || month > 12) return false;
    final now = (widget.now ?? DateTime.now)();
    return DateTime(2000 + int.parse(m.group(2)!), month + 1).isAfter(now);
  }

  bool get _ok => _method == CashOutMethod.card
      ? cardNumberOk(_cardDigits) && _expiryOk
      : RegExp(r'^\d{9}$').hasMatch(_routing.text) &&
            RegExp(r'^\d{4,17}$').hasMatch(_account.text);

  Future<void> _confirm() async {
    HapticFeedback.mediumImpact();
    setState(() {
      _busy = true;
      _problem = null;
    });
    final digits = _method == CashOutMethod.card ? _cardDigits : _account.text;
    try {
      final c = await _repo.cashOut(
        usdc: widget.usdc,
        method: _method,
        lastFour: digits.substring(digits.length - 4),
      );
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        CupertinoPageRoute<void>(
          builder: (_) =>
              CashOutStatusScreen(cashOut: c, repository: widget.repository),
        ),
        (r) => r.isFirst,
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
    final total = _usd(widget.usdc);
    final cardShown = _cardDigits.length >= 15 && !cardNumberOk(_cardDigits);
    final expiryShown = _expiry.text.length == 5 && !_expiryOk;
    final routingShown =
        _routing.text.length == 9 &&
        !RegExp(r'^\d{9}$').hasMatch(_routing.text);
    return FundingScaffold(
      title: 'Cash out',
      content: [
        const FundingCallout(
          title: 'Demo cash-out',
          body:
              'This stands in for MoonPay’s sell checkout. Nothing is sold and '
              'no money is sent.',
          tone: CalloutTone.warning,
        ),
        FundingCard(
          children: [
            FundingDetailRow('Selling', '${total.substring(1)} USDC'),
            FundingDetailRow('Before fees', total),
          ],
        ),
        Center(
          child: _MethodSwitch(
            selected: _method,
            onChanged: (m) => setState(() => _method = m),
          ),
        ),
        if (_method == CashOutMethod.card) ...[
          CardField(
            label: 'Debit card number',
            controller: _card,
            hint: '1234 5678 9012 3456',
            formatter: CardNumberFormatter(),
            maxLength: 19,
            error: cardShown ? 'Check the card number.' : null,
            onChanged: () => setState(() {}),
          ),
          CardField(
            label: 'Expiry',
            controller: _expiry,
            hint: 'MM/YY',
            formatter: ExpiryFormatter(),
            maxLength: 5,
            error: expiryShown ? 'Check the date.' : null,
            onChanged: () => setState(() {}),
          ),
          fundingFine(
            'Visa or Mastercard debit. Card payouts usually arrive within '
            'minutes. Try 4242 4242 4242 4242.',
          ),
        ] else ...[
          CardField(
            label: 'Routing number',
            controller: _routing,
            hint: '9 digits',
            maxLength: 9,
            error: routingShown ? 'Check the routing number.' : null,
            onChanged: () => setState(() {}),
          ),
          CardField(
            label: 'Account number',
            controller: _account,
            hint: 'Account number',
            maxLength: 17,
            onChanged: () => setState(() {}),
          ),
          fundingFine(
            'US bank accounts. Bank transfers can take a few business days.',
          ),
        ],
        if (_problem != null)
          FundingCallout(
            title: _problem!.title,
            body: _problem!.body,
            tone: CalloutTone.danger,
          ),
      ],
      footer: [
        VistaPrimaryButton(
          label: _busy ? 'Cashing out…' : 'Cash out $total',
          action: true,
          enabled: _ok && !_busy,
          onPressed: _confirm,
        ),
      ],
    );
  }
}

class _MethodSwitch extends StatelessWidget {
  const _MethodSwitch({required this.selected, required this.onChanged});

  final CashOutMethod selected;
  final ValueChanged<CashOutMethod> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    width: 260,
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: VistaColors.surface,
      borderRadius: BorderRadius.circular(VistaRadius.pill),
    ),
    child: Row(
      children: [
        for (final (m, label) in const [
          (CashOutMethod.card, 'Debit card'),
          (CashOutMethod.bank, 'Bank account'),
        ])
          Expanded(
            child: Semantics(
              button: true,
              selected: m == selected,
              child: VistaPressable(
                onTap: () {
                  if (m != selected) HapticFeedback.selectionClick();
                  onChanged(m);
                },
                child: AnimatedContainer(
                  duration: VistaMotion.state,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: m == selected ? VistaColors.surfaceRaised : null,
                    borderRadius: BorderRadius.circular(VistaRadius.pill),
                  ),
                  child: Text(
                    label,
                    style: VistaType.rowStrong.copyWith(
                      color: m == selected
                          ? VistaColors.textPrimary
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

/// A cash-out's progress: USDC sent, MoonPay paying, paid.
class CashOutStatusScreen extends StatefulWidget {
  const CashOutStatusScreen({
    super.key,
    required this.cashOut,
    this.repository,
  });

  final CashOut cashOut;
  final FundingRepository? repository;

  @override
  State<CashOutStatusScreen> createState() => _CashOutStatusScreenState();
}

class _CashOutStatusScreenState extends State<CashOutStatusScreen> {
  FundingRepository get _repo => widget.repository ?? Funding.repository;
  late CashOutStep _step = widget.cashOut.step;
  StreamSubscription<CashOutStep>? _sub;

  @override
  void initState() {
    super.initState();
    if (_step != CashOutStep.paid && _step != CashOutStep.failed) {
      _sub = _repo.cashOutProgress(widget.cashOut.id).listen((s) {
        if (!mounted) return;
        if (s == CashOutStep.paid) HapticFeedback.mediumImpact();
        setState(() => _step = s);
      });
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.cashOut;
    final total = _usd(c.usdc);
    final paid = _step == CashOutStep.paid;
    final failed = _step == CashOutStep.failed;
    final card = c.method == CashOutMethod.card;
    return FundingScaffold(
      title: 'Cash out',
      centered: true,
      content: [
        const SizedBox(height: VistaSpace.xl),
        FundingStatusIcon(
          failed
              ? Icons.priority_high_rounded
              : paid
              ? Icons.check_rounded
              : Icons.arrow_forward_rounded,
          color: failed ? VistaColors.short : VistaColors.long,
        ),
        Text(
          failed
              ? 'This cash-out didn’t complete'
              : paid
              ? '$total paid out'
              : 'Cashing out $total',
          textAlign: TextAlign.center,
          style: VistaType.sectionCalm,
        ),
        fundingNote('to ${c.destination}', align: TextAlign.center),
        if (!failed)
          FundingCard(
            children: [
              FundingStepList([
                FundingStep(
                  'USDC sent to MoonPay',
                  '${total.substring(1)} USDC left your wallet.',
                  _step == CashOutStep.sending
                      ? FundingStepState.current
                      : FundingStepState.done,
                ),
                FundingStep(
                  'MoonPay pays out',
                  'Selling for US dollars.',
                  _step == CashOutStep.sending
                      ? FundingStepState.next
                      : _step == CashOutStep.paying
                      ? FundingStepState.current
                      : FundingStepState.done,
                ),
                FundingStep(
                  card ? 'On your card' : 'In your bank',
                  card
                      ? 'Card payouts usually arrive within minutes.'
                      : 'Bank transfers can take a few business days.',
                  paid ? FundingStepState.done : FundingStepState.next,
                ),
              ]),
            ],
          )
        else
          fundingNote(
            'MoonPay ended it before paying out. Any USDC it received is '
            'returned to your wallet.',
            align: TextAlign.center,
          ),
      ],
      footer: [
        VistaPrimaryButton(
          label: 'Done',
          action: true,
          onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
        ),
      ],
    );
  }
}

/// A cash-out's receipt (from Transfers).
class CashOutReceiptScreen extends StatelessWidget {
  const CashOutReceiptScreen(this.c, {super.key, required this.stamp});

  final CashOut c;
  final String stamp;

  @override
  Widget build(BuildContext context) {
    final (label, tone) = switch (c.step) {
      CashOutStep.paid => ('Paid out', FundingTone.positive),
      CashOutStep.failed => ('Didn’t complete', FundingTone.negative),
      _ => ('On its way', FundingTone.pending),
    };
    return FundingScaffold(
      title: 'Cash out',
      content: [
        const SizedBox(height: VistaSpace.md),
        Text(
          '−${_usd(c.usdc).substring(1)} USDC',
          textAlign: TextAlign.center,
          style: VistaType.figures(VistaType.display),
        ),
        Center(child: FundingStatusChip(label, tone: tone)),
        FundingCard(
          children: [
            FundingDetailRow('Paid to', c.destination),
            FundingDetailRow('Amount', _usd(c.usdc)),
            const FundingDetailRow('Through', 'MoonPay'),
            FundingDetailRow('Started', stamp),
          ],
        ),
        fundingFine('Fees and the exact payout are on your MoonPay receipt.'),
      ],
    );
  }
}
