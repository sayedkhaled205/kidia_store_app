import '../network/launch_cover_service.dart' show nativeHomeOrigin;

/// Public storefront URL carrying an app-only destination, without session data.
final class AppPageLink {
  static String? fromStoreUrl(String value, String storeUrl) {
    final uri = Uri.tryParse(value);
    return uri == null ? null : location(uri, storeUrl);
  }

  /// Product shares may carry tracking parameters, but only the numeric ID
  /// under this store's exact path is allowed into the app.
  static String? productLocation(Uri link, String storeUrl) {
    final store = RegExp(
      r'^(https://[a-zA-Z0-9.-]+(?::443)?)((?:/[a-zA-Z0-9_-]+)*)/?$',
    ).firstMatch(storeUrl);
    if (store == null ||
        link.scheme != 'https' ||
        !link.hasAuthority ||
        link.userInfo.isNotEmpty ||
        link.host.isEmpty ||
        link.port != 443 ||
        nativeHomeOrigin(store[1]!) != link.origin) {
      return null;
    }
    final prefix = '${store[2]}/app/product/';
    if (!link.path.startsWith(prefix)) return null;
    final match = RegExp(
      r'^([1-9][0-9]{0,18})/?$',
    ).firstMatch(link.path.substring(prefix.length));
    final id = match == null ? null : int.tryParse(match[1]!);
    return id == null || id <= 0 ? null : '/product/$id';
  }

  static String? location(Uri link, String storeUrl) {
    final store = Uri.tryParse(storeUrl);
    if (store == null ||
        store.scheme != 'https' ||
        store.host.isEmpty ||
        store.userInfo.isNotEmpty ||
        link.scheme != 'https' ||
        link.userInfo.isNotEmpty ||
        link.host != store.host ||
        link.port != store.port) {
      return null;
    }
    if (link.path.replaceAll(RegExp(r'/+$'), '') !=
        store.path.replaceAll(RegExp(r'/+$'), '')) {
      return productLocation(link, storeUrl);
    }
    final route = link.queryParameters['mobishop_page'];
    return validRoute(route) ? route : null;
  }

  static bool validRoute(String? route) {
    if (route == null || route.length > 1700 || route.contains('\\')) {
      return false;
    }
    final uri = Uri.tryParse(route);
    if (uri == null || uri.hasScheme || uri.hasAuthority || uri.hasFragment) {
      return false;
    }
    if (!RegExp(
      r'^/(?:products|categories(?:/[1-9][0-9]*)?|product/[1-9][0-9]*|brand/[1-9][0-9]*|brands|collection/[a-zA-Z0-9_%\-]+|search|wishlist|cart|checkout|account)?$',
    ).hasMatch(uri.path)) {
      return false;
    }
    return uri.queryParameters.keys.every(
      (key) => ['q', 'name', 'collection', 'brand', 'view'].contains(key),
    );
  }
}
