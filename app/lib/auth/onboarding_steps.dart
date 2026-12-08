import 'package:flutter/material.dart';

import '../design_system/design_system.dart';

/// Sign-up's four steps, in the Figma order (as-built "Vista — every page",
/// row 01): Before you start, Build your feed, Pick a handle, Add funds.
/// See `docs/plans/2026-10-30-sign-in-onboarding.md` § Target flow.
abstract final class OnboardingSteps {
  static const total = 4;
  static const beforeYouStart = 1;
  static const feed = 2;
  static const handle = 3;
  static const funds = 4;
}

/// "2 of 4" at the top right of an onboarding step, read as "Step 2 of 4".
class OnboardingStepCount extends StatelessWidget {
  const OnboardingStepCount(this.step, {super.key});

  final int step;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Step $step of ${OnboardingSteps.total}',
      child: ExcludeSemantics(
        child: Text(
          '$step of ${OnboardingSteps.total}',
          style: VistaType.body.copyWith(color: VistaColors.textSecondary),
        ),
      ),
    );
  }
}

/// The dot-matrix progress bar across the top of an onboarding step: one
/// segment per step, its dots Paper once reached and charcoal blocks after.
/// Fluid: each segment fits as many dots as its width allows.
class OnboardingDots extends StatelessWidget {
  const OnboardingDots(this.step, {super.key});

  final int step;

  static const _dot = 7.0;
  static const _gap = 2.0;
  static const _segmentGap = 8.0;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: _dot,
        child: Row(
          children: [
            for (var i = 0; i < OnboardingSteps.total; i++) ...[
              if (i > 0) const SizedBox(width: _segmentGap),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final count = ((box.maxWidth + _gap) / (_dot + _gap))
                        .floor()
                        .clamp(1, 64);
                    final color = i < step
                        ? VistaColors.paper
                        : VistaColors.surfaceRaised;
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var d = 0; d < count; d++)
                          Container(
                            width: _dot,
                            height: _dot,
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(1.5),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
