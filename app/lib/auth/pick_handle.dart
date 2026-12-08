import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/gateway_client.dart';
import '../design_system/design_system.dart';
import '../features/account/account_session.dart';
import 'auth_session.dart';
import 'auth_step.dart';
import 'auth_widgets.dart';
import 'onboarding_steps.dart';

/// What a handle looks like to the client: the server's own rule
/// (`^[a-z0-9_]{3,20}$`, VBE `AccountsConfig.kt:124` at 5d375d74),
/// mirrored so a bad one is caught before a round trip. Advisory: the server
/// stays the authority and answers `HANDLE_INVALID` if the two ever differ.
final _handleFormat = RegExp(r'^[a-z0-9_]{3,20}$');

/// The form the server stores: trimmed and lowercase.
String normalizeHandle(String raw) => raw.trim().toLowerCase();

/// Whether an already normalized [handle] fits the server's format.
bool isValidHandle(String handle) => _handleFormat.hasMatch(handle);

final _lowercase = TextInputFormatter.withFunction(
  (_, next) => next.copyWith(text: next.text.toLowerCase()),
);

const _rule = '3 to 20 letters, numbers or underscores';
const _formatMessage = 'Use $_rule.';

/// The server's bio limit (VBE `AccountService.kt:466`, `BIO_INVALID` over
/// 60; the column is `varchar(60)`). Figma's "Set up your profile" draws
/// "66 / 160"; the server is the authority, so the counter says 60.
const bioLength = 60;
const _bioError = "Couldn't save your bio. Try again.";
const _unavailable = "That handle isn't available. Try another.";
const _unsure = "Couldn't check that handle. Try again.";

/// Every refusal as fixed words. The server may echo the draft in `detail`, so
/// that is never shown, and nothing here is logged: the draft is the user's.
String _saveError(String token) => switch (token) {
  'HANDLE_TAKEN' => 'That handle is taken. Try another.',
  'HANDLE_RESERVED' => _unavailable,
  'HANDLE_INVALID' => _formatMessage,
  _ => "Couldn't save your handle. Try again.",
};

/// The handle step for an account with no handle. Mandatory, with no skip:
/// the account has none until this saves.
///
/// On sign-up (3 of 4) it is Figma's "Set up your profile" (435:4394): the
/// handle with its "@" and rule, and an optional bio, then Finish. The bio
/// saves first, through the same [AccountSession.saveBio] Edit Profile uses,
/// because saving the handle moves the gate on and takes this page away.
/// Figma's name and photo are left out: the Gateway has no display name and
/// no photo upload, and a field nothing keeps would mislead. A returning user
/// with no handle gets the plain "Pick a handle", unnumbered.
///
/// Continue checks the format on the phone, asks the Gateway whether the
/// handle is free (a failed check is ignored; a "taken" answer is checked
/// against the account before it is believed, and refuses the save), then
/// saves it, and the server has the last word. The gate moves on by itself once the
/// account has a handle. Nothing sits behind this page, so the top-left link
/// signs out.
class PickHandleScreen extends StatefulWidget {
  const PickHandleScreen({super.key, required this.session, this.step});

  final AuthSession session;

  /// Sign-up's step number ([OnboardingSteps.handle]) when this is part of
  /// a new account's onboarding; null for a returning user with no handle,
  /// who isn't on a numbered path.
  final int? step;

  @override
  State<PickHandleScreen> createState() => _PickHandleScreenState();
}

class _PickHandleScreenState extends State<PickHandleScreen> {
  final _handle = TextEditingController();
  final _focus = FocusNode();
  final _bio = TextEditingController();
  final _bioFocus = FocusNode();

  /// The bio text the server last accepted here, so a retry after a handle
  /// refusal doesn't send it again.
  String? _bioSaved;
  String? _error;

  /// Sign-up's numbered step, as against a returning user's plain page.
  bool get _signUp => widget.step != null;
  bool _busy = false;
  String _last = '';

