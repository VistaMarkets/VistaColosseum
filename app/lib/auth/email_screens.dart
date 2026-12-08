import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system/design_system.dart';
import 'auth_step.dart';
import 'auth_widgets.dart';
import 'email_sign_in.dart';

/// Step 1 of email sign-in: "What's your email?", the address, and Send
/// code pinned to the bottom (on the keyboard while it is up). Reached from
/// Continue with email on the welcome screen. No artwork: the welcome screen
/// carries the brand, and a form step reads plainly (Figma 1755:1098 is the
/// starting point, not the spec).
class EmailEntryScreen extends StatefulWidget {
  const EmailEntryScreen({super.key, required this.signIn});

  final EmailSignIn signIn;

  @override
  State<EmailEntryScreen> createState() => _EmailEntryScreenState();
}

class _EmailEntryScreenState extends State<EmailEntryScreen> {
  final _email = TextEditingController();
  final _focus = FocusNode();
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Each keystroke can make the address valid, and clears an error.
    _email.addListener(() => setState(() => _error = null));
    _focus.addListener(() => setState(() {}));
    focusAfterTransition(this, _focus);
  }

  @override
  void dispose() {
    _email.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _valid => looksLikeEmail(_email.text);

  Future<void> _send() async {
    if (!_valid || _sending) return;
    final email = _email.text.trim();
    setState(() => _sending = true);
    try {
      await widget.signIn.sendCode(email);
      if (!mounted) return;
      // Not awaited: [_sending] clears now, not when the code step closes.
      unawaited(
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                EmailCodeScreen(signIn: widget.signIn, email: email),
          ),
        ),
      );
    } on EmailSignInException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Return sends; with an address that can't be one, it says why rather
  /// than doing nothing.
  void _submitted(String _) {
    if (_valid) {
      _send();
    } else if (_email.text.trim().isNotEmpty) {
      setState(
        () => _error = 'Enter a full email address, like name@example.com.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthStep(
      art: VistaAssets.emailAscii,
      title: "What's your email?",
      subtitle: Text(
        "We'll send you a 6-digit code to sign in.",
        style: authSubtitle,
      ),
      // A code is on its way: leaving now would lose the step it opens.
      canPop: !_sending,
      fields: [
        AuthFieldBox(
          focused: _focus.hasFocus,
          child: Semantics(
            label: 'Email',
            child: TextField(
              controller: _email,
              focusNode: _focus,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.none,
              textInputAction: TextInputAction.send,
              onSubmitted: _submitted,
              style: authInput,
              cursorColor: VistaColors.accent,
              decoration: InputDecoration.collapsed(
                hintText: 'name@example.com',
                hintStyle: authInput.copyWith(
                  color: VistaColors.textPlaceholder,
                ),
              ),
            ),
          ),
        ),
        if (_error != null) AuthErrorLine(_error!),
      ],
      footer: [
        AuthButton(
          label: 'Send code',
          color: VistaColors.accent,
          foreground: VistaColors.onAccent,
          busy: _sending,
          onTap: _valid && !_sending ? _send : null,
        ),
        const SizedBox(height: VistaSpace.lg),
        const AuthTermsLine(),
      ],
    );
  }
}

/// Step 2 of email sign-in: the six digits from the email. It signs in as
/// soon as the sixth is in, so there is no Verify button; iOS offers the
/// code from Mail, and a paste fills every box. A new code can be asked for
/// after [resendAfter], timed by the clock so it is right after a trip to
/// the Mail app.
class EmailCodeScreen extends StatefulWidget {
  const EmailCodeScreen({super.key, required this.signIn, required this.email});

  final EmailSignIn signIn;
  final String email;

  /// How long before a new code can be asked for.
  static const resendAfter = Duration(seconds: 30);

  @override
  State<EmailCodeScreen> createState() => _EmailCodeScreenState();
}

