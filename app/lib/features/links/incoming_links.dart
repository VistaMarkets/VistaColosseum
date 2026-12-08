import 'package:flutter/widgets.dart';

import '../../core/links/link_target.dart';
import 'link_router.dart';

/// A Vista link the phone hands the app (`https://vistamarkets.xyz/a/sol`,
/// `/u/…`, `/m/…`): opened on the app's navigator, the same way a tapped
/// push is ([LinkRouter.open]).
///
/// Only Vista's own links are taken. Anything else, the sign-in redirect
/// above all (#33), is left to whoever handles it. The platform still has
/// to deliver these: deep linking is off in Info.plist and the Android
/// manifest until the domain hosts its association files and the app has
/// the Associated Domains capability (owner, 2026-11-30).
class IncomingLinks with WidgetsBindingObserver {
  IncomingLinks._(this._navigator);

  final GlobalKey<NavigatorState> _navigator;
  static IncomingLinks? _instance;

  /// Starts listening; a second call does nothing.
  static void start(GlobalKey<NavigatorState> navigator) {
    if (_instance != null) return;
    _instance = IncomingLinks._(navigator);
    WidgetsBinding.instance.addObserver(_instance!);
  }

  /// Whether [uri] was one of Vista's links (and so was opened).
  @visibleForTesting
  static bool handle(GlobalKey<NavigatorState> navigator, Uri uri) {
    final target = LinkTarget.fromUri(uri);
    final nav = navigator.currentState;
    if (target == null || nav == null) return false;
    LinkRouter.open(nav, target);
    return true;
  }

  @override
  Future<bool> didPushRouteInformation(
    RouteInformation routeInformation,
  ) async => handle(_navigator, routeInformation.uri);
}
