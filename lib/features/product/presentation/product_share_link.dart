import 'package:mobishop_store_app/core/commerce/commerce_connection.dart';
import 'package:mobishop_store_app/features/catalog/domain/entities/catalog_product.dart';

/// Use WordPress's native shortlink unless this store also serves product app
/// links on the web. Never change the canonical URL used elsewhere in the app.
Uri? productShareLink(
  CatalogProduct product, {
  required CommercePlatform platform,
  required String storeUrl,
  bool appLinks = false,
}) {
  final link = product.permalink;
  if (platform != CommercePlatform.wooCommerce ||
      product.id <= 0 ||
      product.parentId != 0 ||
      product.type == 'variation' ||
      link == null ||
      link.scheme != 'https' ||
      link.userInfo.isNotEmpty ||
      link.hasQuery ||
      link.hasFragment) {
    return link;
  }

  final store = Uri.tryParse(storeUrl.trim());
  if (store == null ||
      store.scheme != 'https' ||
      store.host.isEmpty ||
      store.userInfo.isNotEmpty ||
      store.hasQuery ||
      store.hasFragment ||
      store.host != link.host ||
      store.port != link.port) {
    return link;
  }
  final root = store.path.replaceFirst(RegExp(r'/+$'), '');
  if (!link.path.startsWith('$root/')) return link;

  final short = appLinks
      ? store.replace(path: '$root/app/product/${product.id}')
      : store.replace(path: '$root/', queryParameters: {'p': '${product.id}'});
  return short.toString().length < link.toString().length ? short : link;
}
