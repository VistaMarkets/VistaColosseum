import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../api/gateway_client.dart';
import '../../design_system/design_system.dart';
import '../account/account_session.dart';
import '../portfolio/portfolio_mock.dart';
import '../settings/settings_mock.dart';

/// Your profile's editable parts: a banner, a display name and a bio, held
/// in memory for the screens to read. In live mode the bio is the account's
/// and Save sends it; the banner and display name have no backend field yet
/// and stay on the device.
abstract final class ProfileEdits {
  static final name = ValueNotifier<String>('');
  static final bio = ValueNotifier<String>(SettingsMock.bio);

  /// The banner photo you picked (a file on the device); null for the
  /// default artwork.
  static final banner = ValueNotifier<String?>(null);

  /// The profile photo you picked (a file on the device); null for your
  /// initial.
  static final photo = ValueNotifier<String?>(null);

  /// A picture for your market other than your profile photo (a file on
  /// the device); null to use your profile photo.
  static final marketPhoto = ValueNotifier<String?>(null);

  static void reset() {
    name.value = '';
    bio.value = SettingsMock.bio;
    banner.value = null;
    photo.value = null;
    marketPhoto.value = null;
  }

  static const _wallpapers = [
    'assets/figma/profile_wallpaper_orion.jpg',
    'assets/figma/profile_wallpaper_nova.jpg',
    'assets/figma/people_spotlight_art.png',
  ];

  /// The artwork a profile shows until its owner picks a banner, steady
  /// per handle.
  static String wallpaperFor(String handle) =>
      _wallpapers[handle.codeUnits.fold<int>(0, (a, c) => a + c) %
          _wallpapers.length];
}

/// Your face at [size]: the photo you picked in Edit profile, live, or
/// [fallback] until you pick one.
class OwnAvatar extends StatelessWidget {
  const OwnAvatar({super.key, required this.size, required this.fallback});

  final double size;
  final Widget fallback;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: ProfileEdits.photo,
    builder: (context, file, _) => file == null
        ? fallback
        : ClipOval(
            child: Image.file(
              File(file),
              width: size,
              height: size,
              fit: BoxFit.cover,
            ),
          ),
  );
}

/// A banner: your photo when [file] is set, else the [asset] artwork.
Widget bannerImage({String? file, required String asset}) => file != null
    ? Image.file(File(file), fit: BoxFit.cover)
    : Image.asset(asset, fit: BoxFit.cover);

