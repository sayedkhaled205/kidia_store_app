<?php
/** Public product matrix regression tests; run against source or extracted release. */
declare( strict_types=1 );
define( 'ABSPATH', __DIR__ );
class WP_REST_Server { const READABLE = 'GET'; }
class WP_REST_Request extends ArrayObject {}
class WP_Error {
	public function __construct( public string $code, public string $message, public array $data ) {}
}
class WC_Product_Variable {
	public string $status = 'publish';
	public string $visibility = 'visible';
	public bool $stock = true;
	public int $reads = 0;
	public array $children = array( 5801, 5802 );
	public function get_id() { return 58; }
	public function get_status() { return $this->status; }
	public function get_catalog_visibility() { return $this->visibility; }
	public function is_in_stock() { return $this->stock; }
	public function get_children() { ++$this->reads; return $this->children; }
	public function get_variation_attributes() { ++$this->reads; return array( 'pa_%d8%a7%d9%84%d9%85%d9%82%d8%a7%d8%b3' => array( '26', '27' ) ); }
}
class WC_Product_Variation {
	public string $status = 'publish';
	public bool $visible = true;
	public bool $stock = true;
	public int $parent = 58;
	public int $reads = 0;
	public string $legacy_ean = '';
	public function __construct( public int $id, public array $attributes ) {}
	public function get_id() { return $this->id; }
	public function get_parent_id() { return $this->parent; }
	public function get_status() { return $this->status; }
	public function variation_is_visible() { return $this->visible; }
	public function is_in_stock() { return $this->stock; }
	public function is_purchasable() { return $this->stock; }
	public function get_global_unique_id( $context = 'view' ) {
		if ( 'edit' !== $context ) { throw new RuntimeException( 'Do not inherit a parent identifier.' ); }
		return 5801 === $this->id ? '0012345678905' : '';
	}
	public function get_meta( $key, $single, $context ) {
		if ( '_alg_ean' !== $key || ! $single || 'edit' !== $context ) { throw new RuntimeException( 'Do not read unrelated variant metadata.' ); }
		return $this->legacy_ean;
	}
	public function is_sold_individually() { return 5802 === $this->id; }
	public function get_max_purchase_quantity() { return 5801 === $this->id ? 2 : 1; }
	public function get_attributes() { ++$this->reads; return $this->attributes; }
	public function get_price() { ++$this->reads; return '100'; }
	public function get_regular_price() { return '100'; }
	public function get_sale_price() { return ''; }
	public int $image = 0;
	public function get_image_id( $context = 'view' ) { return $this->image ?: ( 'view' === $context ? 900 : 0 ); }
}
function wp_get_attachment_image_url( $id, $size ) {
	$GLOBALS['image_reads'][] = array( 'image', $id, $size );
	return 'https://example.com/' . $id . '-' . $size . '.jpg';
}
function get_the_title( $id ) { return 'Photo ' . $id; }
function get_post_meta( $id, $key, $single ) { return 'Photo'; }
function register_rest_route( $namespace, $path, $route ) { $GLOBALS['route'] = $route; }
function __( $text, $domain ) { return $text; }
function absint( $value ) { return abs( (int) $value ); }
function is_wp_error( $value ) { return $value instanceof WP_Error; }
function wc_get_product( $id ) {
	$GLOBALS['data_reads'][] = array( 'load-product', $id );
	return $GLOBALS['products'][$id] ?? false;
}
function _prime_post_caches( $ids, $update_term_cache = true, $update_meta_cache = true ) {
	if ( ! $update_term_cache ) {
		$GLOBALS['image_reads'][] = array( 'prime-images', $ids, $update_meta_cache );
	} else {
		$GLOBALS['data_reads'][] = array( 'prime-products', $ids );
	}
}
function get_post_field( $field, $id, $context ) { return $GLOBALS['passwords'][$id] ?? ''; }
function get_option( $name ) { return $GLOBALS['hide_stock'] ? 'yes' : 'no'; }
function apply_filters( $hook, $value, ...$args ) { return $GLOBALS['public_visibility']; }
function wp_strip_all_tags( $value ) { return strip_tags( (string) $value ); }
function sanitize_title( $value ) { return strtolower( trim( (string) $value ) ); }
function wc_attribute_label( $taxonomy, $product ) { return $taxonomy; }
function get_woocommerce_currency() { return 'EGP'; }
function get_woocommerce_currency_symbol( $currency ) { return $currency; }
function wc_get_price_decimals() { return 2; }
function wc_format_decimal( $value, $decimals ) { return number_format( (float) $value, $decimals, '.', '' ); }
class TestRestResponse extends ArrayObject {
	public array $headers = array();
	function header( $name, $value ) { $this->headers[$name] = $value; }
}
function rest_ensure_response( $value ) { return new TestRestResponse( $value ); }
function wc_get_price_to_display( $product, $args ) { return $args['price'] * ( $GLOBALS['tax_factor'] ?? 1 ); }
function check( $condition, $message ) {
	if ( ! $condition ) { throw new RuntimeException( $message ); }
	++$GLOBALS['checks'];
}
$GLOBALS['checks'] = 0;
$root = getenv( 'MOBISHOP_CONNECTOR_TEST_ROOT' ) ?: dirname( __DIR__ ) . '/source';
require $root . '/api/class-product-variation-endpoint.php';
$endpoint = new MobiShop_Product_Variation_Endpoint();
$endpoint->register_routes();
$permission = $GLOBALS['route']['permission_callback'];
check( is_callable( $permission ) && '__return_true' !== $permission, 'Route must enforce public product access.' );
$request = new WP_REST_Request( array( 'id' => 58 ) );
$parent = new WC_Product_Variable();
$one = new WC_Product_Variation( 5801, array( 'pa_%d8%a7%d9%84%d9%85%d9%82%d8%a7%d8%b3' => '26' ) );
$two = new WC_Product_Variation( 5802, array( 'pa_' => '27' ) );
$GLOBALS['products'] = array( 58 => $parent, 5801 => $one, 5802 => $two );
$GLOBALS['passwords'] = array();
$GLOBALS['hide_stock'] = false;
$GLOBALS['public_visibility'] = true;
$GLOBALS['data_reads'] = array();
$GLOBALS['image_reads'] = array();
$one->image = 901;
$image_rows = $endpoint->get_variations( $request );
check( array(
	array( 'load-product', 58 ),
	array( 'prime-products', array( 5801, 5802 ) ),
	array( 'load-product', 5801 ),
	array( 'load-product', 5802 ),
) === $GLOBALS['data_reads'], 'Prime child data once in Woo order before resolving individual variations.' );
check( array( 5801, 5802 ) === array_column( $image_rows->getArrayCopy(), 'id' ), 'Preserve the variation order.' );
check( 'https://example.com/901-full.jpg' === $image_rows[0]['image']['src'], 'Preserve explicitly assigned variation image.' );
check( null === $image_rows[1]['image'], 'Do not label an inherited parent image as this color image.' );
check( '0012345678905' === $image_rows[0]['global_unique_id'], 'Keep exact variant barcode and its leading zeros.' );
check( '' === $image_rows[1]['global_unique_id'], 'An absent variant barcode stays empty.' );
$parent->children = array( 5801 );
$GLOBALS['data_reads'] = array();
$single = $endpoint->get_variations( $request );
check( array( 5801 ) === array_column( $single->getArrayCopy(), 'id' )
	&& array( array( 'load-product', 58 ), array( 'load-product', 5801 ) ) === $GLOBALS['data_reads'],
	'A single child uses its ordinary Woo product lookup.' );
