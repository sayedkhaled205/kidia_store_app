<?php
/** Single Store API item colour-image mappings do not change the shopping matrix. */
define( 'ABSPATH', __DIR__ );
class WP_REST_Request {
	public function __construct( public $route, public $include = null, public $method = 'GET' ) {}
	public function get_route() { return $this->route; }
	public function get_method() { return $this->method; }
	public function get_param( $key ) { return 'include' === $key ? $this->include : null; }
}
class WP_REST_Response {
	public function __construct( public $data, public $status = 200 ) {}
	public function get_data() { return $this->data; }
	public function get_status() { return $this->status; }
	public function set_data( $data ) { $this->data = $data; }
}
class WC_Product_Variable {
	public $status = 'publish';
	public $visibility = 'visible';
	public function get_status() { return $this->status; }
	public function get_catalog_visibility() { return $this->visibility; }
	public function get_children() { return array_slice( array_keys( $GLOBALS['items'] ), 1 ); }
}
class WC_Product_Variation {
	public function __construct( public $color, public $image, public $status = 'publish', public $visible = true, public $parent = 7 ) {}
	public function get_status() { return $this->status; }
	public function get_parent_id() { return $this->parent; }
	public function variation_is_visible() { return $this->visible; }
	public function get_image_id( $context ) { return 'edit' === $context ? $this->image : 901; }
	public function get_attributes() { return array( $GLOBALS['taxonomy'] => $this->color, 'pa_size' => 'green' ); }
}
function add_filter( $tag, $cb, $p, $args ) {
	if ( 'rest_request_after_callbacks' === $tag ) {
		$GLOBALS['filters'][ $p ][ implode( '::', $cb ) ] = $cb;
	}
}
function add_action() {}
function did_action() { return 0; }
function get_post_field( $field, $id ) { return $GLOBALS['passwords'][ $id ] ?? ''; }
function apply_filters() { return $GLOBALS['visible']; }
function sanitize_title( $s ) { return strtolower( str_replace( ' ', '-', $s ) ); }
function wc_get_product( $id ) { ++$GLOBALS['reads']; return $GLOBALS['items'][ $id ] ?? null; }
function _prime_post_caches( $ids ) { ++$GLOBALS['primes']; }
function check( $ok, $message ) {
	if ( ! $ok ) { throw new RuntimeException( $message ); }
	++$GLOBALS['checks'];
}
function result( $data, $route, $ids = null, $method = 'GET', $status = 200 ) {
	$response = new WP_REST_Response( $data, $status );
	$cb = reset( $GLOBALS['filters'][35] );
	return $cb( $response, null, new WP_REST_Request( $route, $ids, $method ) )->get_data();
}

