import 'package:decimal/decimal.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/repositories.dart';
import '../../charting/charting.dart' show monthAbbrs;
import '../../design_system/design_system.dart';
import '../account/account_session.dart';
import 'cashout_screens.dart';
import 'funding.dart';
import 'funding_repository.dart';
import 'funding_widgets.dart';

String _short(String a) =>
    a.length <= 9 ? a : '${a.substring(0, 4)}…${a.substring(a.length - 4)}';

String _day(DateTime day, DateTime now) {
  final n = now.toLocal();
  if (day == DateTime(n.year, n.month, n.day)) return 'TODAY';
  if (day == DateTime(n.year, n.month, n.day - 1)) return 'YESTERDAY';
  return '${monthAbbrs[day.month - 1].toUpperCase()} ${day.day}';
}

Future<void> _explorer(String sig) => launchUrl(
  Uri.parse('https://explorer.solana.com/tx/$sig'),
  mode: LaunchMode.inAppBrowserView,
);

sealed class _Item {
  DateTime get at;
}

class _Out extends _Item {
  _Out(this.w);
  final Withdrawal w;
  @override
  DateTime get at => w.createdAt;
}

class _Cash extends _Item {
  _Cash(this.c);
  final CashOut c;
  @override
  DateTime get at => c.createdAt;
}

class _In extends _Item {
  _In(this.d);
  final FundingDeposit d;
  @override
  DateTime get at => d.arrived;
}

enum _Filter { all, deposits, withdrawals }

/// Transfers (Figma done 628:4845), reached from Settings. Rows keep the
/// asset and status supplied by the current funding and wallet sources.
class TransfersScreen extends StatefulWidget {
  const TransfersScreen({super.key, this.repository, this.now});

  final FundingRepository? repository;
  final DateTime Function()? now;

  static Route<void> route() =>
      CupertinoPageRoute(builder: (_) => const TransfersScreen());

  @override
  State<TransfersScreen> createState() => _TransfersScreenState();
}

class _TransfersScreenState extends State<TransfersScreen> {
  FundingRepository get _repo => widget.repository ?? Funding.repository;

  bool get _demo =>
      _repo.simulated && !Repositories.walletLive && !AccountSession.live;
  bool get _hasFunding => _demo || !_repo.simulated;
  bool get _hasTransfers => _hasFunding || Repositories.walletLive;

  final _refreshIndicator = GlobalKey<RefreshIndicatorState>();
  Future<void>? _request;
  List<_Item>? _items;
  bool _failed = false;
  _Filter _filter = _Filter.all;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() =>
      _request ??= _load().whenComplete(() => _request = null);

  Future<List<FundingDeposit>> _deposits() async {
    if (!Repositories.walletLive) {
      return _demo ? List.of(DemoFundingRepository.deposits) : const [];
    }
    final page = await Repositories.wallet.deposits();
    return [
      for (final d in page.items)
        FundingDeposit(
          asset: d.asset,
          amount: d.amount.value,
          arrived: d.blockTime,
          txSignature: d.txSignature,
          account: d.tokenAccount,
          slot: d.slot,
        ),
    ];
  }

