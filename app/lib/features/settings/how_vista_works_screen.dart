import 'package:flutter/material.dart';

import '../../app_shell.dart';
import '../../design_system/design_system.dart';
import '../../scenario/scenario.dart';
import '../account/account_session.dart';
import '../account/account_state.dart';
import '../calls/make_call.dart';
import '../funding/deposit_screens.dart';
import '../make_market/make_market_flow.dart';
import '../market/your_market_screen.dart';
import '../profile/receipts_screen.dart';

enum _Guide {
  calls(
    'Calls',
    'Say what a market will do, backed by a position',
    'A call is a trade you say out loud',
    'Make a call',
    [
      _ExampleRow('ETH breaks \$3,000 this week'),
      _ExampleRow(
        'LONG',
        value: 'Entry \$2,801.10',
        labelColor: VistaColors.long,
      ),
      _ExampleRow(
        'Open position',
        value: '+5.97% so far',
        labelColor: VistaColors.textSecondary,
        valueColor: VistaColors.long,
      ),
    ],
    [
      (
        'Pick an open position and say why.',
        'The market and side come from the position backing your call.',
      ),
      (
        'It goes on the feed with your entry and a live chart.',
        'People can see how it’s going, and back it with a trade of their own.',
      ),
      (
        'It settles when the position closes.',
        'The result reflects the position’s profit or loss at close. Closing at the entry price is a draw.',
      ),
      (
        'Then it stays on your Calls tab.',
        'Right or wrong, it becomes part of your record. Nothing is deleted.',
      ),
    ],
  ),
  traders(
    'Trader markets',
    'Go long or short on how a trader keeps trading',
    'You can trade how a trader trades',
    'Explore trader markets',
    [
      _ExampleRow(
        'A trader',
        value: 'Price follows their trading',
        avatar: true,
      ),
      _ExampleRow(
        'Long: they keep winning',
        value: 'Short: they slip',
        labelColor: VistaColors.long,
        valueColor: VistaColors.short,
      ),
    ],
    [
      (
        'In the demo, traders can open a market on themselves.',
        'Nothing is issued or sold. A trader market is a perpetual market, like the ones for BTC or SOL.',
      ),
      (
        'Its price moves with how they trade right now.',
        'It follows what’s moving in their open positions. Deposits, withdrawals and account size don’t move it.',
      ),
      (
        'Go long if you think they’ll keep winning. Go short if you think they won’t.',
        'You can open, add to and close a position any time, the same way as any other market.',
      ),
      (
        'The trader earns a share of the fees.',
        'When people trade their market, part of every fee goes to them. That’s what pays good traders for being good.',
      ),
    ],
    note: 'Trader markets in this demo trade at 1×. Read Leverage and liquidation to learn how leverage works on other markets.',
  ),
  yourMarket(
    'Your market',
    'Fund your portfolio to open one, and earn from its trading',
    'Open a market on yourself',
    'Open your market',
    [
      _ExampleRow('maya.eth', value: 'Locked', valueColor: VistaColors.amber),
      _ExampleRow('Deposit \$100', value: 'to open it'),
    ],
    [
      (
        'Fund your portfolio to open your market.',
        'The demo lets you try opening a market without moving real funds.',
      ),
      (
        'It starts with no liquidity and grows as people trade it.',
        'Early on, prices can move more. That settles down as more people trade.',
      ),
      (
        'Its price follows your trading, not your balance.',
        'Deposits, withdrawals and account size don’t move it. Your open positions do.',
      ),
      (
        'You earn a share of every fee.',
        'When people trade your market, part of each fee goes to you. There are rules on trading your own market, so it can’t be used to profit from moving it.',
      ),
    ],
  ),
  receipts(
    'Records and receipts',
    'Settled calls stay on your Calls tab, wrong ones too',
    'Your record is every call you’ve made',
    'View my calls',
    [
      _ExampleRow('79% right', value: '42 calls'),
      _ExampleRow(
        '33 right',
        value: '9 wrong',
        labelColor: VistaColors.long,
        valueColor: VistaColors.short,
      ),
    ],
    [
      (
        'Every settled call becomes a receipt.',
        'It shows your side, entry, settle price, close and P/L, fixed when it settled.',
      ),
      (
        'Wrong calls stay.',
        'Nothing is hidden or deleted, so a record means the same thing for everyone.',
      ),
      (
        'Your % right only counts calls made from a position.',
        'Talk without a trade behind it doesn’t count.',
      ),
      (
        'Tap any record number to see the receipts.',
        'It opens that person’s Calls tab, with All and Open filters.',
      ),
    ],
  ),
  leverage(
    'Leverage and liquidation',
    'What 5x means, and when a position closes itself',
    'Leverage makes every move bigger, both ways',
    'Got it',
    [
      _ExampleRow('5x leverage'),
      _ExampleRow(
        'Price +2%',
        value: 'You +10%',
        labelColor: VistaColors.textSecondary,
        valueColor: VistaColors.long,
      ),
      _ExampleRow(
        'Price −2%',
        value: 'You −10%',
        labelColor: VistaColors.textSecondary,
        valueColor: VistaColors.short,
      ),
    ],
    [
      (
        'Leverage multiplies your P/L on the margin you put in.',
        'At 5×, a 2% price move is a 10% change on your margin before fees and funding.',
      ),
      (
        'Your position may be closed when its margin falls too low.',
        'That’s liquidation. You can lose the margin you put in. Check the position for its estimated liquidation price.',
      ),
      (
        'Set a warning before liquidation.',
        'By default you’re warned when the price has gone 75% of the way from your entry to liquidation. Change it in Settings.',
      ),
      (
        'Exits help.',
        'Take-profit and stop-loss orders can help manage risk. The final fill price can differ from the trigger price.',
      ),
    ],
    note: 'Trading with leverage can lose more than you expect quickly. Only trade what you can afford to lose.',
  ),
  funding(
    'Deposits and withdrawals',
    'Moving money in and out, and what it costs',
    'Money in, money out',
    'Add funds',
    [
      _ExampleRow('Deposit', value: 'Card or crypto'),
      _ExampleRow('Withdraw', value: 'To an address you add'),
    ],
    [
      (
        'Add funds with a card or by sending crypto.',
        'Card payments can require verification. Crypto arrives after the network confirms the transfer.',
      ),
      (
        'Your funds stay in your control.',
        'Vista uses an embedded wallet. Review the destination and network any time you send funds.',
      ),
      (
        'Withdraw to an address you’ve added.',
        'You review the amount, the address and the network before anything is sent.',
      ),
      (
        'You see every fee before you confirm.',
        'Your full history of deposits and withdrawals is in Transfers.',
      ),
    ],
  );

