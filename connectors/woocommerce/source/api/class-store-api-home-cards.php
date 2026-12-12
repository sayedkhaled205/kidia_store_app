<?php

use Automattic\WooCommerce\StoreApi\Routes\V1\Products;
use Automattic\WooCommerce\StoreApi\SchemaController;
use Automattic\WooCommerce\StoreApi\Schemas\ExtendSchema;
use Automattic\WooCommerce\StoreApi\Schemas\V1\ProductSchema;
use Automattic\WooCommerce\StoreApi\StoreApi;

defined( 'ABSPATH' ) || exit;

final class MobiShop_Store_Api_Home_Cards {

	private const ROUTE = '/wc/store/v1/products';
	private const FIELDS = 'id,name,prices,images,is_in_stock,average_rating,review_count,brands,extensions';

	public static function wrap_route( array $routes ): array {
		// Review the projection against ProductSchema when WooCommerce changes.
		if ( ! defined( 'WC_VERSION' ) || '11.3.2' !== WC_VERSION || empty( $routes[ self::ROUTE ] ) ) {
			return $routes;
		}

		foreach ( $routes[ self::ROUTE ] as $index => $handler ) {
			$callback = $handler['callback'] ?? null;
			if ( ! is_array( $callback ) || 'get_response' !== ( $callback[1] ?? null ) ||
				! is_object( $callback[0] ?? null ) || Products::class !== get_class( $callback[0] ) ) {
				continue;
			}

			$routes[ self::ROUTE ][ $index ]['callback'] = static function ( WP_REST_Request $request ) use ( $callback ) {
				if ( 'GET' !== $request->get_method() || self::ROUTE !== $request->get_route() ||
					'mobile' !== strtolower( (string) $request->get_header( 'X-MobiShop-Channel' ) ) ||
					'view' !== $request->get_param( 'context' ) || self::FIELDS !== $request->get_param( '_fields' ) ||
					$request->has_param( '_embed' ) ) {
					return $callback( $request );
				}

				try {
					$products = self::products_route( $callback[0]->get_namespace() );
				} catch ( Throwable $error ) {
					return $callback( $request );
				}
				return $products->get_response( $request );
			};
		}

		return $routes;
	}

	private static function products_route( string $namespace ): Products {
		$container = StoreApi::container();
		$controller = $container->get( SchemaController::class );
		$schema = new class( $container->get( ExtendSchema::class ), $controller ) extends ProductSchema {
			public function get_item_response( $product ) {
				// Select the fields the app requests before building unused descriptions and attributes.
				return array(
					'id'                => $product->get_id(),
					'name'              => $this->prepare_html_response( $product->get_title() ),
					'on_sale'           => $product->is_on_sale(),
					'prices'            => (object) $this->prepare_product_price_response( $product ),
					'average_rating'    => (string) $product->get_average_rating(),
					'review_count'      => $product->get_review_count(),
					'images'            => $this->get_images( $product ),
					'brands'            => $this->get_term_list( $product, 'product_brand' ),
					'is_in_stock'       => $product->is_in_stock(),
					self::EXTENDING_KEY => $this->get_extended_data( self::IDENTIFIER, $product ),
				);
			}
		};
		$products = new Products( $controller, $schema );
		$products->set_namespace( $namespace );
		return $products;
	}
}

add_filter( 'rest_endpoints', array( MobiShop_Store_Api_Home_Cards::class, 'wrap_route' ), 90 );
