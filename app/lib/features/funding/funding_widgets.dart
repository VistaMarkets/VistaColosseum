import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

import '../../charting/charting.dart' show monthAbbrs;
import '../../design_system/design_system.dart';

/// The pieces every deposit and withdraw screen is built from. Each one is
/// the Figma component of the same name in "Funding components
/// (production)" (file KCbrjAOdNoHDxfDoCddwXU).

/// A rounded surface block holding rows (FundingCard).
class FundingCard extends StatelessWidget {
  const FundingCard({
    super.key,
    required this.children,
    this.gap = 12,
    this.color = VistaColors.surface,
  });

  /// Dark inset used in the approved funding ledger and explanatory cards.
  static const inset = VistaColors.inset;

  final List<Widget> children;
  final double gap;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(VistaSpace.xxl),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(height: gap),
          children[i],
        ],
      ],
    ),
  );
}

enum FundingTone { normal, positive, negative, muted, pending, waiting }

Color toneColor(FundingTone t) => switch (t) {
  FundingTone.normal => VistaColors.textPrimary,
  FundingTone.positive => VistaColors.long,
  FundingTone.negative => VistaColors.short,
  FundingTone.muted => VistaColors.textSecondary,
  FundingTone.pending => VistaColors.accent,
  FundingTone.waiting => VistaColors.favorite,
};

/// Label on the left, value on the right (FundingDetailRow).
class FundingDetailRow extends StatelessWidget {
  const FundingDetailRow(
    this.label,
    this.value, {
    super.key,
    this.tone = FundingTone.normal,
  });

  final String label;
  final String value;
  final FundingTone tone;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: VistaType.rowMedium.copyWith(color: VistaColors.textSecondary),
      ),
      const SizedBox(width: VistaSpace.xl),
      Expanded(
        child: Text(
          value,
          textAlign: TextAlign.right,
          style: VistaType.figures(VistaType.rowStrong)
              .copyWith(color: toneColor(tone)),
        ),
      ),
    ],
  );
}

/// A small status pill: the tone at 16% behind its text (FundingStatusChip).
class FundingStatusChip extends StatelessWidget {
  const FundingStatusChip(this.label, {super.key, required this.tone});

  final String label;
  final FundingTone tone;

  @override
  Widget build(BuildContext context) {
    final c = toneColor(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: tone == FundingTone.muted
            ? VistaColors.surfaceRaised
            : c.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(VistaRadius.md),
      ),
      child: Text(label, style: VistaType.body.copyWith(color: c)),
    );
  }
}

/// A moment on a funding screen, in the device's own time: "Nov 24, 00:05".
/// Lifted from the transfers list when the withdrawal status screen needed
/// the same form for a recheck deadline.
String fundingStamp(DateTime t) {
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${monthAbbrs[l.month - 1]} ${l.day}, ${two(l.hour)}:${two(l.minute)}';
}

/// An amount of [asset] as the funding screens print it: USDC to the cent,
/// SOL to six places with trailing zeros dropped, thousands grouped. Lifted
/// from the transfers list when the card deposit's receipt needed to print
/// the USDC that arrived.
String fundingAmount(Decimal d, String asset) {
  final places = asset == 'USDC' ? 2 : 6;
  final fixed = d.round(scale: places).toStringAsFixed(places);
  final parts = fixed.split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final frac = asset == 'USDC'
      ? parts[1]
      : parts[1].replaceFirst(RegExp(r'0+$'), '');
  return frac.isEmpty ? whole : '$whole.$frac';
}

enum CalloutTone { info, warning, danger }

/// The warning on a withdrawal that expired but can still land
/// (`Withdrawal.stillChecking`). One widget, because the status screen and
/// the transfers receipt must not word this differently: it is what stops a
/// second withdrawal being sent while the first can still arrive.
class WithdrawalRecheckCallout extends StatelessWidget {
  const WithdrawalRecheckCallout({super.key});

  @override
  Widget build(BuildContext context) => const FundingCallout(
    title: 'Don’t send it again yet',
    body:
        'Solana didn’t confirm this transfer in time, but it can still go '
        'through. If you send it again now, both could arrive.',
    tone: CalloutTone.warning,
  );
}

/// What an expired withdrawal's receipt says once no check is running
/// (`Withdrawal.unconfirmed`, not `stillChecking`). One string, because the
/// status screen's receipt and the transfers receipt must give the same
/// advice: nothing proves the transfer unsent, so look before sending again.
const withdrawalUnconfirmedNote =
    'Solana didn’t confirm this transfer in time. Check the '
    'transaction and your balance before you send it again.';

/// The advice on a withdrawal that is not confirmed and no longer being
/// checked. The transfers receipt showed only "Not confirmed" before, which
/// reads as "failed, send it again"; VBE's client contract asks for this
/// advice wherever such a row is shown.
class WithdrawalUnconfirmedCallout extends StatelessWidget {
  const WithdrawalUnconfirmedCallout({super.key});

