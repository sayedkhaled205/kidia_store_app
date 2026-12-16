<?php
// Offline callback tests with small Woo stubs. Never served by the plugin.
if ( PHP_SAPI !== 'cli' ) exit;
define( 'ABSPATH', __DIR__ );
define( 'KIDIA_GUIDE_URL', '/plugin/' );
define( 'KIDIA_GUIDE_VERSION', '1' );
$actions = array();
$guide = array();
$queried = 8;
$rtl = true;
$threshold = 30;
$on_product = true;
function add_action( $name, $fn, $priority = 10 ) { $GLOBALS['actions'][ $name ] = $fn; }
function remove_action( ...$args ) { $GLOBALS['removed'] = $args; }
function wp_enqueue_style( ...$args ) { $GLOBALS['style'] = $args; }
function wp_enqueue_script( ...$args ) { $GLOBALS['script'] = $args; }
function is_product() { return $GLOBALS['on_product']; }
function get_queried_object_id() { return $GLOBALS['queried']; }
function kidia_guide_read( $product ) { return $GLOBALS['guide']; }
function kidia_guide_is_size( $key ) { return $key === 'pa_المقاس'; }
function kidia_guide_is_color( $key ) { return $key === 'pa_color'; }
function is_rtl() { return $GLOBALS['rtl']; }
function esc_html( $v ) { return htmlspecialchars( $v, ENT_QUOTES ); }
function esc_attr( $v ) { return esc_html( $v ); }
function wp_json_encode( $v ) { return json_encode( $v ); }
function apply_filters( $name, $value, $product ) { return $GLOBALS['threshold']; }
function wc_variation_attribute_name( $name ) { return 'attribute_' . $name; }
function wp_get_attachment_image_url( $id, $size ) { return '/' . $id . '-' . $size . '.jpg'; }

$product = new class {
	public $queried_children = 0;
	public $variable = true;
	function get_id() { return 8; }
	function get_children() { return array( 9, 10 ); }
	function get_image_id() { return 12; }
	function is_type( $type ) { return $this->variable && $type === 'variable'; }
	function get_variation_attributes() { return array( 'pa_المقاس' => array(), 'pa_color' => array() ); }
	function get_available_variations( $mode ) {
		check( $mode === 'objects' );
		$this->queried_children++;
		$ok = new class {
			public $stock = true;
			function get_variation_attributes() { return array( 'attribute_pa_المقاس' => $this->stock ? '4Y' : '5Y' ); }
			function is_purchasable() { return true; }
			function variation_is_active() { return true; }
			function get_image_id( $context ) { return 3; }
			function is_in_stock() { return $this->stock; }
		};
		$empty = clone $ok;
		$empty->stock = false;
		return array( $ok, $empty );
	}
};

function render_hook( $name ) {
	ob_start();
	$GLOBALS['actions'][ $name ]();
	return ob_get_clean();
}
function check( $value ) {
	if ( ! $value ) throw new Exception( 'Assertion failed at line ' . debug_backtrace()[0]['line'] );
}
require dirname( __DIR__, 3 ) . '/integrations/woocommerce/kidia-size-guide/storefront.php';
$summary = 'woocommerce_single_product_summary';
$variants = 'woocommerce_before_variations_form';
check( render_hook( $summary ) === '' );
render_hook( 'wp' );
check( $removed === array( $summary, 'woocommerce_template_single_excerpt', 20 ) );
render_hook( 'wp_enqueue_scripts' );
check( $style[1] === '/plugin/storefront.css' && $script[1] === '/plugin/storefront.js' );
$guide = array(
	'unit' => 'cm',
	'columns' => array( 'عرض الصدر', '<img>' ),
	'rows' => array( array( 'size' => '4Y', 'values' => array( '27.5' ) ) ),
);
$html = render_hook( $summary );
check( str_contains( $html, 'جدول المقاسات' ) && str_contains( $html, 'عرض الصدر (سم)' ) );
check( ! str_contains( $html, '<img>' ) && str_contains( $html, '&lt;img&gt;' ) );
check( str_contains( $html, '>27.5<' ) && str_contains( $html, '>—<' ) );
$queried = 91;
check( render_hook( $summary ) === '' && render_hook( $variants ) === '' );
$queried = 8;
check( str_contains( render_hook( $variants ), 'attribute_pa_color' ) && $product->queried_children === 0 );
$threshold = 1;
preg_match( '/data-index="([^"]*)"/', render_hook( $variants ), $matches );
$index = json_decode( html_entity_decode( $matches[1] ), true );
check( $product->queried_children === 1 && count( $index['rows'] ) === 2 && count( $index['images'] ) === 1 );
check( $index['rows'][0]['available'] && ! $index['rows'][1]['available'] );
check( $index['images'][3]['thumb_src'] === '/3-woocommerce_thumbnail.jpg' );
$product->variable = false;
$rtl = false;
check( render_hook( $variants ) === '' && str_contains( render_hook( $summary ), 'Size chart' ) );
echo "PASS storefront hooks, empty data, localization, markup escaping, simple product, related products, inline and AJAX data\n";
