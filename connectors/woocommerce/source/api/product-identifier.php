<?php
/**
 * Resolves the storefront barcode assigned to a WooCommerce product or variant.
 *
 * @package MobiShop
 */

defined( 'ABSPATH' ) || exit;

/** Read this item's core barcode, then the legacy EAN written by the store sync. */
function mobishop_product_global_unique_id( $product ): ?string {
	$native = is_callable( array( $product, 'get_global_unique_id' ) );
	// The edit context keeps a variant from inheriting the parent's code.
	$identifier = $native ? trim( (string) $product->get_global_unique_id( 'edit' ) ) : '';
	if ( '' !== $identifier ) {
		return $identifier;
	}

	if ( is_callable( array( $product, 'get_meta' ) ) ) {
		$legacy = $product->get_meta( '_alg_ean', true, 'edit' );
		if ( is_string( $legacy ) || is_int( $legacy ) ) {
			$legacy = trim( (string) $legacy );
			if ( '' !== $legacy ) {
				return $legacy;
			}
		}
	}

	return $native ? '' : null;
}