  @override
  Widget build(BuildContext context) => const FundingCallout(
    title: 'Check before you send it again',
    body: withdrawalUnconfirmedNote,
    tone: CalloutTone.warning,
  );
}

/// A titled note (FundingCallout).
class FundingCallout extends StatelessWidget {
  const FundingCallout({
    super.key,
    required this.title,
    required this.body,
    this.tone = CalloutTone.info,
  });

  final String title;
  final String body;
  final CalloutTone tone;

  @override
  Widget build(BuildContext context) {
    final ink = switch (tone) {
      CalloutTone.info => VistaColors.textMuted,
      CalloutTone.warning => VistaColors.amber,
      CalloutTone.danger => VistaColors.ember,
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FundingCard.inset,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 18,
            height: 18,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: ink),
            ),
            child: Text(
              tone == CalloutTone.info ? 'i' : '!',
              style: VistaType.bodyStrong.copyWith(color: ink, height: 1),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: VistaType.bodyDense.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(body, style: VistaType.secondary),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum FundingStepState { done, current, next }

/// One step of a progress list (FundingStep).
class FundingStep {
  const FundingStep(this.title, this.detail, this.state);

  final String title;
  final String detail;
  final FundingStepState state;
}

/// Steps on a rail: done, the one under way (pulsing), and those to come.
class FundingStepList extends StatelessWidget {
  const FundingStepList(this.steps, {super.key});

  final List<FundingStep> steps;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < steps.length; i++)
        _StepRow(steps[i], last: i == steps.length - 1),
    ],
  );
}

class _StepRow extends StatelessWidget {
  const _StepRow(this.step, {required this.last});

  final FundingStep step;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final label = switch (step.state) {
      FundingStepState.done => 'done',
      FundingStepState.current => 'in progress',
      FundingStepState.next => 'next',
    };
    return Semantics(
      label: '${step.title}, $label. ${step.detail}',
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              children: [
                _Marker(step.state),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: step.state == FundingStepState.done
                            ? VistaColors.paper
                            : VistaColors.leader,
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: last ? 0 : 17),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      step.title,
                      style: VistaType.bodyDense.copyWith(
                        fontWeight: FontWeight.w700,
                        color: step.state == FundingStepState.next
                            ? VistaColors.textSecondary
                            : VistaColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      step.detail,
                      style: VistaType.bodyMedium.copyWith(
                        color: VistaColors.textSecondary,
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
}

class _Marker extends StatefulWidget {
  const _Marker(this.state);

  final FundingStepState state;

  @override
  State<_Marker> createState() => _MarkerState();
}

class _MarkerState extends State<_Marker> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_Marker old) {
    super.didUpdateWidget(old);
    _sync();
  }

  /// A few gentle pulses on the step under way, then it rests; none under
  /// reduce motion.
  void _sync() {
    final animate =
        widget.state == FundingStepState.current &&
        !MediaQuery.disableAnimationsOf(context);
    if (animate && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true, count: 6);
    } else if (!animate) {
      _pulse.value = 0;
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const size = 18.0;
    return switch (widget.state) {
      FundingStepState.done => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: VistaColors.paper,
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.check_rounded,
          size: 12,
          color: VistaColors.ink,
        ),
      ),
      FundingStepState.current => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Color(0xFFFFC83A), width: 2),
        ),
        child: FadeTransition(
          opacity: Tween(begin: 1.0, end: 0.35).animate(_pulse),
          child: Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: Color(0xFFFFC83A),
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
      FundingStepState.next => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: VistaColors.leader, width: 1.5),
        ),
      ),
    };
  }
}

/// The big amount with its unit (FundingAmount).
class FundingAmount extends StatelessWidget {
  const FundingAmount({
    super.key,
    required this.amount,
    this.unit,
    this.error = false,
    this.placeholder = false,
    this.brand = false,
  });

  final String amount;
  final String? unit;
  final bool error;
  final bool placeholder;
  final bool brand;

