<?php
/** Product identifier Store API extension contract. */
declare( strict_types=1 );

namespace Automattic\WooCommerce\StoreApi\Schemas\V1 {
	final class ProductSchema {
		public const IDENTIFIER = 'product';
	}
}

namespace {
	define( 'ABSPATH', __DIR__ );
	define( 'ARRAY_A', 'ARRAY_A' );

	class WC_Product {}
	final class ProductWithBarcode extends WC_Product {
		public function __construct( private string $barcode, private mixed $legacy = '' ) {}

		public function get_global_unique_id( string $context ): string {
			if ( 'edit' !== $context ) {
				throw new \RuntimeException( 'Use the exact item barcode.' );
			}
			return $this->barcode;
		}

		public function get_meta( string $key, bool $single, string $context ): mixed {
			if ( '_alg_ean' !== $key || ! $single || 'edit' !== $context ) {
				throw new \RuntimeException( 'Only read the legacy EAN assigned to this item.' );
			}
			return $this->legacy;
		}
	}

	function __( $message, $domain ) { return $message; }
	function taxonomy_exists( $taxonomy ) { return false; }
	function woocommerce_store_api_register_endpoint_data( array $registration ): void {
		$GLOBALS['product_registration'] = $registration;
	}
	function check_product_identifier( bool $condition, string $message ): void {
		if ( ! $condition ) {
			throw new \RuntimeException( $message );
		}
	}

	$source = $argv[1] ?? dirname( __DIR__ ) . '/source';
	require $source . '/api/class-product-brand-bridge.php';
	$bridge = new \MobiShop_Product_Brand_Bridge();
	$bridge->register_store_api_data();
	$registration = $GLOBALS['product_registration'];
	check_product_identifier(
		'mobishop_cms' === $registration['namespace'] && 'product' === $registration['endpoint'],
		'Preserve the existing public product response namespace.'
	);
	$schema = ( $registration['schema_callback'] )();
	check_product_identifier(
		'string' === $schema['global_unique_id']['type'] && $schema['global_unique_id']['readonly'],
		'The product barcode must stay a read-only string.'
	);
	$callback = $registration['data_callback'];
	check_product_identifier(
		array( 'brands' => array(), 'global_unique_id' => '0012345678905' ) === $callback( new ProductWithBarcode( '0012345678905', '0012345678999' ) ),
		'Provide the exact barcode, including leading zeros, without requiring a brand.'
	);
	check_product_identifier(
		array( 'brands' => array(), 'global_unique_id' => '' ) === $callback( new ProductWithBarcode( '' ) ),
		'A product with no barcode remains empty.'
	);
	check_product_identifier(
		array( 'brands' => array(), 'global_unique_id' => '0012345678999' ) === $callback( new ProductWithBarcode( '', '0012345678999' ) ),
		'Expose the original legacy EAN including leading zeros when core is blank.'
	);
	check_product_identifier(
		array( 'brands' => array(), 'global_unique_id' => '' ) === $callback( new ProductWithBarcode( '', array( 'value' => '0012345678999' ) ) ),
		'Reject structured meta rather than converting it into a barcode.'
	);
	check_product_identifier(
		array( 'brands' => array() ) === $callback( new \WC_Product() ),
		'Keep older WooCommerce installs working.'
	);
	echo "PASS: 7 Store API product identifier assertions.\n";
}
