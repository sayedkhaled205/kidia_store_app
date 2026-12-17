import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'product_image_download_stub.dart'
    if (dart.library.js_interop) 'product_image_download_web.dart';

const _photos = MethodChannel('app.woomobile/product_photos');
bool _saving = false;

bool get supportsProductDownload =>
    kIsWeb ||
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

/// Fetch the same original file as the zoom viewer. Never export the card
/// preview, an in-memory resized bitmap, or the visible screen crop.
Future<void> downloadProductImage(BuildContext context, Uri source) async {
  if (_saving || !supportsProductDownload) return;
  _saving = true;
  final arabic = Localizations.localeOf(context).languageCode == 'ar';
  String message = arabic
      ? 'تعذّر حفظ الصورة. حاول مرة أخرى.'
      : 'Could not save the image. Try again.';
  try {
    if (!source.isScheme('https') ||
        source.host.isEmpty ||
        source.userInfo.isNotEmpty) {
      throw const FormatException();
    }
    if (kIsWeb) {
      downloadInBrowser(source);
      message = arabic ? 'جارٍ فتح الصورة للحفظ' : 'Opening image to save';
    } else {
      final file = await CachedNetworkImageProvider.defaultCacheManager
          .getSingleFile(source.toString())
          .timeout(const Duration(seconds: 30));
      final length = await file.length();
      if (length == 0 || length > 24 * 1024 * 1024) {
        throw const FormatException();
      }
      final bytes = await file.readAsBytes();
      // Don't open a permission dialog or file picker after leaving the page.
      if (!context.mounted || ModalRoute.isCurrentOf(context) == false) return;
      final saved = await _photos.invokeMethod<bool>('save', bytes);
      if (saved == false) return; // System file picker cancelled.
      if (saved == true) message = arabic ? 'تم حفظ الصورة' : 'Image saved';
    }
  } on PlatformException catch (error) {
    if (error.code == 'denied') {
      message = arabic
          ? 'اسمح بإضافة الصور من إعدادات التطبيق.'
          : 'Allow adding photos in app settings.';
    }
  } catch (_) {
    // Keep transport details and private image URLs out of user messages.
  } finally {
    _saving = false;
  }
  if (!context.mounted || ModalRoute.isCurrentOf(context) == false) return;
  // A scaffold snackbar can be obscured by the quick-add modal sheet.
  final overlay = Overlay.of(context, rootOverlay: true);
  final notice = OverlayEntry(
    builder: (context) => Positioned(
      bottom: MediaQuery.paddingOf(context).bottom + 94,
      left: 20,
      right: 20,
      child: IgnorePointer(
        child: Center(
          child: Material(
            color: Colors.black87,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  overlay.insert(notice);
  Future<void>.delayed(const Duration(seconds: 2), () {
    notice.remove();
    notice.dispose();
  });
}
