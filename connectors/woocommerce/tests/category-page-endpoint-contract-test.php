<?php
/** Category page endpoint contract test. */
declare( strict_types=1 );
define( 'ABSPATH', __DIR__ );

$GLOBALS['routes'] = array();
$GLOBALS['image_reads'] = array();
$GLOBALS['term_reads'] = array();
$GLOBALS['settings'] = array(
	'version' => 2,
	'enabled' => true,
	'general' => array( 'category_layout' => 'compact_grid', 'grid_columns' => 4, 'card_radius' => 20, 'card_gap' => 12, 'show_arrow' => false, 'image_size' => 80, 'image_shape' => 'circle', 'font_size' => 18 ),
	'categories' => array(
		1 => array( 'order' => 1, 'hidden' => false, 'image_id' => 0, 'name' => '' ),
		2 => array( 'order' => 0, 'hidden' => false, 'image_id' => 99, 'name' => 'App First Root' ),
		3 => array( 'order' => 0, 'hidden' => true, 'image_id' => 0, 'name' => '' ),
	),
);

class WP_REST_Server { public const READABLE = 'GET'; }
class WP_REST_Request {
	public function __construct( private array $params ) {}
	public function get_param( string $key ) { return $this->params[ $key ] ?? null; }
}
class WP_REST_Response {
	public array $headers = array();
	public function __construct( public $data, public int $status = 200 ) {}
	public function header( string $name, string $value ): void { $this->headers[ $name ] = $value; }
}
class WP_Error {}
class WP_Term {
	public function __construct( public int $term_id, public string $name, public string $slug, public int $parent, public int $count = 1, public string $description = '' ) {}
}
function add_action( string $hook, $callback ): void {}
function register_rest_route( string $namespace, string $route, array $definition ): void { $GLOBALS['routes'][ $namespace . $route ] = $definition; }
function taxonomy_exists( string $taxonomy ): bool { return 'product_cat' === $taxonomy; }
function get_terms( array $args ): array|WP_Error {
	if ( ! empty( $GLOBALS['category_query_error'] ) ) return new WP_Error();
	return array(
		new WP_Term( 1, 'Second root', 'second', 0 ),
		new WP_Term( 2, 'First root', 'first', 0 ),
		new WP_Term( 3, 'Hidden child', 'hidden', 2 ),
		new WP_Term( 4, 'Visible child', 'visible', 2 ),
		new WP_Term( 5, 'Hidden grandchild', 'hidden-descendant', 3 ),
		new WP_Term( 6, 'Another child', 'another', 1 ),
	);
}
function is_wp_error( $value ): bool { return $value instanceof WP_Error; }
function get_option( string $name, $default ) { return $GLOBALS['settings']; }
function absint( $value ): int { return abs( (int) $value ); }
function sanitize_key( $value ): string { return preg_replace( '/[^a-z0-9_\-]/', '', strtolower( (string) $value ) ) ?: ''; }
function sanitize_text_field( $value ): string { return trim( strip_tags( (string) $value ) ); }
function sanitize_hex_color( $value ) { return preg_match( '/^#[0-9A-Fa-f]{6}$/', (string) $value ) ? strtoupper( (string) $value ) : null; }
function get_term_meta( int $id, string $key, bool $single ) {
	$GLOBALS['term_reads'][] = $id;
	return array( 1 => 101, 4 => 104, 5 => 105, 6 => 101 )[ $id ] ?? 0;
}
function _prime_post_caches( array $ids, bool $update_term_cache, bool $update_meta_cache ): void {
	$GLOBALS['image_reads'][] = array( 'prime', $ids, $update_term_cache, $update_meta_cache );
}
function wp_get_attachment_image_url( int $id, string $size ) {
	$GLOBALS['image_reads'][] = array( 'image', $id, $size );
	if ( 99 === $id ) return 'https://example.com/' . $size . '.jpg';
	if ( 104 === $id && 'thumbnail' === $size ) return false;
	return 'https://example.com/' . $id . '-' . $size . '.jpg';
}
function get_post_meta( int $id, string $key, bool $single ) { return 'Override'; }
function get_term_link( WP_Term $term ) { return 'https://example.com/' . $term->slug; }