  /// What was sent is what stays: an edit under a save in flight is refused.
  /// The field itself stays live, so the keyboard connection is not dropped.
  late final _lockWhileBusy = TextInputFormatter.withFunction(
    (old, next) => _busy ? old : next,
  );

  @override
  void initState() {
    super.initState();
    // An edit clears the message; moving the cursor does not.
    _handle.addListener(() {
      if (_handle.text == _last) return;
      _last = _handle.text;
      setState(() => _error = null);
    });
    _focus.addListener(() => setState(() {}));
    _bioFocus.addListener(() => setState(() {}));
    // The counter follows the text.
    _bio.addListener(() => setState(() {}));
    focusAfterTransition(this, _focus);
  }

  @override
  void dispose() {
    _handle.dispose();
    _focus.dispose();
    _bio.dispose();
    _bioFocus.dispose();
    super.dispose();
  }

  void _signOut() => unawaited(LogOut.run(widget.session));

  bool get _valid => isValidHandle(normalizeHandle(_handle.text));

  Future<void> _submit() async {
    if (_busy) return;
    final handle = normalizeHandle(_handle.text);
    if (!isValidHandle(handle)) {
      // Done on a bad handle says why; on an empty field, nothing.
      if (handle.isNotEmpty) setState(() => _error = _formatMessage);
      return;
    }
    // The keyboard is not left up over the spinner.
    _focus.unfocus();
    _bioFocus.unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final session = AccountSession.generation;
    // Signed out or switched meanwhile: this page is gone, and a save would go
    // out under whoever signs in next.
    bool gone() => !mounted || session != AccountSession.generation;
    String? error;
    try {
      if (await AccountSession.handleAvailable(handle) == false) {
        // Taken, or already theirs: a save whose answer was lost looks the same
        // from here. Reading the account tells the two apart; if it has the
        // handle, the gate moves on.
        if (gone()) return;
        final read = await AccountSession.reread();
        error = _handled ? null : (read ? _unavailable : _unsure);
      } else {
        if (gone()) return;
        // The bio first: once the handle saves, the gate moves on and this
        // page, and the bio's text, are gone. A refused bio stops here with
        // the text kept, before the handle is sent.
        final bio = _bio.text.trim();
        if (_signUp && bio.isNotEmpty && bio != _bioSaved) {
          try {
            await AccountSession.saveBio(bio);
            _bioSaved = bio;
          } on Object catch (e) {
            debugPrint('PickHandle bio: ${e.runtimeType}');
            if (gone()) return;
            setState(() {
              _busy = false;
              _error = _bioError;
            });
            return;
          }
          if (gone()) return;
        }
        await AccountSession.saveHandle(handle);
      }
    } on GatewayException catch (e) {
      error = _saveError(e.error);
      // Not an answer from the Gateway (no reply, or a 5xx): the save may have
      // gone through. Read the account so the gate learns of it.
      // Anything but a refusal (4xx) counts, an unreadable 2xx included.
      if ((e.status < 400 || e.status >= 500) && !gone()) {
        await AccountSession.reread();
      }
      if (_handled) error = null;
    } on Object catch (e) {
      // Only the type: the message could carry the draft.
      debugPrint('PickHandle: ${e.runtimeType}');
      error = _saveError('');
      if (!gone()) await AccountSession.reread();
      if (_handled) error = null;
    }
    // On success the gate swaps this page for the next one on the coming frame.
    if (gone()) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  /// The account has its handle, so the gate is moving on.
  bool get _handled =>
      AccountSession.account.value?.handle?.isNotEmpty ?? false;

  @override
  Widget build(BuildContext context) {
    final handleField = Semantics(
      label: 'Handle',
      child: TextField(
        controller: _handle,
        focusNode: _focus,
        keyboardType: TextInputType.text,
        // The draft is not learned or filled by the keyboard.
        autofillHints: null,
        enableIMEPersonalizedLearning: false,
        autocorrect: false,
        enableSuggestions: false,
        textCapitalization: TextCapitalization.none,
        textInputAction: _signUp ? TextInputAction.next : TextInputAction.done,
        // Shown as it will be saved.
        inputFormatters: [_lowercase, _lockWhileBusy],
        onSubmitted: (_) =>
            _signUp ? _bioFocus.requestFocus() : unawaited(_submit()),
        style: authInput,
        cursorColor: VistaColors.accent,
        decoration: InputDecoration.collapsed(
          hintText: 'yourname',
          hintStyle: authInput.copyWith(color: VistaColors.textPlaceholder),
        ),
      ),
    );
    return AuthStep(
      title: _signUp ? 'Set up your profile' : 'Pick a handle',
      subtitle: Text(
        _signUp
            ? 'This is how people see you on calls and receipts.'
            : 'Choose a name for your Vista profile: $_rule.',
        style: authSubtitle,
      ),
      canPop: false,
      // Back waits for a save in flight rather than signing out under it.
      onPopBlocked: () {
        if (!_busy) _signOut();
      },
      leading: AuthTopLink('Log out', onTap: _signOut),
      progress: widget.step,
      trailing: switch (widget.step) {
        final n? => OnboardingStepCount(n),
        null => null,
      },
      fields: [
        if (_signUp) const _FieldLabel('Handle'),
        AuthFieldBox(
          focused: _focus.hasFocus,
          child: _signUp
              ? Row(
                  children: [
                    Text(
                      '@',
                      style: authInput.copyWith(
                        color: VistaColors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: VistaSpace.xs),
                    Expanded(child: handleField),
                  ],
                )
              : handleField,
        ),
        if (_signUp) ...[
          const SizedBox(height: VistaSpace.sm),
          Text(
            'Letters, numbers and underscores. 3 to 20 characters.',
            style: VistaType.secondary,
          ),
          const SizedBox(height: VistaSpace.xl),
          const _FieldLabel('Bio', note: 'Optional'),
          _BioBox(controller: _bio, focus: _bioFocus, locked: _lockWhileBusy),
        ],
        if (_error != null) AuthErrorLine(_error!),
      ],
      footer: [
        AuthButton(
          label: _signUp ? 'Finish' : 'Continue',
          color: VistaColors.accent,
          foreground: VistaColors.onAccent,
          busy: _busy,
          busyLabel: 'Saving',
          onTap: _valid && !_busy ? () => unawaited(_submit()) : null,
        ),
      ],
    );
  }
}

/// A field's label above it, with an optional note on the right (Figma
/// 435:4394: "Handle"; "Bio" … "Optional").
class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text, {this.note});

