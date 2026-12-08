import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/cupertino.dart' show CupertinoPageRoute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../design_system/design_system.dart';
import 'funding_widgets.dart';

/// A Solana wallet address: base58, 32 to 44 characters.
final solanaAddress = RegExp(r'^[1-9A-HJ-NP-Za-km-z]{32,44}$');

/// The address in a scanned QR code, or null if it holds none.
///
/// Exchanges and wallets show either the bare address or a Solana Pay link
/// (`solana:<address>?amount=…&spl-token=…`); only the address is kept, and
/// any amount in the link is ignored, since you choose that on the next
/// screen. A Solana Pay transaction request (`solana:https://…`) is not an
/// address.
String? addressFromQr(String raw) {
  var s = raw.trim();
  if (s.toLowerCase().startsWith('solana:')) s = s.substring(7);
  final q = s.indexOf('?');
  if (q >= 0) s = s.substring(0, q);
  try {
    s = Uri.decodeComponent(s).trim();
  } on ArgumentError {
    return null;
  } on FormatException {
    return null;
  }
  return solanaAddress.hasMatch(s) ? s : null;
}

/// Why the camera isn't showing.
enum ScanProblem {
  /// The person said no to the camera, now or before.
  denied,

  /// No camera here (a simulator, or a phone without one).
  unavailable,
}

/// The camera feed: calls [onCode] with each QR code it reads and
/// [onProblem] if it can't start. Tests stand in a still for it.
typedef ScanCamera = Widget Function(
  BuildContext context,
  ValueChanged<String> onCode,
  ValueChanged<ScanProblem> onProblem,
);

/// B2a · Scan a QR code to fill in a withdrawal address. Pops with the
/// address it read, or null if closed.
class ScanAddressScreen extends StatefulWidget {
  const ScanAddressScreen({super.key, this.camera, this.problem});

  final ScanCamera? camera;

  /// Opens on this problem instead of the camera (tests, previews).
  final ScanProblem? problem;

  static Route<String> route() => CupertinoPageRoute<String>(
    fullscreenDialog: true,
    builder: (_) => const ScanAddressScreen(),
  );

  /// The side of the square the code is framed in.
  static const window = 248.0;

  @override
  State<ScanAddressScreen> createState() => _ScanAddressScreenState();
}

