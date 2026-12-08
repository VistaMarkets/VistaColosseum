import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design_system/design_system.dart';

/// A gate's read-only message, with the heading treatment from sign-in and
/// actions in the bottom safe area. The notice can scroll on short phones.
class AuthNotice extends StatelessWidget {
  const AuthNotice({
    super.key,
    required this.title,
    required this.description,
    required this.actions,
    this.details = const [],
    this.label,
    this.leading,
    this.illustration,
    this.onBackBlocked,
  });

  final String title, description;
  final List<Widget> actions, details;
  final String? label;
  final Widget? leading, illustration;
  final VoidCallback? onBackBlocked;

  // The lock starts at y = 220 on the 874-point 459:4743 frame, whose
  // top and bottom safe areas are 62 and 34 points.
  static const double _lockTopInset = 220 - 62;
  static const double _referenceHeightBelowLockTop = 874 - 34 - 220;

  @override
  Widget build(BuildContext context) {
    final illustrated = illustration != null;
    final alignment = illustrated ? TextAlign.center : TextAlign.start;
    const gutter = VistaSpace.gutter;
    return PopScope(
      canPop: onBackBlocked == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onBackBlocked?.call();
      },
      child: Scaffold(
        backgroundColor: VistaColors.background,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, size) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(gutter, 0, gutter, gutter),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: math.max(0, size.maxHeight - gutter),
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (illustration case final art?) ...[
                        // Short views give the actions space before adding
                        // the full gap above the lock.
                        SizedBox(
                          height:
                              (size.maxHeight - _referenceHeightBelowLockTop)
                                  .clamp(gutter, _lockTopInset),
                        ),
                        Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: size.maxHeight * .22,
                            ),
                            child: art,
                          ),
                        ),
                        const SizedBox(height: VistaSpace.sectionLg),
                      ] else if (leading case final action?) ...[
                        Row(children: [action]),
                        const SizedBox(height: VistaSpace.gutter),
                      ] else
                        SizedBox(height: label == null ? 52 : 22),
                      if (label case final text?) ...[
                        Text(
                          text,
                          style: VistaType.monoLabel.copyWith(
                            fontWeight: FontWeight.w500,
                            letterSpacing: .84,
                          ),
                        ),
                        const SizedBox(height: VistaSpace.gutter),
                      ],
                      Semantics(
                        header: true,
                        child: Text(
                          title,
                          style: VistaType.titleCalm,
                          textAlign: alignment,
                        ),
                      ),
                      const SizedBox(height: VistaSpace.xs),
                      Text(
                        description,
                        style: VistaType.bodyMedium.copyWith(
                          color: VistaColors.textSecondary,
                          height: illustrated ? 1.2 : 18 / 13,
                        ),
                        textAlign: alignment,
                      ),
                      if (details.isNotEmpty) ...[
                        const SizedBox(height: VistaSpace.gutter),
                        ...details,
                      ],
                      const Spacer(),
                      const SizedBox(height: VistaSpace.section),
                      ...actions,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