/// Edit profile (Figma done 248:4056), reached from Settings and your profile.
/// The handle is fixed. Save keeps the changes and goes back; Cancel drops them.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  static const nameLength = 30;

  /// The backend caps bios at 60 characters.
  static const bioLength = 60;

  static Route<bool> route() =>
      MaterialPageRoute(builder: (_) => const EditProfileScreen());

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final _name = TextEditingController(text: ProfileEdits.name.value);
  late final _bio = TextEditingController(text: ProfileEdits.bio.value);

  /// The banner as edited here; saved with Save.
  late String? _banner = ProfileEdits.banner.value;

  /// The profile photo as edited here; saved with Save.
  late String? _photo = ProfileEdits.photo.value;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
    _bio.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  /// True while a live save is in flight; Save is disabled meanwhile.
  bool _saving = false;

  bool get _changed =>
      !_saving &&
      (_name.text.trim() != ProfileEdits.name.value ||
          _bio.text.trim() != ProfileEdits.bio.value ||
          _banner != ProfileEdits.banner.value ||
          _photo != ProfileEdits.photo.value);

  /// Picks a banner from your photos; cancelling keeps the current one.
  Future<void> _pickBanner() =>
      _pick('a banner', maxWidth: 1600, onPicked: (path) => _banner = path);

  /// Picks a profile photo from your photos, the same way.
  Future<void> _pickPhoto() =>
      _pick('a photo', maxWidth: 800, onPicked: (path) => _photo = path);

  Future<void> _pick(
    String what, {
    required double maxWidth,
    required void Function(String path) onPicked,
  }) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: maxWidth,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      setState(() => onPicked(picked.path));
    } on PlatformException {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Allow photo access in Settings to add $what'),
          ),
        );
    }
  }

  Future<void> _save() async {
    if (!_changed) return;
    HapticFeedback.lightImpact();
    final bio = _bio.text.trim();
    // Live mode sends the bio first; on failure the text stays here to
    // retry and nothing local changes.
    if (AccountSession.live && bio != ProfileEdits.bio.value) {
      setState(() => _saving = true);
      try {
        await AccountSession.saveBio(bio);
      } on GatewayException catch (e) {
        if (!mounted) return;
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('Could not save: ${e.detail ?? e.error}')),
          );
        return;
      }
    }
    ProfileEdits.name.value = _name.text.trim();
    ProfileEdits.bio.value = bio;
    ProfileEdits.banner.value = _banner;
    ProfileEdits.photo.value = _photo;
    if (mounted) Navigator.of(context).pop(true);
  }

  static const _bannerHeight = 123.0;
  static const _avatarSize = 88.0;
  static const _fieldRadius = 22.0;

  @override
  Widget build(BuildContext context) {
    final handle = AccountSession.live
        ? AccountSession.account.value?.handleDisplay ??
              AccountSession.account.value?.handle
        : PortfolioMock.handle;
    final label = VistaType.capsLabel.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: 0,
    );
    final input = VistaType.bodyCalm.copyWith(height: 1.2, letterSpacing: 0);
    final quiet = VistaType.bodyRegular.copyWith(letterSpacing: 0);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _header(context),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  VistaSpace.gutter,
                  14,
                  VistaSpace.gutter,
                  VistaSpace.section,
                ),
                children: [
                  Text('BANNER', style: label),
                  const SizedBox(height: 2),
                  _bannerPicker(handle),
                  if (_banner != null)
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: _textAction(
                        'Remove banner',
                        quiet,
                        () => setState(() => _banner = null),
                      ),
                    ),
                  const SizedBox(height: 23),
                  _photoPicker(handle),
                  const SizedBox(height: 23),
                  Text('NAME', style: label),
                  const SizedBox(height: 4),
                  TextField(
                    controller: _name,
                    maxLength: EditProfileScreen.nameLength,
                    maxLengthEnforcement: MaxLengthEnforcement.enforced,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.words,
                    style: input,
                    cursorColor: VistaColors.accent,
                    decoration: _decoration('Shown above your handle'),
                  ),
                  _count(_name, EditProfileScreen.nameLength, quiet),
                  const SizedBox(height: 8),
                  Text('HANDLE', style: label),
                  const SizedBox(height: 4),
                  Container(
                    constraints: const BoxConstraints(minHeight: 42),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: VistaColors.surface,
                      borderRadius: BorderRadius.circular(VistaRadius.pill),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            handle ?? '—',
                            style: input.copyWith(color: VistaColors.textMuted),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const VistaIcon(VistaAssets.editProfileLock, size: 12),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Your handle is how people find your calls and market, so '
                    'it stays the same.',
                    style: quiet,
                  ),
                  const SizedBox(height: 16),
                  Text('BIO', style: label),
                  const SizedBox(height: 4),
                  TextField(
                    controller: _bio,
                    minLines: 2,
                    maxLines: 3,
                    maxLength: EditProfileScreen.bioLength,
                    maxLengthEnforcement: MaxLengthEnforcement.enforced,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.done,
                    textCapitalization: TextCapitalization.sentences,
                    style: input,
                    cursorColor: VistaColors.accent,
                    decoration: _decoration(
                      'What you trade and how',
                      bio: true,
                    ),
                  ),
                  _count(_bio, EditProfileScreen.bioLength, quiet),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: VistaSpace.gutter),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 50),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 76),
            child: Text(
              'Edit profile',
              textAlign: TextAlign.center,
              style: VistaType.sectionDense,
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _textAction(
              'Cancel',
              VistaType.bodyCalm.copyWith(color: VistaColors.textMuted),
              () => Navigator.of(context).maybePop(),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Semantics(
              button: true,
              enabled: _changed,
              label: 'Save',
              excludeSemantics: true,
              child: VistaPressable(
                feel: VistaFeel.action,
                onTap: _changed ? _save : null,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: VistaSize.tapTarget,
                  ),
                  child: Center(
                    widthFactor: 1,
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 62,
                        minHeight: 32,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _changed
                            ? VistaColors.action
                            : VistaColors.surfaceRaised,
                        borderRadius: BorderRadius.circular(VistaRadius.pill),
                      ),
                      child: Text(
                        'Save',
                        textAlign: TextAlign.center,
                        style: VistaType.sectionDense.copyWith(
                          color: _changed
                              ? VistaColors.onAction
                              : VistaColors.textMuted,
                        ),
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

  Widget _bannerPicker(String? handle) {
    final action = _banner == null ? 'Add banner' : 'Change banner';
    return Semantics(
      button: true,
      label: action,
      excludeSemantics: true,
      child: VistaPressable(
        scale: 0.98,
        onTap: _pickBanner,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: _bannerHeight,
            child: Stack(
              fit: StackFit.expand,
              children: [
                bannerImage(
                  file: _banner,
                  asset: ProfileEdits.wallpaperFor(handle ?? ''),
                ),
                Center(
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 28),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: VistaColors.background,
                      borderRadius: BorderRadius.circular(VistaRadius.pill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const VistaIcon(VistaAssets.editProfileImage, size: 16),
                        const SizedBox(width: 6),
                        Text(
                          action,
                          style: VistaType.bodyDense.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _photoPicker(String? handle) {
    final name = _name.text.trim();
    final initial = (name.isEmpty ? handle ?? '' : name).characters.firstOrNull;
    return Column(
      children: [
        Semantics(
          button: true,
          label: _photo == null ? 'Add photo' : 'Change photo',
          excludeSemantics: true,
          child: VistaPressable(
            scale: 0.96,
            onTap: _pickPhoto,
            child: SizedBox.square(
              dimension: _avatarSize,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ClipOval(
                      child: _photo != null
                          ? Image.file(File(_photo!), fit: BoxFit.cover)
                          : ColoredBox(
                              color: VistaColors.surfaceRaised,
                              child: Center(
                                child: Text(
                                  initial?.toUpperCase() ?? '?',
                                  style: VistaType.sectionCalm,
                                ),
                              ),
                            ),
                    ),
                  ),
                  Positioned(
                    right: 7,
                    bottom: 3,
                    child: Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: VistaColors.background,
                        shape: BoxShape.circle,
                      ),
                      child: const VistaIcon(
                        VistaAssets.editProfileCamera,
                        size: 17,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        _textAction(
          _photo == null ? 'Add photo' : 'Remove photo',
          VistaType.bodyDense.copyWith(
            color: _photo == null
                ? VistaColors.textPrimary
                : VistaColors.textMuted,
          ),
          _photo == null ? _pickPhoto : () => setState(() => _photo = null),
          exposeSemantics: _photo != null,
        ),
      ],
    );
  }

  Widget _textAction(
    String text,
    TextStyle style,
    VoidCallback action, {
    bool exposeSemantics = true,
  }) => Semantics(
    button: exposeSemantics,
    excludeSemantics: !exposeSemantics,
    child: VistaPressable(
      onTap: action,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: VistaSize.tapTarget,
          minWidth: VistaSize.tapTarget,
        ),
        child: Center(widthFactor: 1, child: Text(text, style: style)),
      ),
    ),
  );

  InputDecoration _decoration(String hint, {bool bio = false}) =>
      InputDecoration(
        isDense: true,
        counterText: '',
        hintText: hint,
        hintStyle: VistaType.bodyCalm.copyWith(
          color: VistaColors.textPlaceholder,
        ),
        filled: true,
        fillColor: VistaColors.surface,
        contentPadding: EdgeInsets.symmetric(
          horizontal: 20,
          vertical: bio ? 13 : 11,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(
            bio ? _fieldRadius : VistaRadius.pill,
          ),
          borderSide: BorderSide.none,
        ),
      );

  Widget _count(TextEditingController controller, int max, TextStyle style) =>
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Text(
            '${controller.text.characters.length}/$max',
            style: style,
          ),
        ),
      );
}
