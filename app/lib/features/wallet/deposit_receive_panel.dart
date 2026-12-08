import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design_system/design_system.dart';
import '../funding/funding_widgets.dart';
import '../share/system_share.dart';
import 'address_qr.dart';

/// The approved Deposit crypto frame (429:4377). The live wallet runs its
/// receive check before handing us the address; copying and sharing always
/// use the exact string encoded in the QR.
class DepositReceivePanel extends StatelessWidget {
  const DepositReceivePanel({
    super.key,
    required this.address,
    required this.warning,
  });

  final String address;
  final String warning;

  Future<void> _copy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    var message =
        'Address copied. Check the first and last characters where you paste it.';
    try {
      await Clipboard.setData(ClipboardData(text: address));
    } on Exception {
      message = "Couldn't copy the address";
    }
    if (!messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: VistaColors.surface,
            borderRadius: BorderRadius.circular(VistaRadius.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: Color(0xFF8D42E9),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text('Solana network', style: VistaType.body),
            ],
          ),
        ),
      ),
      const SizedBox(height: 14),
      Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: AddressQr(address, size: 208, background: VistaColors.paper),
        ),
      ),
      const SizedBox(height: 24),
      Text(
        'YOUR WALLET ADDRESS',
        textAlign: TextAlign.center,
        style: VistaType.monoLabel.copyWith(fontSize: VistaType.minSize),
      ),
      const SizedBox(height: 6),
      Text(address, textAlign: TextAlign.center, style: VistaType.monoValue),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: VistaPillButton(
              label: 'Copy address',
              onPressed: () => _copy(context),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: VistaPillButton(
              label: 'Share',
              onPressed: () => SystemShare.share(context, text: address),
            ),
          ),
        ],
      ),
      const SizedBox(height: 24),
      FundingCallout(
        title: 'Send only USDC or SOL on Solana',
        body: warning,
        tone: CalloutTone.warning,
      ),
    ],
  );
}