class _EmailCodeScreenState extends State<EmailCodeScreen>
    with WidgetsBindingObserver {
  final _code = TextEditingController();
  final _focus = FocusNode();
  bool _verifying = false;
  bool _resending = false;
  String? _error;
  Timer? _timer;
  late DateTime _resendAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startWait();
    _focus.addListener(() => setState(() {}));
    focusAfterTransition(this, _focus);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from Mail: the countdown catches up at once.
    if (state == AppLifecycleState.resumed && mounted) setState(() {});
  }

  void _startWait() {
    _timer?.cancel();
    _resendAt = clock.now().add(EmailCodeScreen.resendAfter);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() {});
      if (_wait == 0) t.cancel();
    });
  }

  /// Seconds until a new code can be asked for.
  int get _wait {
    final ms = _resendAt.difference(clock.now()).inMilliseconds;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  bool get _complete => _code.text.length == emailCodeLength;

  void _changed(String value) {
    setState(() => _error = null);
    if (value.length == emailCodeLength) _verify();
  }

  Future<void> _verify() async {
    if (!_complete || _verifying) return;
    setState(() => _verifying = true);
    try {
      await widget.signIn.verify(widget.email, _code.text);
      if (!mounted) return;
      // Signed in: the gate under these steps has moved on to the account.
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on EmailSignInException catch (e) {
      if (!mounted) return;
      _code.clear();
      setState(() => _error = e.message);
      _focus.requestFocus();
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _resend() async {
    if (_resending) return;
    setState(() => _resending = true);
    try {
      await widget.signIn.sendCode(widget.email);
      if (!mounted) return;
      _code.clear();
      setState(() => _error = null);
      _startWait();
    } on EmailSignInException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wait = _wait;
    return AuthStep(
      title: 'Check your email',
      subtitle: Text.rich(
        TextSpan(
          text: 'Enter the 6-digit code we sent to ',
          children: [
            TextSpan(
              text: widget.email,
              style: const TextStyle(
                color: VistaColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const TextSpan(text: '.'),
          ],
        ),
        style: authSubtitle,
      ),
      fields: [
        Semantics(
          label: 'Sign-in code, $emailCodeLength digits',
          textField: true,
          child: Stack(
            children: [
              // The field below speaks for the boxes.
              ExcludeSemantics(
                child: _CodeBoxes(
                  code: _code.text,
                  focused: _focus.hasFocus && !_verifying,
                ),
              ),
              // The real field: invisible over the boxes, so a tap anywhere
              // on them focuses it, and iOS can autofill the code from Mail.
              Positioned.fill(
                child: Opacity(
                  opacity: 0,
                  child: TextField(
                    controller: _code,
                    focusNode: _focus,
                    enabled: !_verifying,
                    keyboardType: TextInputType.number,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    textInputAction: TextInputAction.done,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(emailCodeLength),
                    ],
                    onChanged: _changed,
                    onSubmitted: (_) =>
                        _complete ? _verify() : _focus.unfocus(),
                    showCursor: false,
                    enableInteractiveSelection: false,
                    decoration: const InputDecoration.collapsed(hintText: ''),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_error != null) AuthErrorLine(_error!),
        const SizedBox(height: VistaSpace.lg),
        SizedBox(
          height: 44,
          child: Align(
            alignment: Alignment.centerLeft,
            child: _verifying
                ? Row(
                    children: [
                      const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: VistaColors.accent,
                        ),
                      ),
                      const SizedBox(width: VistaSpace.md),
                      Text('Checking…', style: _small),
                    ],
                  )
                : wait > 0
                ? Text(
                    'Resend code in 0:${wait.toString().padLeft(2, '0')}',
                    style: _small,
                  )
                : _Link(
                    _resending ? 'Sending…' : 'Resend code',
                    onTap: _resending ? null : _resend,
                  ),
          ),
        ),
        if (wait == 0 && !_verifying)
          Text("Can't find it? Check your spam folder.", style: _small),
        const SizedBox(height: VistaSpace.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: _Link(
            'Use a different email',
            onTap: _verifying ? null : () => Navigator.of(context).maybePop(),
          ),
        ),
      ],
    );
  }
}

/// A text link with a 44pt-tall target.
class _Link extends StatelessWidget {
  const _Link(this.label, {required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: VistaPressable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Text(
            label,
            style: _small.copyWith(
              color: onTap == null ? VistaColors.textMuted : VistaColors.accent,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// Six 56pt boxes, 10 apart: the digits typed so far, and the next empty
/// box ringed with a caret while the field has focus.
class _CodeBoxes extends StatelessWidget {
  const _CodeBoxes({required this.code, required this.focused});

  final String code;
  final bool focused;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < emailCodeLength; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: _box(i)),
        ],
      ],
    );
  }

  Widget _box(int i) {
    final next = focused && i == code.length;
    return Container(
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: VistaColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: next ? VistaColors.accent : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: i < code.length
          ? Text(
              code[i],
              style: VistaType.figures(
                VistaType.displaySmall.copyWith(color: VistaColors.textPrimary),
              ),
            )
          : next
          ? Container(
              width: 2,
              height: 24,
              decoration: BoxDecoration(
                color: VistaColors.accent,
                borderRadius: BorderRadius.circular(1),
              ),
            )
          : null,
    );
  }
}

final _small = VistaType.bodyRegular.copyWith(color: VistaColors.textSecondary);
