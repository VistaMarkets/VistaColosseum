import 'package:flutter/material.dart';

import '../design_system/design_system.dart';
import 'auth_widgets.dart';

/// The end of sign-up (as-built Figma 450:4591, 450:4688): a dot-matrix tick
/// in Highlighter, the screen's one brand moment, "You're in", and Go to
/// Home.
///
/// The Figma "deposited" frame names an amount ("$250 added"). The amount
/// isn't known here (the deposit sheet reports nothing back, and money can
/// take a while to arrive), so after a deposit the line says what happens
/// next instead of a figure.
class YoureInScreen extends StatelessWidget {
  const YoureInScreen({
    super.key,
    required this.openedDeposit,
    required this.onContinue,
  });

  /// The deposit sheet was opened on the step before.
  final bool openedDeposit;
  final VoidCallback onContinue;

  /// The tick, row by row, 12 dots wide (Figma's matrix).
  static const _tick = [
    '..........##',
    '.........##.',
    '........##..',
    '###....##...',
    '.###..##....',
    '..#####.....',
    '...###......',
  ];
  static const _dot = 14.0;
  static const _gap = 3.0;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: VistaColors.background,
      body: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            VistaSpace.gutter,
            0,
            VistaSpace.gutter,
            bottom > 0 ? bottom + VistaSpace.md : VistaSpace.gutter,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ExcludeSemantics(
                          child: Column(
                            children: [
                              for (final row in _tick)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: _gap),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      for (final c in row.split(''))
                                        Container(
                                          width: _dot,
                                          height: _dot,
                                          margin: const EdgeInsets.only(
                                            right: _gap,
                                          ),
                                          decoration: BoxDecoration(
                                            color: c == '#'
                                                ? VistaColors.highlighter
                                                : const Color(0x00000000),
                                            borderRadius: BorderRadius.circular(
                                              3,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: VistaSpace.sectionLg),
                        Semantics(
                          header: true,
                          child: Text(
                            'You’re in',
                            textAlign: TextAlign.center,
                            style: VistaType.hero.copyWith(
                              color: VistaColors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(height: VistaSpace.md),
                        Text(
                          openedDeposit
                              ? 'Your deposit shows in your wallet once it '
                                    'arrives.'
                              : 'Add funds whenever you’re ready.',
                          textAlign: TextAlign.center,
                          style: VistaType.bodyRegular.copyWith(
                            color: VistaColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              AuthButton(
                label: 'Go to Home',
                color: VistaColors.paper,
                foreground: VistaColors.ink,
                onTap: onContinue,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
