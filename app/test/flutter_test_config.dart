import 'dart:async';

import 'package:vista_colosseum/design_system/design_system.dart';

/// Runs before every test file. The ASCII scenes loop forever, which never
/// lets `pumpAndSettle` finish, so tests see their first frame, still, as a
/// phone with reduced motion does. `ascii_scene_test.dart` turns the loop
/// back on to test it.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  VistaAsciiScene.animate = false;
  await testMain();
}
