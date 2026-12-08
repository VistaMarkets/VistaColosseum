import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../scenario/scenario.dart';

/// Where support lives, set at build time like the legal documents
/// (`--dart-define=SUPPORT_EMAIL=… HELP_URL=… DELETION_URL=…`). Each is
/// empty until it exists, and the app then says so or leaves the row out,
/// rather than offering something that goes nowhere (Terms §6, §14).
abstract final class SupportLinks {
  /// The Terms' [CONTACT EMAIL]: Contact support and Report a problem.
  static const email = String.fromEnvironment('SUPPORT_EMAIL');

  /// A help centre or FAQ; Settings shows Help center only once it's set.
  static const helpUrl = String.fromEnvironment('HELP_URL');

  /// The Terms' [DELETION WEB URL]: asking for deletion outside the app
  /// (Google Play requires one).
  static const deletionUrl = String.fromEnvironment('DELETION_URL');

  static bool get hasEmail => email.contains('@');

  /// [url] when it's a real web address, else null.
  static Uri? web(String url) {
    final uri = Uri.tryParse(url);
    return uri != null && uri.hasScheme && uri.host.isNotEmpty ? uri : null;
  }

  /// A message to support about [subject], with [body] filled in. Opens
  /// the mail app; without one, copies the address and says so.
  static Future<void> write(
    BuildContext context, {
    required String subject,
    String body = '',
  }) async {
    if (!hasEmail) return;
    final messenger = ScaffoldMessenger.of(context);
    final uri = Uri(
      scheme: 'mailto',
      path: email,
      // Encoded by hand: Uri's query encoding turns spaces into '+', which
      // mail apps show as-is.
      query:
          'subject=${Uri.encodeComponent(subject)}'
          '&body=${Uri.encodeComponent(body)}',
    );
    var opened = false;
    try {
      opened = await launchUrl(uri);
    } on PlatformException {
      opened = false;
    }
    if (opened) return;
    await Clipboard.setData(const ClipboardData(text: email));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('No mail app. Copied $email')),
      );
  }

  /// What a problem report starts with: what to fill in, then the details
  /// support needs (app version, account), so nobody has to ask.
  static String problemReport({required String version}) =>
      'What happened:\n\n\nWhat you expected:\n\n\n'
      '---\n'
      'App version: $version\n'
      'Account: ${Scenario.activePersona.value.handle}\n';
}