  Future<void> _load() async {
    try {
      final (withdrawals, deposits, cashOuts) = await (
        _hasFunding ? _repo.withdrawals() : Future.value(const <Withdrawal>[]),
        _deposits(),
        _hasFunding ? _repo.cashOuts() : Future.value(const <CashOut>[]),
      ).wait;
      final items = <_Item>[
        for (final w in withdrawals) _Out(w),
        for (final d in deposits) _In(d),
        for (final c in cashOuts) _Cash(c),
      ]..sort((a, b) => b.at.compareTo(a.at));
      if (mounted) {
        setState(() {
          _items = items;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: VistaSize.tapTarget,
              child: VistaTitleBar(
                title: 'Transfers',
                onBack: () => Navigator.of(context).maybePop(),
              ),
            ),
            Expanded(
              child: RefreshIndicator.adaptive(
                key: _refreshIndicator,
                onRefresh: _refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final f in _Filter.values)
                          VistaFilterChip(
                            label: switch (f) {
                              _Filter.all => 'All',
                              _Filter.deposits => 'Deposits',
                              _Filter.withdrawals => 'Withdrawals',
                            },
                            selected: f == _filter,
                            onPressed: () => setState(() => _filter = f),
                            tab: true,
                            horizontalPadding: 14,
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    ..._history(),
                    const SizedBox(height: 24),
                    Text(
                      'Deposits and withdrawals only. '
                      'Trades are in Account › Positions › History.',
                      style: VistaType.bodyMedium.copyWith(
                        color: VistaColors.textMuted,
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

  List<Widget> _history() {
    final items = _items;
    if (!_hasTransfers) {
      return const [
        VistaEmptyState(message: 'Transfer history is unavailable'),
      ];
    }
    if (items == null) {
      return [
        if (_failed)
          VistaEmptyState.error(
            what: 'your transfers',
            onRetry: () => _refreshIndicator.currentState?.show(),
          )
        else
          const VistaSkeletonList(count: 3, label: 'Loading transfers'),
      ];
    }
    final filtered = items.where(
      (i) => switch (_filter) {
        _Filter.all => true,
        _Filter.deposits => i is _In,
        _Filter.withdrawals => i is _Out || i is _Cash,
      },
    );
    final now = _now();
    final rows = <Widget>[
      if (_failed)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text(
            'Couldn’t refresh your transfers. Showing the last update.',
            style: VistaType.bodyMedium.copyWith(color: VistaColors.textMuted),
          ),
        ),
    ];
    DateTime? day;
    for (final i in filtered) {
      final date = DateUtils.dateOnly(i.at.toLocal());
      if (date != day) {
        if (day != null) rows.add(const SizedBox(height: 16));
        rows.add(
          Text(
            _day(date, now),
            style: VistaType.capsLabel.copyWith(letterSpacing: 0),
          ),
        );
        rows.add(const SizedBox(height: 4));
        day = date;
      }
      rows.add(_row(i));
    }
    if (day == null) {
      rows.add(const VistaEmptyState(message: 'No transfers yet.'));
    }
    return rows;
  }

  String _datedStatus(String title, DateTime? at) {
    if (at == null) return title;
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(at.toLocal()),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return '$title, $time';
  }

  DateTime _now() => (widget.now ?? DateTime.now)();

  Widget _row(_Item i) => switch (i) {
    _Out(:final w) => TransferRow(
      incoming: false,
      title: 'Withdrawal',
      detail: 'To ${_short(w.destinationAddress)}',
      amount: '−${fundingAmount(w.amount, w.asset.symbol)} ${w.asset.symbol}',
      status: switch (w.state) {
        WithdrawalState.confirmed => _datedStatus('Final', w.finalizedAt),
        WithdrawalState.failed => withdrawalFailureLabel(w, _now()),
        WithdrawalState.rejected || WithdrawalState.dryRun => 'Nothing sent',
        _ => 'On its way',
      },
      statusColor: switch (w.state) {
        WithdrawalState.confirmed ||
        WithdrawalState.dryRun => VistaColors.textMuted,
        WithdrawalState.failed when w.stillChecking(_now()) =>
          VistaColors.amber,
        WithdrawalState.failed || WithdrawalState.rejected => VistaColors.ember,
        _ => VistaColors.amber,
      },
      onTap: () => Navigator.of(context).push(
        CupertinoPageRoute<void>(
          builder: (_) => WithdrawalReceiptScreen(w, now: _now()),
        ),
      ),
    ),
    _Cash(:final c) => TransferRow(
      incoming: false,
      title: 'Cash out',
      detail: c.destination,
      amount: '−${fundingAmount(c.usdc, 'USDC')} USDC',
      status: switch (c.step) {
        CashOutStep.paid => 'Paid out',
        CashOutStep.failed => 'Didn’t go through',
        _ => 'On its way',
      },
      statusColor: switch (c.step) {
        CashOutStep.paid => VistaColors.textMuted,
        CashOutStep.failed => VistaColors.ember,
        _ => VistaColors.amber,
      },
      onTap: () => Navigator.of(context).push(
        CupertinoPageRoute<void>(
          builder: (_) => CashOutReceiptScreen(c, stamp: _stamp(c.createdAt)),
        ),
      ),
    ),
    _In(:final d) => TransferRow(
      incoming: true,
      title: 'Deposit',
      detail: '${d.asset} on Solana',
      amount: '+${fundingAmount(d.amount, d.asset)} ${d.asset}',
      status: _datedStatus('Final', d.arrived),
      statusColor: VistaColors.textMuted,
      onTap: () => Navigator.of(
        context,
      ).push(CupertinoPageRoute<void>(builder: (_) => DepositReceiptScreen(d))),
    ),
  };
}

/// A transfer opens its receipt. The row grows when a status or amount
/// needs a second line on a narrow device.
class TransferRow extends StatelessWidget {
  const TransferRow({
    super.key,
    required this.incoming,
    required this.title,
    required this.detail,
    required this.amount,
    required this.status,
    required this.statusColor,
    required this.onTap,
  });

  final bool incoming;
  final String title;
  final String detail;
  final String amount;
  final String status;
  final Color statusColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '$title, $detail, $amount, $status',
    excludeSemantics: true,
    child: VistaPressable(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(vertical: 8),
        alignment: Alignment.centerLeft,
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: VistaColors.surfaceRaised,
                shape: BoxShape.circle,
              ),
              child: VistaIcon(
                incoming ? VistaAssets.transferDown : VistaAssets.transferUp,
                size: 12,
                height: 15,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: VistaType.bodyDense),
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    style: VistaType.bodyMedium.copyWith(
                      color: VistaColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    amount,
                    textAlign: TextAlign.end,
                    style: VistaType.figures(VistaType.bodyDense),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    status,
                    textAlign: TextAlign.end,
                    style: VistaType.bodyMedium.copyWith(color: statusColor),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// How a failed withdrawal is named in the transfers list and its receipt.
/// Three cases, because "failed" covers three things the user must be able
/// to tell apart: Solana refused it (the money stayed, [Withdrawal.refused]);
/// the backend is still looking it up (unknown, [Withdrawal.stillChecking]);
/// no check is running and nothing proves it unsent
/// ([Withdrawal.unconfirmed]).
String withdrawalFailureLabel(Withdrawal w, DateTime now) =>
    w.stillChecking(now)
    ? 'Checking'
    : w.unconfirmed
    ? 'Not confirmed'
    : 'Didn’t go through';

/// D2 · A withdrawal's receipt, as it stood at [now] (when it was opened).
class WithdrawalReceiptScreen extends StatelessWidget {
  const WithdrawalReceiptScreen(this.w, {super.key, this.now});

  final Withdrawal w;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final at = now ?? DateTime.now();
    final final_ = w.state == WithdrawalState.confirmed;
    final checking = w.stillChecking(at);
    final (label, tone) = switch (w.state) {
      WithdrawalState.confirmed => ('Final on Solana', FundingTone.positive),
      WithdrawalState.failed => (
        withdrawalFailureLabel(w, at),
        checking ? FundingTone.waiting : FundingTone.negative,
      ),
      WithdrawalState.rejected ||
      WithdrawalState.dryRun => ('Nothing sent', FundingTone.negative),
      _ => ('On its way', FundingTone.pending),
    };
    final fee =
        (Decimal.fromBigInt(w.feeLamports) / Decimal.fromInt(1000000000))
            .toDecimal(scaleOnInfinitePrecision: 9);
    return FundingScaffold(
      title: 'Withdrawal',
      content: [
        const SizedBox(height: VistaSpace.md),
        Text(
          '−${fundingAmount(w.amount, w.asset.symbol)} ${w.asset.symbol}',
          textAlign: TextAlign.center,
          style: VistaType.figures(VistaType.display),
        ),
        Center(child: FundingStatusChip(label, tone: tone)),
        FundingCard(
          children: [
            FundingStepList([
              FundingStep(
                'Requested',
                _stamp(w.createdAt),
                FundingStepState.done,
              ),
              FundingStep(
                'Sent to Solana',
                w.submittedAt == null ? 'Not sent' : _stamp(w.submittedAt!),
                w.submittedAt == null
                    ? FundingStepState.next
                    : FundingStepState.done,
              ),
              // An unconfirmed row's `finalizedAt` is when it was marked
              // failed, so it never stands in for a time the transfer became
              // final.
              FundingStep(
                'Final',
                checking
                    ? 'Checking until ${_stamp(w.recheckUntil!)}'
                    : w.unconfirmed
                    ? 'Not confirmed'
                    : w.finalizedAt == null
                    ? 'Waiting'
                    : _stamp(w.finalizedAt!),
                final_
                    ? FundingStepState.done
                    : checking
                    ? FundingStepState.current
                    : FundingStepState.next,
              ),
            ]),
          ],
        ),
        if (checking)
          const WithdrawalRecheckCallout()
        else if (w.unconfirmed)
          const WithdrawalUnconfirmedCallout(),
        FundingCard(
          children: [
            const VistaSectionHead(title: 'TO'),
            chunkedAddress(w.destinationAddress),
            FundingDetailRow(
              'Network fee',
              '${fee.toString().replaceFirst(RegExp(r'\.?0+$'), '')} SOL',
            ),
            if (w.txSignature != null)
              FundingDetailRow('Transaction', _short(w.txSignature!)),
            FundingDetailRow('Reference', _short(w.id)),
          ],
        ),
        if (w.txSignature != null)
          TextButton(
            onPressed: () => _explorer(w.txSignature!),
            child: Text(
              'View on Solana Explorer',
              style: VistaType.rowStrong.copyWith(color: VistaColors.accent),
            ),
          ),
      ],
    );
  }
}

/// D3 · A deposit's receipt. The sender isn't shown: the deposit record
/// has the transaction, not who sent it.
class DepositReceiptScreen extends StatelessWidget {
  const DepositReceiptScreen(this.d, {super.key});

  final FundingDeposit d;

  @override
  Widget build(BuildContext context) => FundingScaffold(
    title: 'Deposit',
    content: [
      const SizedBox(height: VistaSpace.md),
      Text(
        '+${fundingAmount(d.amount, d.asset)} ${d.asset}',
        textAlign: TextAlign.center,
        style: VistaType.figures(VistaType.display)
            .copyWith(color: VistaColors.long),
      ),
      const Center(
        child: FundingStatusChip('Final on Solana', tone: FundingTone.positive),
      ),
      FundingCard(
        children: [
          FundingDetailRow('Arrived', _stamp(d.arrived)),
          const FundingDetailRow('Network', 'Solana'),
          if (d.account != null)
            FundingDetailRow(
              'Into',
              'Your ${d.asset} account  ${_short(d.account!)}',
            ),
          if (d.txSignature != null)
            FundingDetailRow('Transaction', _short(d.txSignature!)),
          if (d.slot != null) FundingDetailRow('Slot', '${d.slot}'),
        ],
      ),
      fundingFine(
        'Vista shows the transaction, not who sent it. Open it in the explorer '
        'to see the sender.',
      ),
      if (d.txSignature != null)
        TextButton(
          onPressed: () => _explorer(d.txSignature!),
          child: Text(
            'View on Solana Explorer',
            style: VistaType.rowStrong.copyWith(color: VistaColors.accent),
          ),
        ),
    ],
  );
}

String _stamp(DateTime t) => fundingStamp(t);