$root = getenv( 'MOBISHOP_CONNECTOR_TEST_ROOT' ) ?: dirname( __DIR__ ) . '/source';
require $root . '/api/class-product-brand-bridge.php';
( new MobiShop_Product_Brand_Bridge() )->register();
$taxonomy = 'pa_color';
$visible  = true;
$reads = $checks = $primes = 0;
$passwords = array( 14 => 'protected' );
$items = array(
	7  => new WC_Product_Variable(),
	10 => new WC_Product_Variation( 'green', 901 ),
	11 => new WC_Product_Variation( 'dark orange', 902 ),
	12 => new WC_Product_Variation( 'red', 903, 'private' ),
	13 => new WC_Product_Variation( 'red', 903, 'draft' ),
	14 => new WC_Product_Variation( 'red', 903 ),
	15 => new WC_Product_Variation( 'red', 903, 'publish', false ),
	16 => new WC_Product_Variation( 'red', 903, 'publish', true, 8 ),
	17 => new WC_Product_Variation( 'red', 999 ),
	18 => new WC_Product_Variation( 'red', 0 ),
	19 => new WC_Product_Variation( '', 903 ),
	20 => new WC_Product_Variation( 'green', 903 ),
);
$color = array( 'name' => 'Color', 'taxonomy' => $taxonomy, 'has_variations' => true, 'terms' => array(
	array( 'slug' => 'green' ), array( 'slug' => 'dark-orange' ), array( 'slug' => 'red' ),
) );
$size = array_replace( $color, array( 'name' => 'Size', 'taxonomy' => 'pa_size' ) );
$item = array(
	'id' => 7, 'type' => 'variable', 'images' => array( array( 'id' => 901 ), array( 'id' => 902 ), array( 'id' => 903 ) ),
	'variations' => array( array( 'id' => 11 ) ), 'attributes' => array( $size, $color ),
);
$expected = $item;
$expected['attributes'][1]['terms'][0]['mobishop_image_id'] = 901;
$expected['attributes'][1]['terms'][1]['mobishop_image_id'] = 902;
$collection = '/wc/store/v1/products';
$route = $collection . '/7';
foreach ( array( null, array(), '7,8', array( 7, 8 ), '8' ) as $include ) {
	check( array( $item ) === result( array( $item ), $collection, $include ), 'Unrelated list untouched' );
}
check( $item === result( $item, '/mobishop/v1/products/7/variations' ), 'Public variation matrix untouched' );
check( $item === result( $item, $route, null, 'POST' ), 'Writes untouched' );
check( $item === result( $item, $route, null, 'GET', 404 ), 'Errors untouched' );
check( 0 === $reads, 'No extra reads for lists or unrelated requests' );
check( $expected === result( $item, $route ), 'Only colour IDs, never new terms or visibility, gallery and ownership enforced' );
check( 1 === $primes, 'One cache prime' );
foreach ( array( '7', array( 7 ) ) as $include ) {
	check( array( $expected ) === result( array( $item ), $collection, $include ), 'Exact builder lookup' );
}
check( $expected === result( $expected, $route ), 'Idempotent' );
// WooCommerce's Store API can provide objects for both attribute and term
// records, unlike the associative arrays in JSON-decoded fixture data.
foreach ( array( array( true, true ), array( true, false ), array( false, true ) ) as list( $as_attribute, $as_term ) ) {
	$mixed = $item;
	$mixed['images'] = array_map( static fn( $image ) => (object) $image, $mixed['images'] );
	foreach ( $mixed['attributes'] as $i => $attribute ) {
		if ( $as_term ) {
			$attribute['terms'] = array_map( static fn( $term ) => (object) $term, $attribute['terms'] );
		}
		$mixed['attributes'][ $i ] = $as_attribute ? (object) $attribute : $attribute;
	}
	$updated = result( $mixed, $route );
	$colour  = $updated['attributes'][1];
	check( is_object( $colour ) === $as_attribute, 'Preserve attribute shape' );
	check( is_object( ( (array) $colour )['terms'][0] ) === $as_term, 'Preserve term shape' );
	check( json_encode( $expected ) === json_encode( $updated ), 'Only expected gallery IDs for Woo objects' );
	check( json_encode( $item ) === json_encode( $mixed ), 'Do not mutate the source objects' );
	check( json_encode( array( $expected ) ) === json_encode( result( array( $mixed ), $collection, array( 7 ) ) ), 'Builder with Woo objects' );
}
$visible = false;
check( $item === result( $item, $route ), 'Channel exclusions' );
$visible = true;
$passwords[7] = 'protected';
check( $item === result( $item, $route ), 'Parent password' );
unset( $passwords[7] );
$items[7]->status = 'private';
check( $item === result( $item, $route ), 'Private parent' );
$items[7]->status = 'publish';
$taxonomy = 'pa_' . rawurlencode( 'اللون' );
$item['attributes'][1]['name'] = 'اللون';
$item['attributes'][1]['taxonomy'] = 'pa_اللون';
$item['attributes'][1]['terms'][0]['slug'] = rawurlencode( 'أخضر' );
$items[10]->color = 'أخضر';
check( 901 === result( $item, $route )['attributes'][1]['terms'][0]['mobishop_image_id'], 'Encoded Arabic taxonomy and term' );
echo "PASS $checks product colour image checks\n";