class _ScanAddressScreenState extends State<ScanAddressScreen> {
  MobileScannerController? _controller;
  late ScanProblem? _problem = widget.problem;
  Timer? _clearWrong;
  bool _wrong = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    if (widget.camera == null && widget.problem == null) {
      _controller = MobileScannerController(
        formats: const [BarcodeFormat.qrCode],
        detectionSpeed: DetectionSpeed.noDuplicates,
      );
    }
  }

  @override
  void dispose() {
    _clearWrong?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  void _onCode(String raw) {
    if (_done) return;
    final address = addressFromQr(raw);
    if (address == null) {
      // Keep scanning; say why this one didn't count.
      if (!_wrong) HapticFeedback.lightImpact();
      _clearWrong?.cancel();
      setState(() => _wrong = true);
      _clearWrong = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _wrong = false);
      });
      return;
    }
    _done = true;
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(address);
  }

  void _onProblem(ScanProblem p) {
    if (_problem == p) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _problem = p);
    });
  }

  Widget _camera(BuildContext context) {
    if (widget.camera case final camera?) {
      return camera(context, _onCode, _onProblem);
    }
    return MobileScanner(
      controller: _controller,
      onDetect: (capture) {
        for (final b in capture.barcodes) {
          if (b.rawValue case final raw?) return _onCode(raw);
        }
      },
      errorBuilder: (context, error) {
        _onProblem(
          error.errorCode == MobileScannerErrorCode.permissionDenied
              ? ScanProblem.denied
              : ScanProblem.unavailable,
        );
        return const ColoredBox(color: Colors.black);
      },
      placeholderBuilder: (_) => const ColoredBox(color: Colors.black),
    );
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (problem == null) ...[_camera(context), const _Viewfinder()],
            SafeArea(
              child: Column(
                children: [
                  _TopBar(onClose: () => Navigator.of(context).maybePop()),
                  if (problem == null)
                    Expanded(
                      child: _ScanControls(
                        wrong: _wrong,
                        controller: _controller,
                        safeTop: MediaQuery.paddingOf(context).top,
                      ),
                    )
                  else
                    Expanded(child: _ProblemView(problem)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
    child: SizedBox(
      height: VistaSize.tapTarget,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Text(
            'Scan address',
            style: VistaType.sectionDense,
            textAlign: TextAlign.center,
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Semantics(
              button: true,
              child: VistaPressable(
                onTap: onClose,
                child: SizedBox(
                  height: VistaSize.tapTarget,
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      'Close',
                      style: VistaType.tab.copyWith(
                        fontWeight: FontWeight.w500,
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
  );
}

/// The four open corners of the approved scanner frame (637:5436).
Rect _viewfinderRect(Size size) {
  final side = ScanAddressScreen.window.clamp(
    0.0,
    (size.shortestSide - 64).clamp(0.0, double.infinity),
  );
  return Rect.fromCenter(
    center: Offset(size.width / 2, size.height * .43),
    width: side,
    height: side,
  );
}

class _Viewfinder extends StatelessWidget {
  const _Viewfinder();

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: CustomPaint(painter: _ViewfinderPainter()));
}

class _ViewfinderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = _viewfinderRect(size);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        Path()..addRect(rect),
      ),
      Paint()..color = const Color(0x99000000),
    );
    final pen = Paint()
      ..color = VistaColors.paper
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.square;
    const run = 28.0;
    for (final (x, y, dx, dy) in [
      (rect.left, rect.top, 1, 1),
      (rect.right, rect.top, -1, 1),
      (rect.left, rect.bottom, 1, -1),
      (rect.right, rect.bottom, -1, -1),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(x + dx * run, y)
          ..lineTo(x, y)
          ..lineTo(x, y + dy * run),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(_ViewfinderPainter oldDelegate) => false;
}

class _ScanControls extends StatelessWidget {
  const _ScanControls({
    required this.wrong,
    required this.controller,
    required this.safeTop,
  });

  final bool wrong;
  final MobileScannerController? controller;
  final double safeTop;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final target = _viewfinderRect(screen);
    final top = safeTop + VistaSize.tapTarget;
    final torch = controller;
    return LayoutBuilder(
      builder: (context, box) => Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: (target.bottom + 32 - top).clamp(
              0,
              (box.maxHeight - 114).clamp(0, double.infinity),
            ),
            left: VistaSpace.gutter,
            right: VistaSpace.gutter,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    AnimatedOpacity(
                      opacity: wrong ? 0 : 1,
                      duration: VistaMotion.state,
                      child: Text(
                        'Point at the QR code on your exchange’s or wallet’s '
                        'Solana deposit page',
                        textAlign: TextAlign.center,
                        style: VistaType.rowMedium.copyWith(
                          color: VistaColors.paper,
                        ),
                      ),
                    ),
                    AnimatedOpacity(
                      opacity: wrong ? 1 : 0,
                      duration: VistaMotion.state,
                      child: Text(
                        'That code isn’t a Solana address',
                        textAlign: TextAlign.center,
                        style: VistaType.rowMedium.copyWith(
                          color: VistaColors.paper,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (torch != null)
            Positioned(
              left: VistaSpace.gutter,
              right: VistaSpace.gutter,
              bottom: 16,
              child: Center(
                child: ValueListenableBuilder<MobileScannerState>(
                  valueListenable: torch,
                  builder: (context, state, _) {
                    if (state.torchState == TorchState.unavailable) {
                      return const SizedBox.shrink();
                    }
                    return SizedBox(
                      width: 250,
                      child: VistaPillButton(
                        label: state.torchState == TorchState.on
                            ? 'Turn off the light'
                            : 'Turn on the light',
                        onPressed: torch.toggleTorch,
                      ),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// No camera: say why, and how to carry on.
class _ProblemView extends StatelessWidget {
  const _ProblemView(this.problem);

  final ScanProblem problem;

  @override
  Widget build(BuildContext context) {
    final denied = problem == ScanProblem.denied;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(
        horizontal: VistaSpace.gutter,
        vertical: VistaSpace.xxl,
      ),
      child: Column(
        children: [
          const SizedBox(height: VistaSpace.xxl),
          FundingStatusIcon(
            denied ? Icons.no_photography_rounded : Icons.videocam_off_rounded,
            color: VistaColors.textSecondary,
          ),
          const SizedBox(height: VistaSpace.xl),
          Text(
            denied ? 'Vista can’t use the camera' : 'No camera here',
            textAlign: TextAlign.center,
            style: VistaType.title.copyWith(color: VistaColors.textPrimary),
          ),
          const SizedBox(height: VistaSpace.sm),
          Text(
            denied
                ? 'Allow camera access in Settings to scan a QR code, or go '
                      'back and paste the address.'
                : 'Go back and paste the address instead.',
            textAlign: TextAlign.center,
            style: VistaType.bodyMedium.copyWith(
              color: VistaColors.textSecondary,
            ),
          ),
          const SizedBox(height: VistaSpace.xxl),
          if (denied && !Platform.isAndroid)
            VistaPrimaryButton(
              label: 'Open Settings',
              action: true,
              onPressed: () => launchUrl(Uri.parse('app-settings:')),
            ),
          const SizedBox(height: VistaSpace.md),
          VistaPrimaryButton(
            label: 'Back to paste',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
  }
}
