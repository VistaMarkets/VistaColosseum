import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../api/repositories.dart';
import 'explore_repository.dart';

/// Live mode's Explore rails (`API_STAGED=explore`): `GET /v1/explore`,
/// re-read every [interval]. Explore's Movers and Most called chips
/// ([ExploreMarkets]) order by them.
abstract final class LiveExplore {
  /// The last rails; null in the demo and until the first read.
  static final rails = ValueNotifier<ExploreRails?>(null);

  static Timer? _timer;

  static bool get live => Repositories.exploreLive;

  static void start({Duration interval = const Duration(minutes: 1)}) {
    if (!live) return;
    unawaited(refresh());
    _timer ??= Timer.periodic(interval, (_) => refresh());
  }

  /// One read. A failure keeps the last rails.
  static Future<void> refresh() async {
    try {
      rails.value = await Repositories.explore.rails();
    } catch (e) {
      debugPrint('LiveExplore: $e');
    }
  }

  /// Stops polling while the app is off screen (AppActivity); [start]
  /// refreshes and resumes. Keeps what's loaded.
  static void pause() {
    _timer?.cancel();
    _timer = null;
  }

  @visibleForTesting
  static void reset() {
    _timer?.cancel();
    _timer = null;
    rails.value = null;
  }
}