  const _Guide(
    this.title,
    this.subtitle,
    this.heading,
    this.action,
    this.example,
    this.steps, {
    this.note,
  });

  final String title;
  final String subtitle;
  final String heading;
  final String action;
  final List<_ExampleRow> example;
  final List<(String, String)> steps;
  final String? note;
}

/// The guide index and its eight articles (Figma 687:5568).
class HowVistaWorksScreen extends StatelessWidget {
  const HowVistaWorksScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const HowVistaWorksScreen());

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          VistaTitleBar(
            title: 'How Vista works',
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _GuideCard(
                  label: 'THE SHORT VERSION',
                  children: [
                    Text(
                      'Back calls you believe. Follow traders with a record '
                      'you trust.',
                      style: VistaType.bodyCalm.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text('GUIDES', style: VistaType.capsLabel),
                const SizedBox(height: 12),
                for (final guide in _Guide.values) _GuideLink(guide),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

String _guideNumber(_Guide guide) =>
    (guide.index + 1).toString().padLeft(2, '0');

class _GuideLink extends StatelessWidget {
  const _GuideLink(this.guide);

  final _Guide guide;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: VistaPressable(
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => _GuideScreen(guide))),
      child: Row(
        children: [
          SizedBox(
            width: 32,
            child: Text(
              _guideNumber(guide),
              style: VistaType.secondary.copyWith(
                color: VistaColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 64),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                border: guide == _Guide.funding
                    ? null
                    : const Border(
                        bottom: BorderSide(color: VistaColors.hairline),
                      ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(guide.title, style: VistaType.bodyDense),
                        const SizedBox(height: 2),
                        Text(guide.subtitle, style: VistaType.secondary),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const VistaSettingChevron(),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _GuideScreen extends StatelessWidget {
  const _GuideScreen(this.guide);

  final _Guide guide;

  bool get _marketLocked =>
      Scenario.cashCents.value == 0 && Scenario.positions.value.isEmpty;

  String? get _actionNote {
    if (AccountSession.live &&
        guide != _Guide.leverage &&
        guide != _Guide.funding) {
      return 'This guide describes a feature available in the demo.';
    }
    if (guide == _Guide.yourMarket &&
        Scenario.activePersona.value == Persona.copier) {
      return 'Switch to the creator account to open a market in the demo.';
    }
    return null;
  }

  String get _actionLabel {
    if (_actionNote != null) return 'Got it';
    if (guide == _Guide.yourMarket) {
      if (AccountState.hasMarket.value) return 'View your market';
      if (_marketLocked) return 'Add funds';
    }
    return guide.action;
  }

  void _act(BuildContext context) {
    final navigator = Navigator.of(context);
    if (_actionNote != null) {
      navigator.pop();
      return;
    }
    switch (guide) {
      case _Guide.calls:
        makeCall(context);
      case _Guide.traders:
        AppShell.showTraderMarkets(context);
      case _Guide.yourMarket:
        if (AccountState.hasMarket.value) {
          navigator.push(YourMarketScreen.route());
        } else if (_marketLocked) {
          showDepositSheet(context);
        } else {
          navigator.push(MakeMarketFlow.route());
        }
      case _Guide.receipts:
        navigator.push(
          ReceiptsScreen.route(Scenario.activePersona.value.handle),
        );
      case _Guide.leverage:
        navigator.pop();
      case _Guide.funding:
        showDepositSheet(context);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          VistaTitleBar(
            title: guide.title,
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              children: [
                Text(
                  'GUIDE ${_guideNumber(guide)}',
                  style: VistaType.capsLabel,
                ),
                const SizedBox(height: 8),
                Semantics(
                  header: true,
                  child: Text(guide.heading, style: VistaType.titleCalm),
                ),
                const SizedBox(height: 16),
                _GuideCard(
                  label: 'EXAMPLE',
                  children: [
                    for (final (i, example) in guide.example.indexed) ...[
                      if (i > 0) const SizedBox(height: 8),
                      if (guide == _Guide.traders && i == 1) ...[
                        const _TraderExampleBar(),
                        const SizedBox(height: 8),
                      ],
                      example,
                    ],
                  ],
                ),
                if (_actionNote case final note?) ...[
                  const SizedBox(height: 16),
                  Text(note, style: VistaType.secondary),
                ],
                const SizedBox(height: 24),
                for (final (i, (title, detail)) in guide.steps.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 24,
                          child: Text(
                            '${i + 1}',
                            style: VistaType.secondary.copyWith(
                              color: VistaColors.textSecondary,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: VistaType.bodyDense),
                              const SizedBox(height: 4),
                              Text(detail, style: VistaType.secondary),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                if (guide.note case final note?)
                  Text(note, style: VistaType.secondary),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: VistaPillButton(
              label: _actionLabel,
              variant: VistaPillVariant.accent,
              onPressed: () => _act(context),
            ),
          ),
        ],
      ),
    ),
  );
}

class _GuideCard extends StatelessWidget {
  const _GuideCard({required this.label, required this.children});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: VistaColors.surface,
      borderRadius: BorderRadius.circular(VistaRadius.sheet),
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: VistaType.capsLabel),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    ),
  );
}

class _ExampleRow extends StatelessWidget {
  const _ExampleRow(
    this.label, {
    this.value,
    this.labelColor = VistaColors.textPrimary,
    this.valueColor = VistaColors.textSecondary,
    this.avatar = false,
  });

  final String label;
  final String? value;
  final Color labelColor;
  final Color valueColor;
  final bool avatar;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      style: VistaType.bodyDense.copyWith(color: labelColor),
    );
    final right = value;
    if (right == null) return text;
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          if (avatar) ...[
            const SizedBox.square(
              dimension: 32,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: VistaColors.surfaceRaised,
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(child: text),
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth / 2),
            child: Text(
              right,
              textAlign: TextAlign.right,
              style: VistaType.secondary.copyWith(color: valueColor),
            ),
          ),
        ],
      ),
    );
  }
}

class _TraderExampleBar extends StatelessWidget {
  const _TraderExampleBar();

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(VistaRadius.pill),
    child: const SizedBox(
      height: 4,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 55, child: ColoredBox(color: VistaColors.long)),
          Expanded(flex: 45, child: ColoredBox(color: VistaColors.short)),
        ],
      ),
    ),
  );
}
