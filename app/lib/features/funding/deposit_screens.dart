import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/repositories.dart';
import '../../app_shell.dart';
import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../account/account_repository.dart' show shortAddress;
import '../account/account_session.dart';
import '../live/live_feed.dart' show formatCents;
import '../settings/settings_mock.dart';
import '../wallet/deposit_receive_panel.dart';
import '../wallet/wallet_screen.dart';
import 'funding.dart';
import 'funding_repository.dart';
import 'funding_receipt.dart';
import 'funding_widgets.dart';

/// Opens a MoonPay checkout in Safari's in-app view (so Apple Pay works).
typedef OpenCheckout = Future<bool> Function(Uri url);

Future<bool> _openInApp(Uri url) =>
    launchUrl(url, mode: LaunchMode.inAppBrowserView);

/// Add funds (Figma done 429:4241): Apple Pay or card, or send crypto.
Future<void> showDepositSheet(BuildContext context) => showVistaSheet<void>(
  context,
  color: VistaColors.background,
  builder: (_) => const DepositSheet(),
);

class DepositSheet extends StatelessWidget {
  const DepositSheet({super.key});

  @override
  Widget build(BuildContext context) => FundingSheetBody(
    brand: true,
    gap: 0,
    children: [
      Text('Add funds', style: VistaType.sectionCalm),
      const SizedBox(height: 6),
      fundingNote('Money goes into your own Vista wallet on Solana.'),
      const SizedBox(height: 20),
      DepositOptionCard(
        icon: r'$',
        title: 'Apple Pay or card',
        subtitle: 'Pay in US dollars through MoonPay. Arrives as USDC.',
        meta: 'From \$10',
        badge: 'FASTEST',
        onTap: () {
          final nav = Navigator.of(context);
          nav.pop();
          nav.push(CardAmountScreen.route());
        },
      ),
      const SizedBox(height: 12),
      DepositOptionCard(
        icon: '↓',
        title: 'Deposit crypto',
        subtitle: 'Send USDC or SOL on Solana from another wallet or exchange.',
        meta: 'USDC and SOL only',
        onTap: () {
          final nav = Navigator.of(context);
          nav.pop();
          nav.push(SendCryptoScreen.route());
        },
      ),
      const SizedBox(height: 18),
      fundingFine(
        'Funds stay in your own wallet. Vista never holds them.',
        align: TextAlign.center,
      ),
      const SizedBox(height: 6),
    ],
  );
}

