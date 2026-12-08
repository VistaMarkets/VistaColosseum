import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_activity.dart';
import '../../design_system/design_system.dart';

/// What this phone unlocks with, for the Settings row's name.
enum Biometric {
  faceId('Face ID'),
  fingerprint('Fingerprint'),

  /// A passcode only, or nothing set up.
  none('Face ID');

  const Biometric(this.label);
  final String label;
}

/// The phone's own Face ID / fingerprint check, behind one seam so tests
/// can play it.
abstract interface class BiometricPort {
  /// What the phone can check with now; [Biometric.none] if nothing.
  Future<Biometric> available();

  /// Asks the phone, saying [reason]; true if the person passed. The
  /// phone's passcode stands in if Face ID fails.
  Future<bool> authenticate(String reason);
}

/// The real check: `local_auth` (Face ID or Touch ID on iPhone, the
/// system's fingerprint or face prompt on Android).
class LocalAuthPort implements BiometricPort {
  LocalAuthPort();

  final _auth = LocalAuthentication();

  @override
  Future<Biometric> available() async {
    try {
      if (!await _auth.isDeviceSupported()) return Biometric.none;
      final kinds = await _auth.getAvailableBiometrics();
      if (kinds.contains(BiometricType.face)) return Biometric.faceId;
      if (kinds.isNotEmpty) return Biometric.fingerprint;
      return Biometric.none;
    } catch (e) {
      debugPrint('AppLock: $e');
      return Biometric.none;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
    } catch (e) {
      debugPrint('AppLock: $e');
      return false;
    }
  }
}

/// No check on this build (the web, tests that don't set one).
class NoBiometricPort implements BiometricPort {
  const NoBiometricPort();

  @override
  Future<Biometric> available() async => Biometric.none;
  @override
  Future<bool> authenticate(String reason) async => false;
}

/// Face ID to open Vista: once it's on, the app opens locked and locks
/// again whenever it leaves the screen, and only the person's Face ID (or
/// fingerprint, or the phone's passcode) opens it. The choice is kept on
/// the phone.
abstract final class AppLock {
  static BiometricPort _port = const NoBiometricPort();

  /// Face ID is on for this app.
  static final enabled = ValueNotifier<bool>(false);

  /// The app is covered until the person unlocks it.
  static final locked = ValueNotifier<bool>(false);

  /// What this phone offers, for Settings.
  static final biometric = ValueNotifier<Biometric>(Biometric.none);

  static const _key = 'app_lock.face_id';
  static VoidCallback? _activity;

  /// Reads the saved choice and starts following the app on and off
  /// screen. Locks at once if it's on, so nothing shows before unlocking.
  static Future<void> start({BiometricPort? port}) async {
    stop();
    _port = port ?? LocalAuthPort();
    biometric.value = await _port.available();
    final prefs = await SharedPreferences.getInstance();
    enabled.value = prefs.getBool(_key) ?? false;
    // Face ID taken away in the phone's Settings: don't lock them out.
    if (biometric.value == Biometric.none) enabled.value = false;
    locked.value = enabled.value;
    _activity = () {
      if (!AppActivity.foreground.value && enabled.value) locked.value = true;
    };
    AppActivity.foreground.addListener(_activity!);
  }

  static void stop() {
    if (_activity case final a?) AppActivity.foreground.removeListener(a);
    _activity = null;
    _port = const NoBiometricPort();
    enabled.value = false;
    locked.value = false;
    biometric.value = Biometric.none;
  }

  /// Unlocks if the person passes the check.
  static Future<bool> unlock() async {
    final ok = await _port.authenticate('Unlock Vista');
    if (ok) locked.value = false;
    return ok;
  }

  /// Turns Face ID on (after the person passes it once, so it's known to
  /// work) or off. Returns whether it is now on.
  static Future<bool> setEnabled(bool on) async {
    if (on) {
      if (biometric.value == Biometric.none) return false;
      if (!await _port.authenticate('Turn on ${biometric.value.label}')) {
        return enabled.value;
      }
    }
    enabled.value = on;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, on);
    return on;
  }
}

/// Covers the app while it's locked: the Vista mark and Unlock. Asks for
/// Face ID as soon as it shows.
class AppLockGate extends StatelessWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: AppLock.locked,
      builder: (context, locked, _) => Stack(
        children: [
          // Hidden from screen readers and taps while locked.
          ExcludeSemantics(
            excluding: locked,
            child: AbsorbPointer(absorbing: locked, child: child),
          ),
          if (locked) const Positioned.fill(child: _LockScreen()),
        ],
      ),
    );
  }
}

class _LockScreen extends StatefulWidget {
  const _LockScreen();

  @override
  State<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<_LockScreen> {
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    // Only once the app is on screen: the phone won't prompt from behind.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (AppActivity.foreground.value) _unlock();
    });
    AppActivity.foreground.addListener(_returned);
  }

  @override
  void dispose() {
    AppActivity.foreground.removeListener(_returned);
    super.dispose();
  }

  void _returned() {
    if (AppActivity.foreground.value && mounted) _unlock();
  }

  Future<void> _unlock() async {
    if (_asking) return;
    setState(() => _asking = true);
    await AppLock.unlock();
    if (mounted) setState(() => _asking = false);
  }

  @override
  Widget build(BuildContext context) {
    final label = AppLock.biometric.value.label;
    return Material(
      color: VistaColors.background,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
          child: Column(
            children: [
              const Spacer(flex: 3),
              const VistaIcon(VistaAssets.shareLogo, size: 48, height: 42),
              const SizedBox(height: VistaSpace.section),
              Text('Vista is locked', style: VistaType.title),
              const SizedBox(height: VistaSpace.sm),
              Text(
                'Use $label to open it.',
                style: VistaType.bodyRegular.copyWith(
                  color: VistaColors.textMuted,
                ),
              ),
              const Spacer(flex: 4),
              VistaPrimaryButton(
                label: 'Unlock with $label',
                enabled: !_asking,
                onPressed: _unlock,
              ),
              const SizedBox(height: VistaSpace.section),
            ],
          ),
        ),
      ),
    );
  }
}