  final String text;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: VistaSpace.sm),
      child: Row(
        children: [
          Expanded(child: Text(text, style: VistaType.secondary)),
          if (note != null) Text(note!, style: VistaType.secondary),
        ],
      ),
    );
  }
}

/// The bio: a few lines in a card-radius box, with its count under the text
/// against the server's limit ([bioLength]). Return adds no line break: a bio
/// is one paragraph, and the keyboard closes on done.
class _BioBox extends StatelessWidget {
  const _BioBox({
    required this.controller,
    required this.focus,
    required this.locked,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final TextInputFormatter locked;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: VistaMotion.state,
      padding: const EdgeInsets.fromLTRB(
        VistaSpace.gutter,
        VistaSpace.md,
        VistaSpace.gutter,
        VistaSpace.md,
      ),
      decoration: BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.circular(VistaRadius.card),
        border: Border.all(
          color: focus.hasFocus ? VistaColors.accent : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            label: 'Bio',
            child: TextField(
              controller: controller,
              focusNode: focus,
              minLines: 2,
              maxLines: 4,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [
                LengthLimitingTextInputFormatter(bioLength),
                locked,
              ],
              style: authInput,
              cursorColor: VistaColors.accent,
              decoration: InputDecoration.collapsed(
                hintText: 'What you trade, and how.',
                hintStyle: authInput.copyWith(
                  color: VistaColors.textPlaceholder,
                ),
              ),
            ),
          ),
          const SizedBox(height: VistaSpace.sm),
          Text(
            '${controller.text.characters.length} / $bioLength',
            textAlign: TextAlign.right,
            style: VistaType.secondary,
          ),
        ],
      ),
    );
  }
}
