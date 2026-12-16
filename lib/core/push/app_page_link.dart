/// Public storefront URL carrying an app-only destination, without session data.
final class AppPageLink {
  static String? fromStoreUrl(String value, String storeUrl) {
    final uri = Uri.tryParse(value);
    return uri == null ? null : location(uri, storeUrl);
  }

  static String? _storePath(Uri link, String storeUrl) {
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
    return store.path.replaceAll(RegExp(r'/+$'), '');
  }

  /// A shared product URL can select only a product in this installed store.
  /// Never forward tracking queries, fragments or embedded destinations.
  static String? productLocation(Uri link, String storeUrl) {
    final root = _storePath(link, storeUrl);
    return root == null ? null : _productPath(link, root);
  }

  static String? _productPath(Uri link, String root) {
    final prefix = '$root/app/product/';
    if (!link.path.startsWith(prefix)) return null;
    final match = RegExp(
      r'^([1-9][0-9]{0,18})/?$',
    ).firstMatch(link.path.substring(prefix.length));
    final id = match == null ? null : int.tryParse(match[1]!);
    return id == null || id <= 0 ? null : '/product/$id';
  }

  static String? location(Uri link, String storeUrl) {
    final root = _storePath(link, storeUrl);
    if (root == null) return null;
    if (link.path.replaceAll(RegExp(r'/+$'), '') != root) {
      return _productPath(link, root);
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