/// A tappable way to deposit (FundingOptionCard).
class DepositOptionCard extends StatelessWidget {
  const DepositOptionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.meta,
    required this.onTap,
    this.badge,
  });

  final String icon;
  final String title;
  final String subtitle;
  final String meta;
  final String? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '$title. $subtitle',
    excludeSemantics: true,
    child: VistaPressable(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 18, 12, 18),
        decoration: BoxDecoration(
          color: VistaColors.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: VistaColors.surfaceRaised,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(icon, style: VistaType.headline),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              title,
                              style: VistaType.bodyCalm.copyWith(
                                fontWeight: FontWeight.w700,
                                height: 1.2,
                              ),
                            ),
                            if (badge != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: VistaColors.surfaceRaised,
                                  borderRadius: BorderRadius.circular(
                                    VistaRadius.pill,
                                  ),
                                ),
                                child: Text(badge!, style: VistaType.monoTag),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        fundingNote(subtitle),
                        const SizedBox(height: 8),
                        Text(meta.toUpperCase(), style: VistaType.monoLabel),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '›',
              style: VistaType.sectionCalm.copyWith(
                color: VistaColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A2 · Apple Pay or card: how many dollars. Whole dollars, $10 or more.
class CardAmountScreen extends StatefulWidget {
  const CardAmountScreen({super.key, this.repository, this.openCheckout});

  final FundingRepository? repository;
  final OpenCheckout? openCheckout;

  static const minimum = 10;

  static Route<void> route() =>
      CupertinoPageRoute(builder: (_) => const CardAmountScreen());

  @override
  State<CardAmountScreen> createState() => _CardAmountScreenState();
}

class _CardAmountScreenState extends State<CardAmountScreen> {
  FundingRepository get _repo => widget.repository ?? Funding.repository;
  String _text = '100';
  bool _busy = false;
  String? _error;

  int get _dollars => int.tryParse(_text) ?? 0;
  bool get _valid => _dollars >= CardAmountScreen.minimum;

  void _key(String k) => setState(() {
    _text = applyKey(_text, k, decimals: 0);
    _error = null;
  });

  Future<void> _continue() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      final session = await _repo.startCardDeposit(_dollars);
      if (!_repo.simulated) {
        final opened = await (widget.openCheckout ?? _openInApp)(session.url);
        if (!opened) throw Exception('checkout');
      }
      if (!mounted) return;
      nav.pushReplacement(
        CupertinoPageRoute<void>(
          builder: (_) => _repo.simulated
              // The demo has no MoonPay, so its own checkout stands in.
              ? DemoCheckoutScreen(
                  orderId: session.orderId,
                  dollars: _dollars,
                  repository: widget.repository,
                )
              : CardOrderScreen(
                  orderId: session.orderId,
                  dollars: _dollars,
                  repository: widget.repository,
                ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is Exception && e.toString().contains('checkout')
            ? 'Couldn’t open MoonPay. Try again.'
            : FundingProblem.of(e).body;
      });
    }
  }

  @override
  Widget build(BuildContext context) => FundingScaffold(
    title: 'Apple Pay or card',
    contentTop: 22,
    contentGap: 16,
    footerBottom: 16,
    footerGap: 13,
    content: [
      FundingAmount(
        amount: '\$${_text.isEmpty ? '0' : _text}',
        error: _text.isNotEmpty && !_valid,
        placeholder: _text.isEmpty,
        brand: true,
      ),
      const SizedBox(height: 2),
      Row(
        children: [
          for (final (i, v) in const [25, 50, 100, 250].indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _QuickAmount(
                '\$$v',
                selected: _dollars == v,
                onTap: () => setState(() {
                  _text = '$v';
                  _error = null;
                }),
              ),
            ),
          ],
        ],
      ),
      const FundingCard(
        color: FundingCard.inset,
        children: [
          VistaReceiptRow(
            label: 'Arrives as',
            value: 'USDC in your Vista wallet',
          ),
          VistaReceiptRow(label: 'Minimum', value: '\$10'),
          VistaReceiptRow(label: 'Fees', value: 'Shown by MoonPay'),
        ],
      ),
      if (_error != null)
        fundingFine(_error!, color: VistaColors.ember)
      else if (_text.isNotEmpty && !_valid)
        fundingFine('The minimum is \$10.', color: VistaColors.ember)
      else
        fundingFine(
          _repo.simulated
              ? 'Demo: no card is charged.'
              : 'Apple Pay shows on MoonPay’s page when this iPhone has a card '
                    'in Wallet. Payments are handled by MoonPay, not Vista.',
        ),
    ],
    footer: [
      VistaKeypad(onKey: _key, decimal: false, brand: true),
      VistaPrimaryButton(
        height: 52,
        label: _busy ? 'Opening MoonPay…' : 'Continue to MoonPay',
        enabled: _valid && !_busy,
        onPressed: _continue,
      ),
    ],
  );
}

class _QuickAmount extends StatelessWidget {
  const _QuickAmount(this.label, {required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: VistaPressable(
      onTap: onTap,
      child: Container(
        height: 44,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: selected ? VistaColors.action : VistaColors.surface,
          borderRadius: BorderRadius.circular(VistaRadius.pill),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: VistaType.sectionDense.copyWith(
              color: selected ? VistaColors.onAction : VistaColors.textPrimary,
            ),
          ),
        ),
      ),
    ),
  );
}

