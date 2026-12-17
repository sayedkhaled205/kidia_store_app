<?php
/**
 * Match public gallery images to existing colour options, even when Woo hides
 * the sold-out variants. Do not add products, terms or variation records.
 *
 * @package MobiShop
 */

defined( 'ABSPATH' ) || exit;

final class MobiShop_Product_Option_Images {
	/** Single product reads and the builder's exact single-ID lookup only. */
	public static function enrich( $response, $handler, $request ) {
		if ( ! $request instanceof WP_REST_Request || 'GET' !== $request->get_method()
			|| ! $response instanceof WP_REST_Response || 200 !== $response->get_status()
			|| ! preg_match( '#^/wc/store/(?:v1/)?products(?:/([1-9]\d*))?/?$#D', $request->get_route(), $match ) ) {
			return $response;
		}

		$data = $response->get_data();
		if ( ! is_array( $data ) ) {
			return $response;
		}

		$list = ! isset( $match[1] );
		if ( $list ) {
			$ids = (array) $request->get_param( 'include' );
			if ( 1 !== count( $ids ) || ! is_scalar( $ids[0] ?? null )
				|| 1 !== count( $data ) || ! is_array( $data[0] ?? null ) ) {
				return $response;
			}
			$id = (string) $ids[0];
		} else {
			$id = $match[1];
		}

		$item = $list ? $data[0] : $data;
		if ( (string) (int) ( $item['id'] ?? 0 ) !== $id || (int) $id < 1
			|| 'variable' !== ( $item['type'] ?? '' ) || empty( $item['attributes'] ) || empty( $item['images'] ) ) {
			return $response;
		}

		try {
			$updated = self::with_images( $item );
			if ( $updated !== $item ) {
				$response->set_data( $list ? array( $updated ) : $updated );
			}
		} catch ( Throwable $error ) {
			// Optional thumbnails must not prevent a normal Store API response.
		}
		return $response;
	}

	/** Woo uses encoded slugs for non-Latin taxonomies and custom terms. */
	private static function key( string $value ): string {
		return strtolower( trim( rawurldecode( $value ) ) );
	}

	private static function with_images( array $item ): array {
		$pending = array();
		foreach ( $item['attributes'] as $i => $attribute ) {
			// Woo can supply stdClass records before the REST JSON serializer.
			$attribute = (array) $attribute;
			if ( empty( $attribute['has_variations'] ) || empty( $attribute['terms'] ) ) {
				continue;
			}
			$name = self::key( $attribute['name'] ?? '' );
			$key  = self::key( $attribute['taxonomy'] ?? '' );
			$key  = '' === $key ? self::key( sanitize_title( $name ) ) : $key;
			$pattern = '/^(?:pa_)?(?:colou?rs?|(?:ال)?(?:لون|ألوان|الوان))$/uD';
			if ( ! preg_match( $pattern, $name ) && ! preg_match( $pattern, $key ) ) {
				continue;
			}
			foreach ( $attribute['terms'] as $j => $term ) {
				$term = (array) $term;
				$slug = self::key( $term['slug'] ?? '' );
				if ( '' !== $slug && ! isset( $term['mobishop_image_id'] ) ) {
					$pending[ $key ][ $slug ] = array( $i, $j );
				}
			}
		}
		if ( ! $pending ) {
			return $item;
		}

		$gallery = array_fill_keys( array_column( $item['images'], 'id' ), true );
		$id      = (int) $item['id'];
		$parent  = wc_get_product( $id );
		if ( ! $gallery || ! $parent instanceof WC_Product_Variable
			|| 'publish' !== $parent->get_status() || '' !== (string) get_post_field( 'post_password', $id, 'raw' )
			|| ! in_array( $parent->get_catalog_visibility(), array( 'visible', 'catalog', 'search' ), true )
			|| ! apply_filters( 'woocommerce_product_is_visible', true, $id ) ) {
			return $item;
		}

		// Do not persist a parallel cache. Woo invalidates the children and post
		// metadata on edits. Batch all cold metadata reads for this product.
		$children = $parent->get_children();
		if ( count( $children ) > 1 ) {
			_prime_post_caches( $children, false, true );
		}
		foreach ( $children as $child_id ) {
			$child = wc_get_product( $child_id );
			if ( ! $child instanceof WC_Product_Variation || $id !== $child->get_parent_id()
				|| 'publish' !== $child->get_status() || '' !== (string) get_post_field( 'post_password', $child_id, 'raw' )
				|| ! $child->variation_is_visible() ) {
				continue;
			}
			// 'view' could inherit the parent's image, which may be another colour.
			$image = (int) $child->get_image_id( 'edit' );
			if ( $image < 1 || ! isset( $gallery[ $image ] ) ) {
				continue;
			}
			foreach ( $child->get_attributes() as $taxonomy => $value ) {
				$key  = self::key( $taxonomy );
				$slug = self::key( sanitize_title( (string) $value ) );
				if ( ! isset( $pending[ $key ][ $slug ] ) ) {
					continue;
				}
				list( $i, $j ) = $pending[ $key ][ $slug ];
				// Rebuild only the changed records, preserving Woo's object/array shapes.
				$attribute = (array) $item['attributes'][ $i ];
				$term      = (array) $attribute['terms'][ $j ];
				$term['mobishop_image_id'] = $image;
				$attribute['terms'][ $j ] = is_object( $attribute['terms'][ $j ] ) ? (object) $term : $term;
				$item['attributes'][ $i ] = is_object( $item['attributes'][ $i ] ) ? (object) $attribute : $attribute;
				unset( $pending[ $key ][ $slug ] );
				if ( ! $pending[ $key ] ) {
					unset( $pending[ $key ] );
				}
				if ( ! $pending ) {
					break 2;
				}
			}
		}
		return $item;
	}
}
