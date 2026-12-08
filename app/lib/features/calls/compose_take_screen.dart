import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../moderation/moderation.dart';
import '../../core/numeric/decimal_ops.dart';
import '../../design_system/design_system.dart';
import '../live/market_prices.dart';
import '../../scenario/scenario.dart';
import '../portfolio/portfolio_mock.dart';
import '../trade/trade_mock.dart';
import '../home/trade_idea_card.dart';
import '../trade/caller_play_screen.dart';
import 'call_position_preview.dart';
import 'take.dart';

/// Make a call, as Figma's "make call page" (248:3792) draws it: Cancel and
/// Post on top; your strip as a draft ("Entry … / Holding": your own open
/// position, so the status is known); the call's text; the position that
/// backs it, with its move since entry and its replay; the public-record
/// line and the count left; and Submit Call. Post and Submit Call do the
/// same thing. Pops with the new [Take].
class ComposeTakeScreen extends StatefulWidget {
  const ComposeTakeScreen({super.key, required this.position});

  final PortfolioPosition position;

  static const maxLength = 280;

  static Route<Take> route(PortfolioPosition position) =>
      MaterialPageRoute(builder: (_) => ComposeTakeScreen(position: position));

  /// The position as the order a backed take shows, in the market's own
  /// prices.
  static CallerPost backing(PortfolioPosition p, {String age = 'now'}) {
    final d = p.detail;
    final base = MarketPrices.shown(MarketPrices.base(d.symbol));
    // The position's levels as shares, exact to eight places.
    Decimal ratio(Decimal a, Decimal b) =>
        divide(a, b, scale: 8) ?? Decimal.one;
    return CallerPost(
      handle: PortfolioMock.handle,
      age: age,
      side: p.side,
      leverage: p.leverage,
      entryRatio: ratio(d.entry, base),
      // The cents it holds, not its size's words, which show whole dollars.
      size: Decimal.fromInt(p.notionalCents).shift(-2),
      takeProfit: ratio(d.takeProfit, d.entry),
      stopLoss: ratio(d.stopLoss, d.entry),
      message: '',
    );
  }

  @override
  State<ComposeTakeScreen> createState() => _ComposeTakeScreenState();
}

class _ComposeTakeScreenState extends State<ComposeTakeScreen> {
  final _text = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Editing clears a filtered word's warning.
    _text.addListener(() => setState(() => _flagged = null));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _canPost => _text.text.trim().isNotEmpty;

  /// What posting means (Terms §9): before an account's first post, and as
  /// a line under the take.
  static const recordNotice =
      'Your call and its result go on your public record. It can\'t be '
      'edited or deleted later.';

  /// A word the filter caught, shown under the text until it's edited.
  String? _flagged;