  @override
  Widget build(BuildContext context) {
    final color = error
        ? VistaColors.short
        : placeholder
        ? VistaColors.textPlaceholder
        : VistaColors.textPrimary;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              amount,
              style: VistaType.figures(
                brand ? VistaType.amountEntry : VistaType.display,
              ).copyWith(fontSize: brand ? 48 : 56, color: color),
            ),
          ),
        ),
        if (unit != null) ...[
          const SizedBox(width: VistaSpace.md),
          Text(
            unit!,
            style: VistaType.headline.copyWith(
              fontSize: brand ? 28 : 20,
              color: brand ? VistaColors.textDim : VistaColors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

/// An icon in a soft circle, for result screens (FundingStatusIcon).
class FundingStatusIcon extends StatelessWidget {
  const FundingStatusIcon(this.icon, {super.key, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 70,
    height: 70,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.18),
      shape: BoxShape.circle,
    ),
    child: Icon(icon, size: 30, color: color),
  );
}

/// A pushed funding screen: title bar, scrolling content, pinned footer.
class FundingScaffold extends StatelessWidget {
  const FundingScaffold({
    super.key,
    required this.title,
    required this.content,
    this.footer = const [],
    this.close = false,
    this.centered = false,
    this.onBack,
    this.contentTop = VistaSpace.gutter,
    this.contentGap = VistaSpace.gutter,
    this.footerBottom = VistaSpace.gutter,
    this.footerGap = VistaSpace.md,
  });

  final String title;
  final List<Widget> content;
  final List<Widget> footer;

  /// Show a close glyph instead of back (a flow's first or last screen).
  final bool close;
  final bool centered;
  final VoidCallback? onBack;
  final double contentTop;
  final double contentGap;
  final double footerBottom;
  final double footerGap;

  @override
  Widget build(BuildContext context) {
    final back = onBack ?? () => Navigator.of(context).maybePop();
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: VistaSize.tapTarget,
              child: close
                  ? Row(
                      children: [
                        const SizedBox(width: VistaSpace.xs),
                        IconButton(
                          onPressed: back,
                          tooltip: 'Close',
                          icon: const Icon(
                            Icons.close_rounded,
                            color: VistaColors.textPrimary,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            title,
                            textAlign: TextAlign.center,
                            style: VistaType.tab,
                          ),
                        ),
                        const SizedBox(width: 52),
                      ],
                    )
                  : VistaTitleBar(onBack: back, title: title),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  VistaSpace.gutter,
                  contentTop,
                  VistaSpace.gutter,
                  VistaSpace.gutter,
                ),
                child: Column(
                  crossAxisAlignment: centered
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < content.length; i++) ...[
                      if (i > 0) SizedBox(height: contentGap),
                      content[i],
                    ],
                  ],
                ),
              ),
            ),
            if (footer.isNotEmpty)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  VistaSpace.gutter,
                  VistaSpace.xl,
                  VistaSpace.gutter,
                  footerBottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < footer.length; i++) ...[
                      if (i > 0) SizedBox(height: footerGap),
                      footer[i],
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A funding sheet's padded body: content, then actions.
class FundingSheetBody extends StatelessWidget {
  const FundingSheetBody({
    super.key,
    required this.children,
    this.brand = false,
    this.gap = VistaSpace.gutter,
  });

  final List<Widget> children;
  final bool brand;
  final double gap;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: brand
          ? const EdgeInsets.fromLTRB(16, 10, 16, 0)
          // The page gutter at the sides, as every other sheet (it was
          // 20 here alone).
          : const EdgeInsets.fromLTRB(
              VistaSpace.gutter,
              VistaSpace.section,
              VistaSpace.gutter,
              VistaSpace.gutter,
            ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (brand) ...[
            const Center(child: VistaDragHandle(color: VistaColors.line)),
            const SizedBox(height: 20),
          ],
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: gap),
            children[i],
          ],
        ],
      ),
    ),
  );
}

/// Secondary text under a title.
Text fundingNote(String s, {TextAlign? align}) => Text(
  s,
  textAlign: align,
  style: VistaType.rowMedium.copyWith(color: VistaColors.textSecondary),
);

/// Small print.
Text fundingFine(String s, {TextAlign? align, Color? color}) => Text(
  s,
  textAlign: align,
  style: VistaType.caption.copyWith(
    fontSize: 12,
    color: color ?? VistaColors.textSecondary,
  ),
);

/// An address in groups of four with the first and last group bold, so the
/// ends can be checked against another wallet.
Widget chunkedAddress(String address, {double size = 15, bool mono = false}) {
  final groups = <String>[];
  for (var i = 0; i < address.length; i += 4) {
    groups.add(address.substring(i, (i + 4).clamp(0, address.length)));
  }
  final base = (mono ? VistaType.monoValue : VistaType.rowMedium).copyWith(
    fontSize: size,
    color: VistaColors.textSecondary,
  );
  final bold = (mono ? VistaType.monoValue : VistaType.rowStrong).copyWith(
    fontSize: size,
    color: VistaColors.textPrimary,
  );
  return Text.rich(
    TextSpan(
      children: [
        for (var i = 0; i < groups.length; i++)
          TextSpan(
            text: '${groups[i]}${i < groups.length - 1 ? ' ' : ''}',
            style: i == 0 || i == groups.length - 1 ? bold : base,
          ),
      ],
    ),
    semanticsLabel: address,
  );
}