$parent->children = array( 5801, 5802 );
$one->legacy_ean = '0012345678999';
$two->legacy_ean = '0000123456789';
$legacy_rows = $endpoint->get_variations( $request );
check( '0012345678905' === $legacy_rows[0]['global_unique_id'], 'The variant core barcode has priority over legacy.' );
check( '0000123456789' === $legacy_rows[1]['global_unique_id'], 'Expose only the selected variant’s own legacy barcode.' );
check( 2 === $image_rows[0]['max_purchase_quantity'], 'Publish the variant purchase limit.' );
check( false === $image_rows[0]['sold_individually'] && true === $image_rows[1]['sold_individually'], 'Publish each variant’s own quantity restriction.' );
$deny = static function ( $label ) use ( $endpoint, $permission, $request, $parent ) {
	$before = $parent->reads;
	foreach ( array( $permission( $request ), $endpoint->get_variations( $request ) ) as $response ) {
		check( is_wp_error( $response ) && 404 === $response->data['status'] && 'mobishop_product_not_found' === $response->code, $label );
	}
	check( $before === $parent->reads, 'Denied parent must not reveal or read variation data: ' . $label );
};
foreach ( array( 'draft', 'private', 'pending', 'future', 'trash', 'auto-draft' ) as $status ) {
	$parent->status = $status;
	$deny( 'Reject ' . $status . ' regardless of user capability.' );
}
$parent->status = 'publish';
$parent->visibility = 'hidden'; $deny( 'Reject hidden parent.' );
$parent->visibility = 'visible';
$GLOBALS['passwords'][58] = 'protected'; $deny( 'Reject password-protected parent.' );
$GLOBALS['passwords'] = array();
$GLOBALS['public_visibility'] = false; $deny( 'Respect storefront visibility restriction.' );
$GLOBALS['public_visibility'] = true;
$GLOBALS['hide_stock'] = true; $parent->stock = false; $deny( 'Respect hidden out-of-stock parent.' );
$parent->stock = true; $GLOBALS['hide_stock'] = false;
foreach ( array( 'visible', 'catalog', 'search' ) as $visibility ) {
	$parent->visibility = $visibility;
	check( true === $permission( $request ), 'Allow published ' . $visibility . ' parent.' );
	$rows = $endpoint->get_variations( $request );
	check( 2 === count( $rows ), 'Public variations preserved.' );
	check( '10000' === $rows[0]['prices']['price'], 'Price contract preserved.' );
	check( $rows[0]['attributes'][0]['taxonomy'] === $rows[1]['attributes'][0]['taxonomy'], 'Repair Arabic attribute key from parent.' );
}
foreach ( array( 'draft', 'private', 'pending', 'future', 'trash' ) as $status ) {
	$two->status = $status; $before = $two->reads;
	check( 1 === count( $endpoint->get_variations( $request ) ), 'Exclude nonpublic child ' . $status );
	check( $before === $two->reads, 'Do not read protected child payload.' );
}
$two->status = 'publish';
$two->parent = 99; check( 1 === count( $endpoint->get_variations( $request ) ), 'Reject foreign child.' );
$two->parent = 58;
$GLOBALS['passwords'][5802] = 'protected'; check( 1 === count( $endpoint->get_variations( $request ) ), 'Reject password-protected child.' );
$GLOBALS['passwords'] = array();
$two->visible = false; check( 1 === count( $endpoint->get_variations( $request ) ), 'Respect variation visibility.' );
$two->visible = true; $two->stock = false;
$rows = $endpoint->get_variations( $request );
check( 2 === count( $rows ) && false === $rows[1]['is_in_stock'], 'Keep stock flags when out-of-stock display is enabled.' );
$GLOBALS['hide_stock'] = true;
check( 1 === count( $endpoint->get_variations( $request ) ), 'Respect hidden out-of-stock child.' );
$GLOBALS['tax_factor'] = 1.2;
$rows = $endpoint->get_variations( $request );
check( '12000' === $rows[0]['prices']['price'], 'Variation matches shop tax-inclusive display.' );
check( 'no-store, private' === $rows->headers['Cache-Control'], 'Contextual variation response must not be cached.' );
$two->stock = true;
$two->image = 902;
$duplicate_photo = new WC_Product_Variation( 5803, array( 'pa_' => '27' ) );
$duplicate_photo->image = 901;
$private_photo = new WC_Product_Variation( 5804, array( 'pa_' => '27' ) );
$private_photo->status = 'private';
$private_photo->image = 903;
$parent->children = array( 5801, 5804, 5803, 5802 );
$GLOBALS['products'][5803] = $duplicate_photo;
$GLOBALS['products'][5804] = $private_photo;
$GLOBALS['image_reads'] = array();
$batched = $endpoint->get_variations( $request );
check( array( 5801, 5803, 5802 ) === array_column( $batched->getArrayCopy(), 'id' ), 'Keep Woo child order and omit the private child.' );
check( $batched[0]['image'] === $batched[1]['image'] && $batched[1]['image'] !== $batched[2]['image'], 'Preserve explicit shared and unique photos.' );
check(
	array(
		array( 'prime-images', array( 901, 902 ), true ),
		array( 'image', 901, 'full' ),
		array( 'image', 901, 'woocommerce_thumbnail' ),
		array( 'image', 901, 'full' ),
		array( 'image', 901, 'woocommerce_thumbnail' ),
		array( 'image', 902, 'full' ),
		array( 'image', 902, 'woocommerce_thumbnail' ),
	) === $GLOBALS['image_reads'],
	'Prime visible distinct explicit images and metadata once, before formatting. Do not read private or inherited images.'
);
unset( $GLOBALS['products'][58] ); $deny( 'Missing product uses the same 404.' );
$GLOBALS['products'][58] = new stdClass(); $deny( 'Non-variable product uses the same 404.' );
echo 'PASS: ' . $GLOBALS['checks'] . " public variation access assertions.\n";
