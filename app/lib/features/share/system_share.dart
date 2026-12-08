import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// What a Share hands the phone: the words and link, and the card drawn as
/// a picture.
class SharePayload {
  const SharePayload({
    required this.text,
    this.subject,
    this.image,
    this.card,
    this.story,
  });

  /// The message, ending in the link.
  final String text;

  /// An email's subject, where the target has one.
  final String? subject;

  /// The card as a PNG; null when it couldn't be drawn.
  final Uint8List? image;

  /// The card itself, before drawing (what tests look at).
  final Widget? card;

  /// A second, story-shaped picture (9:16), before drawing; null when the
  /// thing shared has none.
  final Widget? story;
}

/// Every Share in the app opens the phone's own share sheet (iOS's, or
/// Android's): Messages, WhatsApp, X, AirDrop and the rest, whatever the
/// person has. It carries the card as a picture and the link in the text.
abstract final class SystemShare {
  /// Stands in for the phone in tests, which have no share sheet.
  @visibleForTesting
  static Future<void> Function(SharePayload payload)? debugOverride;

  /// Shares [text] with [card] drawn as a picture, and [story] as a second
  /// one when given: the receiving app takes what suits it (a chat shows
  /// the card, a story editor the tall one). [context] is the button
  /// pressed: an iPad's sheet points at it. Without a share sheet (or if
  /// it fails), the link is copied instead and the person is told.
  static Future<void> share(
    BuildContext context, {
    required String text,
    Widget? card,
    Widget? story,
    String? subject,
  }) async {
    HapticFeedback.selectionClick();
    final messenger = ScaffoldMessenger.maybeOf(context);
    final origin = _originOf(context);
    if (debugOverride case final override?) {
      return override(
        SharePayload(text: text, subject: subject, card: card, story: story),
      );
    }
    final image = card == null ? null : await drawCard(context, card);
    final tall = story == null || !context.mounted
        ? null
        : await drawCard(context, story);
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: text,
          subject: subject,
          files: [
            if (image != null)
              XFile.fromData(image, mimeType: 'image/png', name: 'vista.png'),
            if (tall != null)
              XFile.fromData(
                tall,
                mimeType: 'image/png',
                name: 'vista-story.png',
              ),
          ],
          fileNameOverrides: image == null && tall == null
              ? null
              : [
                  if (image != null) 'vista.png',
                  if (tall != null) 'vista-story.png',
                ],
          sharePositionOrigin: origin,
        ),
      );
    } catch (e) {
      debugPrint('SystemShare: $e');
      await Clipboard.setData(ClipboardData(text: text));
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text("Couldn't share. Copied instead")),
        );
    }
  }

  /// Where [context]'s widget sits on screen, for an iPad's popover.
  static Rect? _originOf(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// [card] drawn off screen at 3x as a PNG, sized as it sizes itself. Its
  /// pictures (the Vista mark, faces) load first, so they're in it.
  static Future<Uint8List?> drawCard(BuildContext context, Widget card) async {
    try {
      final boundary = RenderRepaintBoundary();
      final view = RenderView(
        view: View.of(context),
        child: RenderPositionedBox(
          alignment: Alignment.topLeft,
          child: boundary,
        ),
        configuration: ViewConfiguration(
          logicalConstraints: const BoxConstraints(
            maxWidth: 1200,
            maxHeight: 1200,
          ),
          devicePixelRatio: 1,
        ),
      );
      final pipeline = PipelineOwner()..rootNode = view;
      view.prepareInitialFrame();
      final build = BuildOwner(focusManager: FocusManager());
      final root = RenderObjectToWidgetAdapter<RenderBox>(
        container: boundary,
        child: MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.noScaling),
          child: Directionality(
            textDirection: TextDirection.ltr,
            // Its own Material, so its text is styled wherever Share was
            // pressed.
            child: Material(type: MaterialType.transparency, child: card),
          ),
        ),
      ).attachToRenderTree(build);
      void frame() {
        build
          ..buildScope(root)
          ..finalizeTree();
        pipeline
          ..flushLayout()
          ..flushCompositingBits()
          ..flushPaint();
      }

      // A first frame starts the pictures loading; the next ones draw them.
      frame();
      for (var i = 0; i < 3; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
        frame();
      }
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return data?.buffer.asUint8List();
    } catch (e) {
      debugPrint('SystemShare.drawCard: $e');
      return null;
    }
  }
}
