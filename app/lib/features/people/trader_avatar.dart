import 'package:flutter/widgets.dart';

import '../../design_system/design_system.dart';
import '../markets/markets_mock.dart';
import 'trader_roster.dart';

/// A trader's picture: their photo, or their initial on their colour.
class TraderAvatar extends StatelessWidget {
  const TraderAvatar({super.key, required this.handle, required this.size});

  final String handle;
  final double size;

  @override
  Widget build(BuildContext context) {
    final photo = TraderRoster.of(handle)?.avatar;
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: photo != null
            ? Image.asset(photo, fit: BoxFit.cover)
            : ColoredBox(
                color: Color(
                  MarketsMock.traderCards[handle]?.avatar ??
                      VistaColors.surfaceRaised.toARGB32(),
                ),
                child: Center(
                  child: Text(
                    handle[0].toUpperCase(),
                    style: VistaType.body.copyWith(fontSize: size * 0.4),
                  ),
                ),
              ),
      ),
    );
  }
}
