import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../design_system/design_system.dart';
import '../account/account_session.dart';
import 'settings_mock.dart';

/// The two documents Settings › Legal and privacy opens, and the App Store
/// requires a link to.
enum LegalDoc {
  terms('Terms of Service'),
  privacy('Privacy Policy');

  const LegalDoc(this.title);

  final String title;

  /// Where it is published, set at build time
  /// (`--dart-define=TERMS_URL=…`, `PRIVACY_URL=…`). Live mode reads the
  /// terms' address from the Gateway instead. Empty until published.
  String get configuredUrl => switch (this) {
    LegalDoc.terms => const String.fromEnvironment('TERMS_URL'),
    LegalDoc.privacy => const String.fromEnvironment('PRIVACY_URL'),
  };
}

/// Opens [doc] full screen, with a browser action for the published document
/// (Figma 248:4696).
Future<void> showLegalDoc(BuildContext context, LegalDoc doc) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => LegalScreen(doc: doc),
      ),
    );

/// One legal document. The app carries no legal text of its own: it shows
/// the version, and opens the published document in the browser. Until a
/// document is published it says so, rather than showing a stand-in.
class LegalScreen extends StatefulWidget {
  const LegalScreen({super.key, required this.doc});

  final LegalDoc doc;

  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends State<LegalScreen> {
  late String _url = widget.doc.configuredUrl;

  /// The terms' version: the Gateway's when live, else the demo's.
  late String? _version = widget.doc == LegalDoc.terms
      ? AccountSession.account.value?.termsVersion ?? SettingsMock.termsVersion
      : null;

  @override
  void initState() {
    super.initState();
    if (widget.doc == LegalDoc.terms) _loadTerms();
  }

  Future<void> _loadTerms() async {
    final terms = await AccountSession.currentTerms();
    if (terms == null || !mounted) return;
    setState(() {
      _url = terms.url;
      _version = terms.version;
    });
  }

  Uri? get _uri {
    final uri = Uri.tryParse(_url);
    return uri != null && uri.hasScheme && uri.host.isNotEmpty ? uri : null;
  }

  Future<void> _open() async {
    final uri = _uri;
    if (uri == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text("Couldn't open $_url")));
    }
  }

  @override
  Widget build(BuildContext context) {
    final uri = _uri;
    final title = widget.doc.title;
    final privacy = widget.doc == LegalDoc.privacy;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: VistaSpace.gutter,
              ),
              child: Row(
                children: [
                  const SizedBox(width: _side),
                  Expanded(
                    child: Text(
                      title,
                      style: VistaType.sectionDense,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  SizedBox(
                    width: _side,
                    child: _Done(onTap: () => Navigator.of(context).maybePop()),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(VistaSpace.gutter),
                    decoration: BoxDecoration(
                      color: VistaColors.surface,
                      borderRadius: BorderRadius.circular(VistaRadius.sheet),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                title.toUpperCase(),
                                style: VistaType.capsLabel,
                              ),
                            ),
                            if (_version case final version?)
                              Flexible(
                                child: Text(
                                  'Version $version',
                                  style: VistaType.secondary,
                                  textAlign: TextAlign.end,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: VistaSpace.lg),
                        if (uri == null)
                          Text('Not published yet', style: VistaType.bodyDense)
                        else ...[
                          if (privacy)
                            Text(
                              'The Privacy Policy covers what Vista collects, '
                              'why it’s shared and how to delete your data.',
                              style: VistaType.bodyMedium,
                            ),
                          Text(_display(uri), style: VistaType.secondary),
                          const SizedBox(height: VistaSpace.gutter),
                          Semantics(
                            container: true,
                            button: true,
                            label: 'Read it in the browser',
                            onTap: _open,
                            excludeSemantics: true,
                            child: VistaPillButton(
                              label: 'Read it in the browser',
                              variant: VistaPillVariant.accent,
                              onPressed: _open,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (privacy) ...[
                    const SizedBox(height: VistaSpace.gutter),
                    Text(
                      'Deleting your account removes your profile. Your '
                      'settled record stays, shown as an anonymous trader.',
                      style: VistaType.secondary,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const _side = 64.0;

  /// "vistamarkets.xyz/terms": the address without its scheme.
  static String _display(Uri uri) =>
      '${uri.host}${uri.path == '/' ? '' : uri.path}';
}

class _Done extends StatelessWidget {
  const _Done({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: VistaPressable(
      onTap: onTap,
      child: SizedBox(
        height: VistaSize.tapTarget,
        child: Align(
          alignment: Alignment.centerRight,
          child: Text('Done', style: VistaType.bodyDense),
        ),
      ),
    ),
  );
}
