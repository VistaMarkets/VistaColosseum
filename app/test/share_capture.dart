import 'package:flutter_test/flutter_test.dart';
import 'package:vista_colosseum/features/share/system_share.dart';

/// What the app hands the phone's share sheet during a test, in order.
List<SharePayload> captureShares() {
  final shared = <SharePayload>[];
  SystemShare.debugOverride = (p) async => shared.add(p);
  addTearDown(() => SystemShare.debugOverride = null);
  return shared;
}