/// A 15–16 digit card number that passes the Luhn check.
bool cardNumberOk(String digits) {
  if (!RegExp(r'^\d{15,16}$').hasMatch(digits)) return false;
  var sum = 0;
  for (var i = 0; i < digits.length; i++) {
    var n = int.parse(digits[digits.length - 1 - i]);
    if (i.isOdd) {
      n *= 2;
      if (n > 9) n -= 9;
    }
    sum += n;
  }
  return sum % 10 == 0;
}

/// The demo's stand-in for MoonPay's checkout: Apple Pay, or a card. It
/// checks the card's shape (Luhn, a future expiry, a 3–4 digit code), takes
/// no money, and moves on to the order's progress. Live builds never show
/// it: MoonPay's own page collects the payment.
class DemoCheckoutScreen extends StatefulWidget {
  const DemoCheckoutScreen({
    super.key,
    required this.orderId,
    required this.dollars,
    this.repository,
    this.now,
  });

  final String orderId;
  final int dollars;
  final FundingRepository? repository;
  final DateTime Function()? now;

  @override
  State<DemoCheckoutScreen> createState() => _DemoCheckoutScreenState();
}

class _DemoCheckoutScreenState extends State<DemoCheckoutScreen> {
  final _number = TextEditingController();
  final _expiry = TextEditingController();
  final _cvc = TextEditingController();
  bool _paying = false;

  @override
  void dispose() {
    _number.dispose();
    _expiry.dispose();
    _cvc.dispose();
    super.dispose();
  }

  String get _digits => _number.text.replaceAll(' ', '');

  bool get _numberOk => cardNumberOk(_digits);

  bool get _expiryOk {
    final m = RegExp(r'^(\d{2})/(\d{2})$').firstMatch(_expiry.text);
    if (m == null) return false;
    final month = int.parse(m.group(1)!);
    final year = 2000 + int.parse(m.group(2)!);
    if (month < 1 || month > 12) return false;
    final now = (widget.now ?? DateTime.now)();
    return DateTime(year, month + 1).isAfter(now);
  }

  bool get _cvcOk => RegExp(r'^\d{3,4}$').hasMatch(_cvc.text);
  bool get _cardOk => _numberOk && _expiryOk && _cvcOk;

  Future<void> _pay() async {
    HapticFeedback.mediumImpact();
    setState(() => _paying = true);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      CupertinoPageRoute<void>(
        builder: (_) => CardOrderScreen(
          orderId: widget.orderId,
          dollars: widget.dollars,
          repository: widget.repository,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = formatCents(widget.dollars * 100);
    final numberShown = _digits.length >= 15 && !_numberOk;
    final expiryShown = _expiry.text.length == 5 && !_expiryOk;
    return FundingScaffold(
      title: 'Checkout',
      close: true,
      content: [
        const FundingCallout(
          title: 'Demo checkout',
          body:
              'This stands in for MoonPay’s checkout. No card is charged and '
              'nothing leaves this phone.',
          tone: CalloutTone.warning,
        ),
        FundingCard(
          children: [
            FundingDetailRow('Buying', 'USDC with $total'),
            const FundingDetailRow('Delivered to', 'Your Vista wallet'),
          ],
        ),
        _ApplePayButton(onTap: _paying ? null : _pay),
        Row(
          children: [
            const Expanded(child: Divider(color: VistaColors.hairline)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: VistaSpace.lg),
              child: fundingFine('or pay with a card'),
            ),
            const Expanded(child: Divider(color: VistaColors.hairline)),
          ],
        ),
        CardField(
          label: 'Card number',
          controller: _number,
          hint: '1234 5678 9012 3456',
          formatter: CardNumberFormatter(),
          maxLength: 19,
          error: numberShown ? 'Check the card number.' : null,
          onChanged: () => setState(() {}),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: CardField(
                label: 'Expiry',
                controller: _expiry,
                hint: 'MM/YY',
                formatter: ExpiryFormatter(),
                maxLength: 5,
                error: expiryShown ? 'Check the date.' : null,
                onChanged: () => setState(() {}),
              ),
            ),
            const SizedBox(width: VistaSpace.lg),
            Expanded(
              child: CardField(
                label: 'Security code',
                controller: _cvc,
                hint: 'CVC',
                maxLength: 4,
                obscure: true,
                onChanged: () => setState(() {}),
              ),
            ),
          ],
        ),
        fundingFine('Try 4242 4242 4242 4242 with any future date.'),
      ],
      footer: [
        VistaPrimaryButton(
          label: _paying ? 'Paying…' : 'Pay $total',
          action: true,
          enabled: _cardOk && !_paying,
          onPressed: _pay,
        ),
      ],
    );
  }
}

