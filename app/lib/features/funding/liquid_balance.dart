import 'dart:async';

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../api/repositories.dart';
import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../account/account_session.dart';
import '../live/live_feed.dart' show formatCents;
import 'deposit_screens.dart';
import 'funding_repository.dart';
import 'funding_widgets.dart';
import 'transfers_screen.dart';
import 'withdraw_screens.dart';

/// The money not in a position: USDC cash and SOL.
class LiquidBalance {
  const LiquidBalance({required this.cashCents, required this.sol});

  final int cashCents;
  final Decimal sol;
}

String _sol(Decimal d) {
  final s = d.round(scale: 4).toString();
  return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
}

/// Portfolio's cash line (Figma done 138:2302, "Widget / Cash · line"):
/// CASH in caps beside the figure in 20 Heavy, and a Paper Deposit pill.
/// The figure opens the breakdown, which carries Withdraw. Demo figures
/// come from the demo cash and wallet; live ones from the wallet's balance
/// read, and the figure waits blank until the first read lands.
class LiquidBalanceLine extends StatefulWidget {
  const LiquidBalanceLine({super.key});

  @override
  State<LiquidBalanceLine> createState() => _LiquidBalanceLineState();
}

class _LiquidBalanceLineState extends State<LiquidBalanceLine> {
  LiquidBalance? _live;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    if (Repositories.walletLive) {
      _read();
      _poll = Timer.periodic(const Duration(seconds: 30), (_) => _read());
    }
  }

  Future<void> _read() async {
    try {
      final b = await Repositories.wallet.balance();
      if (!mounted) return;
      setState(
        () => _live = LiquidBalance(
          cashCents: (b.usdc.amount.value * Decimal.fromInt(100))
              .floor()
              .toBigInt()
              .toInt(),
          sol: b.sol.amount.value,
        ),
      );
    } catch (_) {
      // Keep the last read; the next tick tries again.
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Repositories.walletLive) {
      final b = _live;
      return b == null ? const _CashLine(cash: '') : _line(context, b);
    }
    return ListenableBuilder(
      listenable: Listenable.merge([
        Scenario.cashCents,
        DemoFundingRepository.solBalance,
      ]),
      builder: (context, _) => _line(
        context,
        LiquidBalance(
          cashCents: Scenario.cashCents.value,
          sol: DemoFundingRepository.sol,
        ),
      ),
    );
  }

  Widget _line(BuildContext context, LiquidBalance b) => _CashLine(
    cash: formatCents(b.cashCents),
    onOpen: () => showLiquidSheet(context, b),
  );
}

/// Settings cash card (Figma 248:4566). The demo can show its local cash.
/// Signed-in accounts can read their balance in Wallet after verification.
class SettingsCashCard extends StatelessWidget {
  const SettingsCashCard({super.key});

  @override
  Widget build(BuildContext context) {
    if (AccountSession.live ||
        Repositories.session != null ||
        Repositories.walletLive) {
      return const _SettingsCash();
    }
    return ValueListenableBuilder(
      valueListenable: Scenario.cashCents,
      builder: (context, cents, _) => _SettingsCash(cash: formatCents(cents)),
    );
  }
}

class _SettingsCash extends StatelessWidget {
  const _SettingsCash({this.cash});

  final String? cash;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('CASH', style: VistaType.capsLabel),
            VistaPressable(
              onTap: () => Navigator.of(context).push(TransfersScreen.route()),
              child: SizedBox(
                height: VistaSize.tapTarget,
                child: Center(
                  child: Text('History ›', style: VistaType.secondary),
                ),
              ),
            ),
          ],
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: VistaSpace.md,
          runSpacing: VistaSpace.xs,
          children: [
            if (cash case final amount?)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(amount, style: VistaType.figures(VistaType.sectionCalm)),
                  Text('available to trade', style: VistaType.secondary),
                ],
              ),
            Wrap(
              spacing: VistaSpace.xs,
              children: [
                VistaPillButton(
                  label: 'Deposit',
                  compact: true,
                  variant: VistaPillVariant.accent,
                  onPressed: () => showDepositSheet(context),
                ),
                VistaPillButton(
                  label: 'Withdraw',
                  compact: true,
                  variant: VistaPillVariant.plain,
                  onPressed: () => openWithdraw(context),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  );
}

class _CashLine extends StatelessWidget {
  const _CashLine({required this.cash, this.onOpen});

  /// Blank while the first live read is out.
  final String cash;
  final VoidCallback? onOpen;

  // Figma: no fill, padding 14/14/14/16, 62 tall; label and figure 10
  // apart; the pill 34 tall, 14 in from each side.
  static const double height = 62;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 14, 0),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                button: onOpen != null,
                label: cash.isEmpty
                    ? 'Cash'
                    : 'Cash $cash. Show what’s available',
                excludeSemantics: true,
                child: VistaPressable(
                  onTap: onOpen,
                  child: SizedBox(
                    height: VistaSize.tapTarget,
                    child: Row(
                      children: [
                        Text('CASH', style: VistaType.capsLabel),
                        const SizedBox(width: 10),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              cash,
                              style: VistaType.figures(VistaType.titleDense)
                                  .copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -1,
                                  ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: VistaSpace.sm),
            // Deposit alone, as Figma 138:2302 draws it (owner, 2026-12-01):
            // Withdraw is in the breakdown the cash figure opens, and on
            // Settings' balance card.
            VistaPaperPill(
              label: 'Deposit',
              onPressed: () => showDepositSheet(context),
            ),
          ],
        ),
      ),
    );
  }
}

/// What's free to trade or withdraw, with the ways in and out.
Future<void> showLiquidSheet(BuildContext context, LiquidBalance b) =>
    showVistaSheet<void>(
      context,
      color: VistaColors.control,
      builder: (sheet) => FundingSheetBody(
        children: [
          Text('Cash', style: VistaType.sectionCalm),
          fundingNote(
            'Money in your wallet that isn’t in a position. You can trade or '
            'withdraw it.',
          ),
          FundingCard(
            children: [
              FundingDetailRow('USDC', formatCents(b.cashCents)),
              FundingDetailRow('SOL', _sol(b.sol)),
            ],
          ),
          fundingFine(
            'SOL pays network fees, so keep a little in your wallet.',
          ),
          Row(
            children: [
              Expanded(
                child: VistaPillButton(
                  label: 'Deposit',
                  variant: VistaPillVariant.accent,
                  foreground: VistaColors.onAccent,
                  onPressed: () {
                    Navigator.of(sheet).pop();
                    showDepositSheet(context);
                  },
                ),
              ),
              const SizedBox(width: VistaSpace.md),
              Expanded(
                child: VistaPillButton(
                  label: 'Withdraw',
                  onPressed: () {
                    Navigator.of(sheet).pop();
                    openWithdraw(context);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