  Future<void> _post() async {
    // Objectionable text never goes live (Apple 1.2).
    final bad = Moderation.objectionable(_text.text);
    if (bad != null) {
      HapticFeedback.heavyImpact();
      setState(() => _flagged = bad);
      return;
    }
    // The account's first post waits on the public-record notice.
    if (Scenario.needsRecordNotice) {
      final ok = await showVistaSheet<bool>(
        context,
        builder: (_) => const _RecordNoticeSheet(),
      );
      if (ok != true || !mounted) return;
      Scenario.seeRecordNotice();
    }
    final p = widget.position;
    HapticFeedback.lightImpact();
    Navigator.of(context).pop(
      Take(
        handle: PortfolioMock.handle,
        side: p.side,
        accuracy: '82% right',
        age: 'now',
        ticker: p.detail.symbol,
        body: _text.text.trim(),
        likes: 0,
        call: ComposeTakeScreen.backing(p),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.position;
    final draft = callerPlayIdea(
      ComposeTakeScreen.backing(p, age: 'Draft'),
      p.detail.symbol,
    );
    final field = VistaType.bodyCalm.copyWith(color: VistaColors.textPrimary);
    final left = ComposeTakeScreen.maxLength - _text.text.characters.length;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Cancel · Post
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: VistaSpace.gutter,
              ),
              child: SizedBox(
                height: VistaSize.tapTarget + VistaSpace.md,
                child: Row(
                  children: [
                    VistaPressable(
                      onTap: () => Navigator.of(context).maybePop(),
                      child: SizedBox(
                        height: VistaSize.tapTarget,
                        child: Center(
                          child: Text(
                            'Cancel',
                            style: VistaType.bodyCalm.copyWith(
                              color: VistaColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Semantics(
                      button: true,
                      enabled: _canPost,
                      label: 'Post',
                      excludeSemantics: true,
                      child: VistaPressable(
                        onTap: _canPost ? _post : null,
                        child: SizedBox(
                          height: VistaSize.tapTarget,
                          child: Center(
                            // Paper once there's something to post; a quiet
                            // grey pill until then.
                            child: AnimatedContainer(
                              duration: VistaMotion.state,
                              padding: const EdgeInsets.symmetric(
                                horizontal: VistaSpace.gutter + VistaSpace.xs,
                                vertical: VistaSpace.md,
                              ),
                              decoration: BoxDecoration(
                                color: _canPost
                                    ? VistaColors.action
                                    : VistaColors.surfaceRaised,
                                borderRadius: BorderRadius.circular(
                                  VistaRadius.pill,
                                ),
                              ),
                              child: Text(
                                'Post',
                                style: VistaType.sectionDense.copyWith(
                                  color: _canPost
                                      ? VistaColors.onAction
                                      : VistaColors.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.only(bottom: VistaSpace.gutter),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: VistaSpace.md),
                    // You, as the call will read: your strip, as a draft.
                    CallerStrip(
                      idea: draft,
                      status: 'Holding',
                      showMore: false,
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        VistaSpace.section + VistaSpace.md,
                        VistaSpace.xl,
                        VistaSpace.section + VistaSpace.md,
                        0,
                      ),
                      child: TextField(
                        controller: _text,
                        autofocus: true,
                        minLines: 2,
                        maxLines: null,
                        maxLength: ComposeTakeScreen.maxLength,
                        maxLengthEnforcement: MaxLengthEnforcement.enforced,
                        keyboardType: TextInputType.multiline,
                        textCapitalization: TextCapitalization.sentences,
                        style: field,
                        cursorColor: VistaColors.accent,
                        decoration: InputDecoration(
                          isCollapsed: true,
                          border: InputBorder.none,
                          counterText: '',
                          hintText: "What's your call?",
                          hintStyle: field.copyWith(
                            color: VistaColors.textPlaceholder,
                          ),
                        ),
                      ),
                    ),
                    if (_flagged != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          VistaSpace.section + VistaSpace.md,
                          VistaSpace.sm,
                          VistaSpace.section + VistaSpace.md,
                          0,
                        ),
                        child: Text(
                          'Remove "$_flagged" to post. Calls can\'t '
                          'include abuse or slurs.',
                          style: VistaType.secondary.copyWith(
                            color: VistaColors.short,
                          ),
                        ),
                      ),
                    const SizedBox(height: VistaSpace.xl),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: VistaSpace.md,
                      ),
                      child: CallPositionPreview(idea: draft),
                    ),
                    const SizedBox(height: VistaSpace.xl),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: VistaSpace.gutter,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              recordNotice,
                              style: VistaType.secondary.copyWith(
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ),
                          const SizedBox(width: VistaSpace.lg),
                          Text(
                            '$left',
                            style: VistaType.bodyDense.copyWith(
                              fontWeight: FontWeight.w500,
                              color: left < 20
                                  ? VistaColors.short
                                  : VistaColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                VistaSpace.gutter,
                VistaSpace.md,
                VistaSpace.gutter,
                VistaSpace.md,
              ),
              child: VistaPrimaryButton(
                label: 'Submit Call',
                enabled: _canPost,
                onPressed: _post,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Before an account's first post: what posting a call means. Post goes
/// ahead; closing it posts nothing.
class _RecordNoticeSheet extends StatelessWidget {
  const _RecordNoticeSheet();

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context).bottom;
    return Container(
      decoration: const BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(VistaRadius.sheet),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        VistaSpace.lg,
        VistaSpace.gutter,
        VistaSpace.gutter + safe,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: VistaDragHandle()),
          const SizedBox(height: VistaSheetSpace.handleToTitle),
          Text('Your calls are public', style: VistaType.sectionCalm),
          const SizedBox(height: VistaSheetSpace.titleToNote),
          Text(
            _ComposeTakeScreenState.recordNotice,
            style: VistaType.bodyRegular,
          ),
          const SizedBox(height: VistaSheetSpace.noteToBody),
          VistaPrimaryButton(
            label: 'Post',
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
  }
}