/// Apple's own button style: black, the Apple mark and "Pay".
class _ApplePayButton extends StatelessWidget {
  const _ApplePayButton({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Pay with Apple Pay',
    excludeSemantics: true,
    child: VistaPressable(
      onTap: onTap ?? () {},
      child: Container(
        height: 50,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFF000000),
          borderRadius: BorderRadius.circular(VistaRadius.pill),
          border: Border.all(color: VistaColors.divider),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.apple, color: Color(0xFFFFFFFF), size: 22),
            const SizedBox(width: 2),
            Text(
              'Pay',
              style: VistaType.headline.copyWith(
                fontSize: 19,
                color: const Color(0xFFFFFFFF),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A labelled number field for card and bank details.
class CardField extends StatelessWidget {
  const CardField({
    super.key,
    required this.label,
    required this.controller,
    required this.hint,
    required this.maxLength,
    required this.onChanged,
    this.formatter,
    this.error,
    this.obscure = false,
  });

  final String label;
  final TextEditingController controller;
  final String hint;
  final int maxLength;
  final VoidCallback onChanged;
  final TextInputFormatter? formatter;
  final String? error;
  final bool obscure;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: VistaType.label.copyWith(color: VistaColors.textSecondary),
      ),
      const SizedBox(height: VistaSpace.sm),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: VistaColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: error == null ? null : Border.all(color: VistaColors.short),
        ),
        child: TextField(
          controller: controller,
          onChanged: (_) => onChanged(),
          keyboardType: TextInputType.number,
          obscureText: obscure,
          autocorrect: false,
          enableSuggestions: false,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9 /]')),
            LengthLimitingTextInputFormatter(maxLength),
            ?formatter,
          ],
          style: VistaType.figures(VistaType.rowMedium)
              .copyWith(fontSize: 16, color: VistaColors.textPrimary),
          cursorColor: VistaColors.accent,
          decoration: InputDecoration(
            border: InputBorder.none,
            hintText: hint,
            hintStyle: VistaType.rowMedium.copyWith(
              fontSize: 16,
              color: VistaColors.textPlaceholder,
            ),
          ),
        ),
      ),
      if (error != null) ...[
        const SizedBox(height: VistaSpace.xs),
        fundingFine(error!, color: VistaColors.short),
      ],
    ],
  );
}

/// Groups card digits in fours as they're typed.
class CardNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue v) {
    final d = v.text.replaceAll(RegExp(r'\D'), '');
    final out = StringBuffer();
    for (var i = 0; i < d.length && i < 16; i++) {
      if (i > 0 && i % 4 == 0) out.write(' ');
      out.write(d[i]);
    }
    final t = out.toString();
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

/// MM/YY, adding the slash after the month.
class ExpiryFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue v) {
    final d = v.text.replaceAll(RegExp(r'\D'), '');
    final t = d.length <= 2
        ? d
        : '${d.substring(0, 2)}/${d.substring(2, d.length.clamp(2, 4))}';
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

/// A4 / C9 · A card order's progress, or its failure.
class CardOrderScreen extends StatefulWidget {
  const CardOrderScreen({
    super.key,
    required this.orderId,
    required this.dollars,
    this.repository,
  });

  final String orderId;
  final int dollars;
  final FundingRepository? repository;

