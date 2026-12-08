import 'package:flutter/foundation.dart';

/// Why someone reports a post or an account (Terms §9).
enum ReportReason {
  spam('Spam'),
  abuse('Abuse or harassment'),
  misleading('Misleading'),
  impersonation('Impersonation'),
  other('Something else');

  const ReportReason(this.label);
  final String label;
}

/// One report, as sent: who it's about, what ("call", "profile"), and why.
class Report {
  const Report({
    required this.handle,
    required this.what,
    required this.reason,
  });

  final String handle;
  final String what;
  final ReportReason reason;
}

/// Reports, blocks and the post-text filter (Terms §9, Apple 1.2).
///
/// A blocked account's calls, takes and notifications disappear
/// everywhere for the blocker. Simulated: reports and blocks live in memory
/// for the session; the backend's report and block endpoints and its
/// review queue replace them.
abstract final class Moderation {
  /// Handles the viewer has blocked.
  static final blocked = ValueNotifier<Set<String>>(const {});

  /// Reports the viewer has sent, newest first.
  static final reports = ValueNotifier<List<Report>>(const []);

  static bool isBlocked(String? handle) =>
      handle != null && blocked.value.contains(handle);

  static void block(String handle) =>
      blocked.value = {...blocked.value, handle};

  static void unblock(String handle) =>
      blocked.value = {...blocked.value}..remove(handle);

  static void report(Report r) => reports.value = [r, ...reports.value];

  /// Words a post can't go live with. A placeholder list: the real filter
  /// runs on the backend too.
  static const _objectionable = [
    'fuck',
    'shit',
    'cunt',
    'nigger',
    'faggot',
    'retard',
    'kill yourself',
    'kys',
  ];

  /// The first objectionable word or phrase in [text], or null if it's
  /// clean. Whole words only, any case.
  static String? objectionable(String text) {
    final lower = text.toLowerCase();
    for (final w in _objectionable) {
      if (RegExp('(^|[^a-z])${RegExp.escape(w)}([^a-z]|\$)').hasMatch(lower)) {
        return w;
      }
    }
    return null;
  }

  static void reset() {
    blocked.value = const {};
    reports.value = const [];
  }
}
