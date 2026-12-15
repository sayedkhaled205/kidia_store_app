<?php
/** Exercise the mobile product projection without a WordPress install. */
declare( strict_types=1 );

namespace Automattic\WooCommerce\StoreApi\Schemas {
	class ExtendSchema {}
}

namespace Automattic\WooCommerce\StoreApi {
	class SchemaController {}
	class StoreApi {
		public static bool $available = true;
		public static function container() {
			if ( ! self::$available ) { throw new \Exception( 'Container unavailable' ); }
			return new class {
				public function get( $class ) { return new $class(); }
			};
		}
	}
}

namespace Automattic\WooCommerce\StoreApi\Schemas\V1 {
	class ProductSchema {
		public const EXTENDING_KEY = 'extensions';
		public const IDENTIFIER = 'product';
		public function __construct( $extensions, $controller ) {}
		protected function prepare_html_response( $title ) { return htmlspecialchars( $title ); }
		protected function prepare_product_price_response( $product ) { return $product->prices; }
		protected function get_images( $product ) { return array( $product->get_id() ); }
		protected function get_term_list( $product, $taxonomy ) { return array( $taxonomy ); }
		protected function get_extended_data( $type, $product ) { return array( $type => $product->get_id() ); }
	}
}

namespace Automattic\WooCommerce\StoreApi\Routes\V1 {
	class Products {
		private string $namespace = 'wc/store/v1';
		public function __construct( $controller = null, private $schema = null ) {}
		public function get_namespace() { return $this->namespace; }
		public function set_namespace( $value ) { $this->namespace = $value; }
		public function get_response( $request ) {
			return $this->schema ? $this->schema->get_item_response( $request->product ) : 'original';
		}
	}
}

namespace {
	use Automattic\WooCommerce\StoreApi\Routes\V1\Products;
	use Automattic\WooCommerce\StoreApi\StoreApi;

	define( 'ABSPATH', __DIR__ );
	function add_filter( $name, $callback, $priority ) { $GLOBALS['hooks'][ $name ][ $priority ] = $callback; }
	function check_card( $ok, $label ) {
		if ( ! $ok ) { throw new RuntimeException( $label ); }
	}
	class WP_REST_Request {
		public string $channel = 'mobile';
		public string $method = 'GET';
		public string $route = '/wc/store/v1/products';
		public array $params = array(
			'context' => 'view',
			'_fields' => 'id,name,prices,images,is_in_stock,average_rating,review_count,brands,extensions',
		);
		public function __construct( public object $product ) {}
		public function get_method() { return $this->method; }
		public function get_route() { return $this->route; }
		public function get_header( $key ) { return 'X-MobiShop-Channel' === $key ? $this->channel : ''; }
		public function get_param( $key ) { return $this->params[ $key ] ?? null; }
		public function has_param( $key ) { return array_key_exists( $key, $this->params ); }
	}
	$root = getenv( 'MOBISHOP_CONNECTOR_TEST_ROOT' ) ?: dirname( __DIR__ ) . '/source';
	require $root . '/api/class-store-api-home-cards.php';
	$wrap = $GLOBALS['hooks']['rest_endpoints'][90];
	$product = new class {
		public array $prices = array( 'price' => '145', 'currency_code' => 'EUR', 'currency_minor_unit' => 2 );
		public bool $stock = true;
		public function get_id() { return 42; }
		public function get_title() { return 'A & B'; }
		public function is_on_sale() { return true; }
		public function get_average_rating() { return 4.5; }
		public function get_review_count() { return 9; }
		public function is_in_stock() { return $this->stock; }
	};
	$request = new WP_REST_Request( $product );
	$route = $request->route;
	$original = array( new Products(), 'get_response' );
	$custom = array( new class extends Products {}, 'get_response' );
	$routes = array( $route => array(
		array( 'callback' => $original, 'permission_callback' => 'permission_check' ),
		array( 'callback' => $custom ),
	) );
	check_card( $routes === $wrap( $routes ), 'Unavailable Woo version must fall back.' );
	define( 'WC_VERSION', '11.3.2' );
	$wrapped = $wrap( $routes )[ $route ];
	check_card( $custom === $wrapped[1]['callback'] && 'permission_check' === $wrapped[0]['permission_callback'], 'Custom routes and permissions must stay intact.' );
	$read = $wrapped[0]['callback'];
	$item = $read( $request );
	check_card( $item === array_replace( $item, array(
		'id' => 42, 'name' => 'A &amp; B', 'on_sale' => true, 'average_rating' => '4.5', 'review_count' => 9,
		'images' => array( 42 ), 'brands' => array( 'product_brand' ), 'is_in_stock' => true, 'extensions' => array( 'product' => 42 ),
	) ) && (array) $item['prices'] === $product->prices, 'Woo product data missing.' );
	$product->prices = array( 'price' => '91', 'currency_code' => 'JPY', 'currency_minor_unit' => 0 );
	$product->stock = false;
	$next = $read( $request );
	check_card( (array) $next['prices'] === $product->prices && ! $next['is_in_stock'], 'Price, currency and stock must be read again.' );
	foreach ( array( 'method' => 'POST', 'channel' => 'web', 'route' => '/wc/store/v1/products/42' ) as $key => $value ) {
		$other = clone $request;
		$other->$key = $value;
		check_card( 'original' === $read( $other ), "Unexpected projection for $key" );
	}
	foreach ( array( 'context' => 'edit', '_fields' => 'id,name,prices', '_embed' => true ) as $key => $value ) {
		$other = clone $request;
		$other->params[ $key ] = $value;
		check_card( 'original' === $read( $other ), "Unexpected projection for $key" );
	}
	StoreApi::$available = false;
	check_card( 'original' === $read( $request ), 'An unavailable schema must use the original Woo route.' );
	echo "PASS: scoped mobile card fields, current Woo prices, stock and extension fallbacks\n";
}