  @override
  State<CardOrderScreen> createState() => _CardOrderScreenState();
}

class _CardOrderScreenState extends State<CardOrderScreen> {
  FundingRepository get _repo => widget.repository ?? Funding.repository;
  CardOrder _order = const CardOrder(CardOrderStep.paying);
  StreamSubscription<CardOrder>? _sub;

  CardOrderStep get _step => _order.step;

  @override
  void initState() {
    super.initState();
    _sub = _repo.cardOrder(widget.orderId).listen((o) {
      if (!mounted) return;
      final wasDone = _order.done;
      setState(() => _order = o);
      if (o.done && !wasDone) {
        if (o.step == CardOrderStep.settled) HapticFeedback.mediumImpact();
        unawaited(_showReceipt(o));
      }
    });
  }

  String? get _shortWallet {
    if (_repo.simulated) return shortAddress(SettingsMock.wallet);
    final address = AccountSession.account.value?.walletAddress;
    return address == null ? null : shortAddress(address);
  }

  Future<void> _showReceipt(CardOrder order) async {
    final nav = Navigator.of(context);
    final added = order.step == CardOrderStep.settled;
    final demo = _repo.simulated;
    final charged = formatCents(widget.dollars * 100);
    // The amount the chain confirmed, never the amount charged: fees come
    // out in between, and only the settled order says what landed.
    final arrived = switch (order.delivered) {
      final usdc? => '+${fundingAmount(usdc, 'USDC')} USDC',
      null => null,
    };
    var retry = false;
    var openWallet = false;
    var trade = false;
    if (added) {
      await showFundsArrivedSheet(
        context,
        amount: arrived,
        balance: demo ? formatCents(Scenario.cashCents.value) : null,
        wallet: _shortWallet,
        onViewWallet: () => openWallet = true,
        onStartTrading: () => trade = true,
      );
    } else {
      await showVistaSheet<void>(
        context,
        color: VistaColors.background,
        builder: (sheet) => FundingReceipt(
          label: 'DEPOSIT RECEIPT',
          status: FundingReceiptStatus.failed,
          amount: 'DEPOSIT $charged',
          detail: 'didn’t complete',
          rows: [
            VistaReceiptRow(label: 'Amount', value: charged),
            const VistaReceiptRow(label: 'USDC sent', value: '0.00'),
            const VistaReceiptRow(
              label: 'If charged',
              value: 'Refunded by MoonPay',
            ),
          ],
          note:
              'Common reasons: the 30-minute checkout ran out, or the card '
              'or identity check was declined.',
          onDone: () => Navigator.of(sheet).pop(),
          actionLabel: 'Try again',
          onAction: () {
            retry = true;
            Navigator.of(sheet).pop();
          },
        ),
      );
    }
    if (!mounted) return;
    if (retry) {
      nav.pushReplacement(
        CupertinoPageRoute<void>(
          builder: (_) => CardAmountScreen(repository: widget.repository),
        ),
      );
    } else if (openWallet && Repositories.walletLive) {
      nav.pushReplacement(WalletScreen.route());
    } else if (openWallet || trade) {
      nav.popUntil((r) => r.isFirst);
      AppShell.tab.value = openWallet ? AppShell.portfolio : AppShell.home;
    } else {
      nav.maybePop();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final paid = _step != CardOrderStep.paying;
    final settled = _step == CardOrderStep.settled;
    if (settled || _step == CardOrderStep.failed) return const Scaffold();
    return FundingScaffold(
      title: 'Deposit',
      contentTop: 22,
      contentGap: 0,
      content: [
        FundingAmount(amount: formatCents(widget.dollars * 100), brand: true),
        const SizedBox(height: 2),
        fundingNote('Buying USDC with MoonPay', align: TextAlign.center),
        const SizedBox(height: 24),
        FundingCard(
          color: VistaColors.background,
          children: [
            FundingStepList([
              FundingStep(
                paid ? 'Payment received' : 'Waiting for payment',
                paid
                    ? 'MoonPay took your payment.'
                    : 'Finish paying on MoonPay’s page.',
                paid ? FundingStepState.done : FundingStepState.current,
              ),
              FundingStep(
                'Sending to your wallet',
                'MoonPay is sending USDC on Solana. Usually a few minutes.',
                paid ? FundingStepState.current : FundingStepState.next,
              ),
              const FundingStep(
                'In your balance',
                'Counted once the transfer is final on Solana.',
                FundingStepState.next,
              ),
            ]),
          ],
        ),
        const SizedBox(height: 12),
        FundingCard(
          color: FundingCard.inset,
          children: [
            VistaReceiptRow(
              label: paid ? 'Paid with' : 'Payment method',
              value: 'Apple Pay or card',
            ),
            const VistaReceiptRow(label: 'Arrives as', value: 'USDC'),
            if (_shortWallet case final wallet?)
              VistaReceiptRow(label: 'To', value: 'Your wallet  $wallet'),
          ],
        ),
        const SizedBox(height: 24),
        fundingFine(
          'You can leave this screen. Your balance updates when it lands.',
        ),
      ],
      footer: [
        VistaPrimaryButton(
          height: 52,
          label: 'Done',
          action: true,
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ],
    );
  }
}

/// The added receipt (431:4285). Amount and balance are optional because
/// a checkout amount is not proof of the amount that reached the wallet.
Future<void> showFundsArrivedSheet(
  BuildContext context, {
  String? amount,
  String? balance,
  String? wallet,
  VoidCallback? onViewWallet,
  VoidCallback? onStartTrading,
}) => showVistaSheet<void>(
  context,
  color: VistaColors.background,
  builder: (sheet) => FundingReceipt(
    label: 'DEPOSIT RECEIPT',
    status: FundingReceiptStatus.added,
    amount: amount ?? 'Deposit',
    detail: 'arrived in your wallet',
    rows: [
      const VistaReceiptRow(label: 'Paid with', value: 'Apple Pay or card'),
      if (amount != null)
        VistaReceiptRow(
          label: 'Arrived as',
          value: amount.replaceFirst('+', ''),
        ),
      const VistaReceiptRow(label: 'Network', value: 'Solana'),
      if (wallet != null)
        VistaReceiptRow(label: 'To', value: 'Your wallet  $wallet'),
      if (balance != null)
        VistaReceiptRow(label: 'Total balance', value: balance),
    ],
    linkLabel: onViewWallet == null ? null : 'View wallet ›',
    onLink: onViewWallet == null
        ? null
        : () {
            onViewWallet();
            Navigator.of(sheet).pop();
          },
    onDone: () => Navigator.of(sheet).pop(),
    actionLabel: 'Start trading',
    onAction: () {
      onStartTrading?.call();
      Navigator.of(sheet).pop();
    },
  ),
);

/// Deposit crypto (429:4377). The live route shares the wallet's checked
/// address; only the demo can render the fixture.
class SendCryptoScreen extends StatelessWidget {
  const SendCryptoScreen({super.key, this.address = SettingsMock.wallet});

  final String? address;

  static Route<void> route() => Repositories.walletLive
      ? WalletScreen.route(receiveOnly: true)
      : CupertinoPageRoute(
          builder: (_) => AccountSession.live || !Funding.repository.simulated
              ? const SendCryptoScreen(address: null)
              : const SendCryptoScreen(),
        );

  @override
  Widget build(BuildContext context) => FundingScaffold(
    title: 'Deposit crypto',
    contentTop: 14,
    content: [
      if (address case final receiveAddress?)
        DepositReceivePanel(
          address: receiveAddress,
          warning:
              'Other tokens show as unsupported and can’t be traded. Sending '
              'on another network can lose the funds.',
        )
      else
        const VistaEmptyState(
          message: 'Deposit address is unavailable',
          detail: 'Check back when your wallet is ready.',
        ),
    ],
  );
}
