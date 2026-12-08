import 'package:flutter/widgets.dart';
import 'package:qr/qr.dart';

import '../../design_system/design_system.dart';

/// The address as a QR code: the plain address string, dark modules inside
/// a four-module white quiet zone, the margin wallet scanners expect.
class AddressQr extends StatelessWidget {
  const AddressQr(
    this.data, {
    super.key,
    this.size = 200,
    this.background = const Color(0xFFFFFFFF),
  });

  final String data;

  final double size;
  final Color background;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Deposit address QR code',
    image: true,
    excludeSemantics: true,
    child: ColoredBox(
      color: background,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _QrPainter(data)),
      ),
    ),
  );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.data)
    : _image = QrImage(QrCode(payload: QrPayload.fromString(data)));

  final String data;
  final QrImage _image;

  /// The light margin around the code, in modules: ISO/IEC 18004 asks for
  /// 4, and the page behind is dark, so the painter keeps its own.
  static const _quietModules = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final n = _image.moduleCount;
    final m = size.width / (n + 2 * _quietModules);
    final q = _quietModules * m;
    // Hard edges: anti-aliased modules at a fractional pitch leave light
    // seams between dark neighbours.
    final dark = Paint()
      ..color = VistaColors.ink
      ..isAntiAlias = false;
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        if (_image.isDark(r, c)) {
          canvas.drawRect(Rect.fromLTWH(q + c * m, q + r * m, m, m), dark);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.data != data;
}
