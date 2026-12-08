import 'package:flutter/material.dart';

import '../../design_system/design_system.dart';
import '../calls/call_card.dart';
import 'moderation.dart';

/// Settings › Blocked accounts: everyone you've blocked, each with Unblock
/// (Terms §9).
class BlockedAccountsScreen extends StatelessWidget {
  const BlockedAccountsScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const BlockedAccountsScreen());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ValueListenableBuilder(
          valueListenable: Moderation.blocked,
          builder: (context, blocked, _) {
            final handles = blocked.toList()..sort();
            return Column(
              children: [
                VistaTitleBar(
                  title: 'Blocked accounts',
                  onBack: () => Navigator.of(context).maybePop(),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    children: [
                      if (handles.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            "You haven't blocked anyone. Block someone from the "
                            '••• on their profile or one of their posts.',
                            style: VistaType.secondary,
                          ),
                        ),
                      for (final h in handles)
                        Padding(
                          key: ValueKey(h),
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            children: [
                              PersonInitial(h, size: 32),
                              const SizedBox(width: VistaSpace.lg),
                              Expanded(
                                child: Text(
                                  h,
                                  style: VistaType.bodyDense,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              SizedBox(
                                width: 110,
                                child: VistaPillButton(
                                  label: 'Unblock',
                                  onPressed: () => Moderation.unblock(h),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
