import 'package:web/web.dart' as web;

/// For a cross-origin CDN the browser can open the original in a separate tab
/// instead of honoring the download hint. Do not navigate away from the store.
void downloadInBrowser(Uri source) {
  web.HTMLAnchorElement()
    ..href = source.toString()
    ..download = ''
    ..target = '_blank'
    ..rel = 'noopener noreferrer'
    ..click();
}
