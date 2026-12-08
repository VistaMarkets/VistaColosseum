import 'package:flutter/widgets.dart';

/// Whether the app is on screen. Off screen, nothing should poll the
/// Gateway or tick prices: no one is looking, and it costs battery, data
/// and server load. Pollers pause when [foreground] goes false and refresh
/// and resume when it comes back.
abstract final class AppActivity {
  /// True while the app is visible: resumed, or inactive (a call banner,
  /// Control Center pulled down) where it's still on screen.
  static final foreground = ValueNotifier<bool>(true);

  static AppLifecycleListener? _listener;

  /// Starts following the app's lifecycle. Call once, after the binding is
  /// ready.
  static void watch() {
    _listener ??= AppLifecycleListener(
      onStateChange: (state) => foreground.value = switch (state) {
        AppLifecycleState.resumed || AppLifecycleState.inactive => true,
        AppLifecycleState.hidden ||
        AppLifecycleState.paused ||
        AppLifecycleState.detached => false,
      },
    );
  }

  /// Calls [pause] each time the app leaves the screen and [resume] each
  /// time it comes back.
  static void onChange({
    required VoidCallback pause,
    required VoidCallback resume,
  }) {
    foreground.addListener(() => foreground.value ? resume() : pause());
  }
}