$root = getenv( 'MOBISHOP_CONNECTOR_TEST_ROOT' ) ?: dirname( __DIR__ ) . '/source';
require $root . '/includes/class-mobishop-category-page-store.php';
require $root . '/api/class-category-page-endpoint.php';
$endpoint = new MobiShop_Category_Page_Endpoint();
$endpoint->register_routes();
assert( isset( $GLOBALS['routes']['mobishop/v1/category-page'] ) );
$response = $endpoint->get_categories( new WP_REST_Request( array( 'page' => 1, 'per_page' => 100 ) ) );
assert( array_column( $response->data, 'id' ) === array( 2, 4, 1, 6 ) );
assert( 'https://example.com/full.jpg' === $response->data[0]['image']['src'] );
assert( 'App First Root' === $response->data[0]['name'] );
assert( 'circle' === $response->data[0]['presentation']['image_shape'] );
assert( 80 === $response->data[0]['presentation']['image_size'] );
assert( 18 === $response->data[0]['presentation']['image_radius'] );
assert( 10 === $response->data[0]['presentation']['image_text_gap'] );
assert( 18 === $response->data[0]['presentation']['font_size'] );
assert( 'compact_grid' === $response->data[0]['presentation']['category_layout'] );
assert( 4 === $response->data[0]['presentation']['grid_columns'] );
assert( 20 === $response->data[0]['presentation']['card_radius'] );
assert( 12 === $response->data[0]['presentation']['card_gap'] );
assert( false === $response->data[0]['presentation']['show_arrow'] );
assert( '4' === $response->headers['X-WP-Total'] );
assert( $response->data[1]['image']['src'] === $response->data[1]['image']['thumbnail'] );
assert( $response->data[2]['image'] === $response->data[3]['image'] );
assert( array( 'prime', array( 99, 104, 101 ), false, true ) === $GLOBALS['image_reads'][0] );
$GLOBALS['image_reads'] = array();
$GLOBALS['term_reads'] = array();
$page1 = $endpoint->get_categories( new WP_REST_Request( array( 'page' => 1, 'per_page' => 2 ) ) );
assert( array_slice( $response->data, 0, 2 ) === $page1->data );
assert( '4' === $page1->headers['X-WP-Total'] && '2' === $page1->headers['X-WP-TotalPages'] );
assert( array( 4 ) === $GLOBALS['term_reads'] );
assert( array(
	array( 'prime', array( 99, 104 ), false, true ),
	array( 'image', 99, 'full' ),
	array( 'image', 99, 'thumbnail' ),
	array( 'image', 104, 'full' ),
	array( 'image', 104, 'thumbnail' ),
) === $GLOBALS['image_reads'] );
$GLOBALS['image_reads'] = array();
$GLOBALS['term_reads'] = array();
$page2 = $endpoint->get_categories( new WP_REST_Request( array( 'page' => 2, 'per_page' => 2 ) ) );
assert( array_slice( $response->data, 2, 2 ) === $page2->data );
assert( array( 1, 6 ) === $GLOBALS['term_reads'] );
assert( array( 'image', 101, 'full' ) === $GLOBALS['image_reads'][0] );
$GLOBALS['image_reads'] = array();
$GLOBALS['term_reads'] = array();
$empty = $endpoint->get_categories( new WP_REST_Request( array( 'page' => 3, 'per_page' => 2 ) ) );
assert( array() === $empty->data && '4' === $empty->headers['X-WP-Total'] );
assert( array() === $GLOBALS['term_reads'] && array() === $GLOBALS['image_reads'] );
$GLOBALS['settings']['enabled'] = false;
$disabled = $endpoint->get_categories( new WP_REST_Request( array( 'page' => 1, 'per_page' => 2 ) ) );
assert( array() === $disabled->data && '0' === $disabled->headers['X-WP-Total'] );
$GLOBALS['category_query_error'] = true;
$error = $endpoint->get_categories( new WP_REST_Request( array( 'page' => 1, 'per_page' => 2 ) ) );
assert( array() === $error->data && 200 === $error->status );
echo "category-page-endpoint-contract-test: ok\n";
