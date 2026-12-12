<?php
/** Catalog, product, wishlist and account page-builder contract test. */
declare( strict_types=1 );
define( 'ABSPATH', __DIR__ );

$GLOBALS['mobishop_page_options'] = array();
$GLOBALS['mobishop_page_routes'] = array();

class WP_REST_Server { public const READABLE = 'GET'; }
class MobiShop_Setup_Wizard { public function identity(): array { return array( 'primary_color' => '#347A89' ); } }
class WP_REST_Request {
	public function __construct( private array $params ) {}
	public function get_param( string $key ) { return $this->params[ $key ] ?? null; }
}
class WP_REST_Response {
	public array $headers = array();
	public function __construct( public $data ) {}
	public function header( string $name, string $value ): void { $this->headers[ $name ] = $value; }
}
class WP_Error {
	public function __construct( public string $code, public string $message, public array $data = array() ) {}
}

function __( string $value, string $domain = '' ): string { unset( $domain ); return $value; }
function sanitize_key( $value ): string { return preg_replace( '/[^a-z0-9_\-]/', '', strtolower( (string) $value ) ) ?: ''; }
function sanitize_text_field( $value ): string { return trim( strip_tags( (string) $value ) ); }
function sanitize_hex_color( $value ) { return preg_match( '/^#[0-9a-f]{6}$/i', (string) $value ) ? (string) $value : null; }
function esc_url_raw( $value ): string { return filter_var( (string) $value, FILTER_VALIDATE_URL ) ? (string) $value : ''; }
function wp_json_encode( $value ): string { return json_encode( $value, JSON_UNESCAPED_SLASHES ); }
function get_option( string $name, $default = false ) { return $GLOBALS['mobishop_page_options'][ $name ] ?? $default; }
function update_option( string $name, $value, bool $autoload = false ): bool { unset( $autoload ); $GLOBALS['mobishop_page_options'][ $name ] = $value; return true; }
function delete_option( string $name ): bool { $exists = array_key_exists( $name, $GLOBALS['mobishop_page_options'] ); unset( $GLOBALS['mobishop_page_options'][ $name ] ); return $exists; }
function add_action( string $hook, $callback ): void { unset( $hook, $callback ); }
function register_rest_route( string $namespace, string $route, array $definition ): void { $GLOBALS['mobishop_page_routes'][ $namespace . $route ] = $definition; }
function rest_ensure_response( $value ): WP_REST_Response { return new WP_REST_Response( $value ); }
function mobishop_page_assert( bool $condition, string $message ): void { if ( ! $condition ) throw new RuntimeException( $message ); }

require dirname( __DIR__ ) . '/includes/class-mobishop-page-layout-store.php';
require dirname( __DIR__ ) . '/api/class-page-layout-endpoint.php';

$store = new MobiShop_Page_Layout_Store();
foreach ( array( 'catalog', 'wishlist', 'product' ) as $outline_page ) {
	$outline_layout = $store->get_layout( $outline_page );
	foreach ( $outline_layout['elements'] as &$outline_element ) {
		if ( ! in_array( $outline_element['type'], array( 'product_grid', 'wishlist_grid', 'product_carousel', 'related_products' ), true ) ) { continue; }
		mobishop_page_assert( '#347A89' === $outline_element['settings']['card_outline_color'], 'Product outlines must default to the merchant brand.' );
		$outline_element['settings']['card_outline_color'] = '#DC713A';
		$outline_element['settings']['card_outline_width'] = 2.5;
		$outline_element['settings']['show_wishlist'] = true;
	}
	unset( $outline_element );
	$store->save_layout( $outline_page, $outline_layout );
	foreach ( $store->get_layout( $outline_page )['elements'] as $outline_element ) {
		if ( isset( $outline_element['settings']['card_outline_color'] ) ) {
			mobishop_page_assert( '#DC713A' === $outline_element['settings']['card_outline_color'], 'Custom outline must survive connector save and reload.' );
			mobishop_page_assert( 2.5 === $outline_element['settings']['card_outline_width'], 'Fractional outline width must survive connector save and reload.' );
			mobishop_page_assert( true === $outline_element['settings']['show_wishlist'], 'Wishlist action must survive connector save and reload.' );
		}
	}
	unset( $GLOBALS['mobishop_page_options'][ 'mobishop_page_layout_' . $outline_page ] );
}
$wishlist_default = $store->get_layout( 'wishlist' );
mobishop_page_assert( true === $wishlist_default['enabled'], 'Every legacy or default application page must remain enabled.' );
$disabled_wishlist = $wishlist_default;
$disabled_wishlist['enabled'] = '0';
$store->save_layout( 'wishlist', $disabled_wishlist );
mobishop_page_assert( false === $store->get_layout( 'wishlist' )['enabled'], 'A page-level Off value must survive save and reload without deleting its layout.' );
$disabled_wishlist['enabled'] = '1';
$store->save_layout( 'wishlist', $disabled_wishlist );
$wishlist_default = $store->get_layout( 'wishlist' );
mobishop_page_assert( true === $wishlist_default['enabled'], 'A disabled page must be restorable with its saved layout intact.' );
mobishop_page_assert( 'sign_in_required' === $wishlist_default['settings']['wishlist_access_mode'], 'Wishlist access must preserve the existing sign-in-required behavior by default.' );
mobishop_page_assert( 'products' === $wishlist_default['settings']['wishlist_preview_state'], 'Wishlist Builder must default its independent preview to the product state.' );
$wishlist_default['settings']['wishlist_access_mode'] = 'guest';
$wishlist_default['settings']['wishlist_preview_state'] = 'empty';
$store->save_layout( 'wishlist', $wishlist_default );
mobishop_page_assert( 'guest' === $store->get_layout( 'wishlist' )['settings']['wishlist_access_mode'], 'Wishlist guest mode must save and reach the public page layout.' );
mobishop_page_assert( 'empty' === $store->get_layout( 'wishlist' )['settings']['wishlist_preview_state'], 'Wishlist Empty and Product editor selection must survive save and preview requests.' );
foreach ( MobiShop_Page_Layout_Store::pages() as $page_with_elements => $_page_label ) {
	foreach ( array( MobiShop_Page_Layout_Store::header_fields(), MobiShop_Page_Layout_Store::footer_fields() ) as $chrome_fields ) {
		$chrome_keys = array_column( $chrome_fields, 'key' );
		$chrome_labels = array_column( $chrome_fields, 'label', 'key' );
		foreach ( array( 'margin_top', 'margin_bottom', 'space_up', 'space_down', 'background_color' ) as $layout_key ) {
			mobishop_page_assert( in_array( $layout_key, $chrome_keys, true ), "$page_with_elements fixed chrome must expose $layout_key." );
		}
		mobishop_page_assert( 'Merge up' === $chrome_labels['margin_top'], "$page_with_elements fixed chrome must label margin_top as Merge up." );
		mobishop_page_assert( 'Merge down' === $chrome_labels['margin_bottom'], "$page_with_elements fixed chrome must label margin_bottom as Merge down." );
	}
	foreach ( MobiShop_Page_Layout_Store::element_definitions( $page_with_elements ) as $definition ) {
		$field_keys = array_column( $definition['fields'], 'key' );
		$field_labels = array_column( $definition['fields'], 'label', 'key' );
		$element_name = $page_with_elements . '.' . $definition['id'];
		mobishop_page_assert( in_array( 'background_color', $field_keys, true ), "$element_name must expose an element background setting." );
		mobishop_page_assert( 1 === count( array_keys( $field_keys, 'background_color', true ) ), "$element_name must expose the element background exactly once." );
		foreach ( array( 'margin_top', 'margin_bottom', 'space_up', 'space_down' ) as $layout_key ) {
			mobishop_page_assert( in_array( $layout_key, $field_keys, true ), "$element_name must expose $layout_key." );
			mobishop_page_assert( 1 === count( array_keys( $field_keys, $layout_key, true ) ), "$element_name must expose $layout_key exactly once." );
		}
		mobishop_page_assert( 'Merge up' === $field_labels['margin_top'], "$element_name must label margin_top as Merge up." );
		mobishop_page_assert( 'Merge down' === $field_labels['margin_bottom'], "$element_name must label margin_bottom as Merge down." );
	}
}
$catalog_default = $store->get_layout( 'catalog' );
$catalog_ids = array_column( $catalog_default['elements'], 'id' );
$legacy_catalog = $catalog_default;
foreach ( $legacy_catalog['elements'] as &$legacy_element ) {
	unset( $legacy_element['settings']['space_up'], $legacy_element['settings']['space_down'] );
	$legacy_element['settings']['padding_vertical'] = 13;
}
unset( $legacy_element );
$GLOBALS['mobishop_page_options']['mobishop_page_layout_catalog'] = $legacy_catalog;
$migrated_catalog = $store->get_layout( 'catalog' );
foreach ( $migrated_catalog['elements'] as $migrated_element ) {
	mobishop_page_assert( 13.0 === $migrated_element['settings']['space_up'] && 13.0 === $migrated_element['settings']['space_down'], 'Legacy vertical spacing must migrate without a visual reset.' );
}
unset( $GLOBALS['mobishop_page_options']['mobishop_page_layout_catalog'] );
$catalog_default = $store->get_layout( 'catalog' );
$catalog_ids = array_column( $catalog_default['elements'], 'id' );
$catalog_grid = $catalog_default['elements'][ array_search( 'product_grid', $catalog_ids, true ) ];
mobishop_page_assert( true === $catalog_grid['settings']['quick_add_enabled'], 'Catalog Product Grid quick add must default to enabled.' );
mobishop_page_assert( false === $catalog_grid['settings']['show_wishlist'], 'Catalog Product Grid wishlist must default to hidden.' );
mobishop_page_assert( 'bottom_end' === $catalog_grid['settings']['quick_add_position'], 'Quick Add must default to the lower end corner.' );
mobishop_page_assert( 'top_end' === $catalog_grid['settings']['product_wishlist_position'], 'Wishlist must default to the upper end corner.' );
$custom_catalog = $catalog_default;
$custom_catalog['elements'][ array_search( 'product_grid', $catalog_ids, true ) ]['settings'] = array_merge(
	$catalog_grid['settings'],
	array(
		'quick_add_icon_size' => 31,
		'quick_add_background_size' => 55,
		'quick_add_icon_color' => '#123456',
		'quick_add_position' => 'top_start',
		'product_wishlist_position' => 'bottom_start',
	)
);
$store->save_layout( 'catalog', $custom_catalog );
$saved_catalog = $store->get_layout( 'catalog' );
$saved_grid = $saved_catalog['elements'][ array_search( 'product_grid', array_column( $saved_catalog['elements'], 'id' ), true ) ];
mobishop_page_assert( 31.0 === $saved_grid['settings']['quick_add_icon_size'], 'Saved Quick Add icon size must reach the public layout.' );
mobishop_page_assert( 55.0 === $saved_grid['settings']['quick_add_background_size'], 'Saved Quick Add background size must reach the public layout.' );
mobishop_page_assert( '#123456' === $saved_grid['settings']['quick_add_icon_color'], 'Saved Quick Add color must reach the public layout.' );
mobishop_page_assert( 'top_start' === $saved_grid['settings']['quick_add_position'], 'Saved Quick Add position must reach the public layout.' );
mobishop_page_assert( 'bottom_start' === $saved_grid['settings']['product_wishlist_position'], 'Saved wishlist position must reach the public layout.' );
unset( $GLOBALS['mobishop_page_options']['mobishop_page_layout_catalog'] );
$wishlist_default = $store->get_layout( 'wishlist' );
$wishlist_ids = array_column( $wishlist_default['elements'], 'id' );
$wishlist_grid = $wishlist_default['elements'][ array_search( 'wishlist_grid', $wishlist_ids, true ) ];
$wishlist_empty_index = array_search( 'empty_state', $wishlist_ids, true );
$wishlist_empty = $wishlist_default['elements'][ $wishlist_empty_index ];
mobishop_page_assert( true === $wishlist_grid['settings']['quick_add_enabled'], 'Wishlist Products quick add must default to enabled.' );
mobishop_page_assert( 'shopping' === $wishlist_empty['settings']['button_action'], 'Empty Wishlist button must preserve Continue shopping as its default action.' );
$wishlist_custom = $wishlist_default;
$wishlist_custom['elements'][ $wishlist_empty_index ]['settings']['button_action'] = 'sign_in';
$store->save_layout( 'wishlist', $wishlist_custom );
$saved_wishlist = $store->get_layout( 'wishlist' );
mobishop_page_assert( 'sign_in' === $saved_wishlist['elements'][ $wishlist_empty_index ]['settings']['button_action'], 'Empty Wishlist must save Sign in as the second allowed button action.' );
$wishlist_duplicate = $saved_wishlist['elements'][ $wishlist_empty_index ];
$wishlist_duplicate['id'] = 'empty_state__second';
$saved_wishlist['elements'][] = $wishlist_duplicate;
$store->save_layout( 'wishlist', $saved_wishlist );
$duplicated_wishlist = $store->get_layout( 'wishlist' );
$empty_instances = array_values( array_filter( $duplicated_wishlist['elements'], static fn ( array $element ): bool => 'empty_state' === ( $element['type'] ?? '' ) ) );
mobishop_page_assert( 2 === count( $empty_instances ), 'Wishlist states must preserve duplicated elements with unique IDs and a shared renderer type.' );
unset( $GLOBALS['mobishop_page_options']['mobishop_page_layout_wishlist'] );
$product_default = $store->get_layout( 'product' );
$product_ids = array_column( $product_default['elements'], 'id' );
$product_summary = $product_default['elements'][ array_search( 'product_summary', $product_ids, true ) ];
mobishop_page_assert( ! array_key_exists( 'quick_add_enabled', $product_summary['settings'] ), 'Product Information must not own the quick-add setting.' );
mobishop_page_assert( 'product_action' === $product_default['footer']['settings']['style'], 'Product Page must default to the product action footer.' );
mobishop_page_assert( 62 === $product_default['footer']['settings']['button_width_percent'], 'Product footer must expose the PatPat action width.' );
mobishop_page_assert( 56 === $product_default['footer']['settings']['button_height'], 'Product footer must expose the PatPat action height.' );
$custom_product = $product_default;
$custom_product['footer']['settings']['button_height'] = 72;
$store->save_layout( 'product', $custom_product );
$GLOBALS['mobishop_page_options']['mobishop_page_layout_catalog'] = array( 'sentinel' => 'keep' );
mobishop_page_assert( true === $store->reset_layout( 'product' ), 'Product defaults reset must remove the saved Product Page option.' );
mobishop_page_assert( 56 === $store->get_layout( 'product' )['footer']['settings']['button_height'], 'Product defaults reset must restore the canonical Product Page values.' );
mobishop_page_assert( array( 'sentinel' => 'keep' ) === $GLOBALS['mobishop_page_options']['mobishop_page_layout_catalog'], 'Product defaults reset must not alter another page option.' );
unset( $GLOBALS['mobishop_page_options']['mobishop_page_layout_catalog'] );
foreach ( array( 'button_style', 'button_shape', 'button_border_color', 'button_border_width' ) as $button_setting ) {
	mobishop_page_assert( array_key_exists( $button_setting, $product_default['footer']['settings'] ), "Product footer must expose $button_setting." );
}
$product_footer_columns = json_decode( $product_default['footer']['settings']['layout_json'], true )['rows'][0]['columns'];
mobishop_page_assert( array( 'share', 'like', 'add_to_cart' ) === array_map( static fn( array $column ): string => $column['items'][0], $product_footer_columns ), 'Product footer must default to Share, Like and Add to bag.' );
$home_default = $store->get_layout( 'home' );
mobishop_page_assert( 'MobiShop' === $home_default['header']['settings']['logo_text'], 'Header logo must expose a text fallback.' );
mobishop_page_assert( '#1F2933' === $home_default['header']['settings']['logo_text_color'], 'Header logo text must expose its own color.' );
$home_rows = json_decode( $home_default['header']['settings']['layout_json'], true )['rows'];
mobishop_page_assert( 2 === count( $home_rows ) && array( 'logo' ) === $home_rows[0]['columns'][0]['items'] && 100 === $home_rows[1]['columns'][0]['width'] && array( 'search_bar' ) === $home_rows[1]['columns'][0]['items'], 'Home header must default to the two-row percentage-column layout.' );
mobishop_page_assert( 100 === $home_default['header']['settings']['search_width_percent'], 'Home search must default to the full available width.' );
mobishop_page_assert( 8 === $home_default['header']['settings']['row_gap'], 'Home header rows must preserve the measured compact-store gap.' );
mobishop_page_assert( 120 === $home_default['header']['settings']['height'] && 56 === $home_default['header']['settings']['logo_height'], 'Home header height and logo must use the compact-store proportions.' );
mobishop_page_assert( 44 === $home_default['header']['settings']['search_height'] && 22 === $home_default['header']['settings']['search_radius'], 'Home search must use the compact-store height and pill radius.' );
$compact_rows = json_decode( $home_default['header']['settings']['compact_layout_json'], true )['rows'];
mobishop_page_assert( true === $home_default['header']['settings']['collapse_on_scroll'], 'Home header must allow the collapsed scroll header by default.' );
mobishop_page_assert( array( 'search_bar' ) === $compact_rows[0]['columns'][0]['items'] && array( 'cart' ) === $compact_rows[0]['columns'][1]['items'], 'Collapsed header must have an independently stored Search + Cart layout.' );
mobishop_page_assert( 'medium' === $home_default['header']['settings']['collapse_speed'], 'Collapsed header must default to medium transition speed.' );
mobishop_page_assert( 'smooth_compact' === $home_default['header']['settings']['collapse_transition'], 'Home must default to the smooth layout transition.' );
mobishop_page_assert( 84 === $home_default['header']['settings']['compact_search_width_percent'], 'The transition Search must default below full width.' );
mobishop_page_assert( ! array_key_exists( 'scroll_up_header', $home_default['header']['settings'] ), 'The obsolete scroll-up header choice must not be exposed.' );
foreach ( array( 'collapse_transition', 'compact_search_width_percent', 'collapse_speed', 'compact_style', 'compact_background_color', 'compact_side_margin', 'compact_radius', 'compact_border_width', 'compact_border_color', 'compact_shadow' ) as $compact_setting ) {
	mobishop_page_assert( array_key_exists( $compact_setting, $home_default['header']['settings'] ), "Collapsed header must expose $compact_setting." );
}
mobishop_page_assert( false === $home_default['footer']['settings']['hide_on_scroll'], 'Footer auto-hide must remain optional by default.' );
$GLOBALS['mobishop_page_options']['mobishop_page_layout_home'] = array(
	'version' => 2,
	'header' => array( 'enabled' => true, 'settings' => array( 'height' => 64, 'layout_json' => wp_json_encode( array( 'rows' => array() ) ) ) ),
	'footer' => array( 'enabled' => true, 'settings' => array( 'horizontal_padding' => 0 ) ),
);
$migrated_home = $store->get_layout( 'home' );
mobishop_page_assert( 64.0 === $migrated_home['header']['settings']['height'], 'Schema upgrades must preserve a saved header instead of replacing it.' );
mobishop_page_assert( 0.0 === $migrated_home['footer']['settings']['side_spacing_percent'], 'Legacy footers must receive the full-width side-spacing default.' );
unset( $GLOBALS['mobishop_page_options']['mobishop_page_layout_home'] );
foreach ( array( 'cart_icon_variant', 'search_icon_variant', 'support_icon_variant' ) as $icon_setting ) {
	mobishop_page_assert( array_key_exists( $icon_setting, $home_default['header']['settings'] ), "Header must expose $icon_setting." );
}
foreach ( array( 'show_cart_badge', 'cart_badge_shape', 'cart_badge_size', 'cart_badge_background', 'cart_badge_text_color' ) as $badge_setting ) {
	mobishop_page_assert( array_key_exists( $badge_setting, $home_default['header']['settings'] ), "Cart Settings must expose $badge_setting." );
}
foreach ( array( 'home_icon_variant', 'wishlist_icon_variant', 'account_icon_variant' ) as $icon_setting ) {
	mobishop_page_assert( array_key_exists( $icon_setting, $home_default['footer']['settings'] ), "Footer must expose $icon_setting." );
}
$catalog_default = $store->get_layout( 'catalog' );
$catalog_ids = array_column( $catalog_default['elements'], 'id' );
foreach ( $catalog_default['elements'] as $element ) {
	foreach ( array( 'margin_top', 'margin_bottom', 'padding_vertical', 'padding_horizontal', 'background_color' ) as $presentation_setting ) {
		mobishop_page_assert( array_key_exists( $presentation_setting, $element['settings'] ), "Every page element must expose $presentation_setting." );
	}
}
mobishop_page_assert( ! in_array( 'pagination', $catalog_ids, true ), 'Pagination must be a Product Grid setting, not a separate element.' );
$catalog_grid = $catalog_default['elements'][ array_search( 'product_grid', $catalog_ids, true ) ];
mobishop_page_assert( 'load_more' === $catalog_grid['settings']['pagination_mode'], 'Product Grid must expose pagination mode.' );
mobishop_page_assert( 12 === $catalog_grid['settings']['products_per_page'], 'Product Grid must expose products per page.' );
$catalog_filter = $catalog_default['elements'][ array_search( 'filter_bar', $catalog_ids, true ) ];
foreach ( array( 'filter_price', 'filter_sale', 'filter_brand', 'filter_size', 'block_width', 'block_height', 'icon_size' ) as $filter_setting ) {
	mobishop_page_assert( array_key_exists( $filter_setting, $catalog_filter['settings'] ), "Filter Bar must expose $filter_setting." );
}
$expected = array(
	'catalog' => array( 'filter_bar', 'product_grid' ),
	'product' => array( 'product_tabs', 'image_gallery', 'product_summary', 'variations', 'purchase_bar', 'description', 'reviews', 'related_products' ),
		'wishlist' => array( 'sign_in_state', 'sign_in_recommendations', 'empty_state', 'empty_recommendations', 'wishlist_grid', 'products_recommendations' ),
	'account' => array( 'account_summary', 'account_menu', 'logout_button' ),
);
foreach ( $expected as $page => $required ) {
	$layout = $store->get_layout( $page );
	mobishop_page_assert( true === $layout['header']['locked'] && true === $layout['footer']['locked'], "$page chrome must be locked." );
	$ids = array_column( $layout['elements'], 'id' );
	foreach ( $required as $id ) {
		mobishop_page_assert( in_array( $id, $ids, true ), "$page must expose $id." );
	}
	$submitted = array(
		'header' => array( 'enabled' => '1', 'settings' => array( 'title' => strtoupper( $page ) ) ),
		'elements' => array_reverse( $layout['elements'] ),
		'footer' => array( 'settings' => array( 'height' => 80 ) ),
	);
	$saved = $store->save_layout( $page, $submitted );
	mobishop_page_assert( strtoupper( $page ) === $saved['header']['settings']['title'], "$page header settings must save." );
	mobishop_page_assert( false === $saved['footer']['enabled'], "$page footer must support Hide without removal." );
	mobishop_page_assert( 80.0 === $saved['footer']['settings']['height'], "$page footer controls must save." );
	mobishop_page_assert( end( $ids ) === $saved['elements'][0]['id'], "$page element order must save." );
	$submitted['header']['settings']['title'] = strtoupper( $page ) . ' SECOND';
	$submitted['elements'][0]['settings']['__second_save_probe'] = 'ignored';
	$second_saved = $store->save_layout( $page, $submitted );
	mobishop_page_assert( strtoupper( $page ) . ' SECOND' === $second_saved['header']['settings']['title'], "$page must accept consecutive saves." );
}
$product_layout = $store->get_layout( 'product' );
$product_ids = array_column( $product_layout['elements'], 'id' );
$product_gallery = $product_layout['elements'][ array_search( 'image_gallery', $product_ids, true ) ];
mobishop_page_assert( true === $product_gallery['settings']['show_counter'], 'Product gallery must show its image counter by default.' );
mobishop_page_assert( false === $product_gallery['settings']['show_thumbnails'], 'PatPat gallery must hide thumbnails by default.' );
mobishop_page_assert( '#1D1D1D' === $product_layout['footer']['settings']['button_color'], 'Product action must use the PatPat black button.' );
mobishop_page_assert( 'Add to bag' === $product_layout['footer']['settings']['add_to_cart_label'], 'Product action must use the requested label.' );

foreach ( array( 'home', 'category' ) as $page ) {
	$layout = $store->get_layout( $page );
	mobishop_page_assert( true === $layout['header']['locked'] && true === $layout['footer']['locked'], "$page fixed chrome must exist." );
	$saved = $store->save_layout( $page, array( 'header' => array( 'enabled' => '1', 'settings' => array( 'title' => strtoupper( $page ) ) ), 'footer' => array( 'enabled' => '1' ) ) );
	mobishop_page_assert( strtoupper( $page ) === $saved['header']['settings']['title'], "$page header settings must save." );
}
mobishop_page_assert( $store->get_layout( 'home' )['header']['settings']['title'] !== $store->get_layout( 'category' )['header']['settings']['title'], 'Every page must keep independent header settings.' );

// Exercise every header/footer field through the complete save -> reload cycle.
$probe_settings = static function ( array $fields, bool $second ): array {
	$values = array();
	foreach ( $fields as $field ) {
		$key = $field['key'];
		switch ( $field['type'] ) {
			case 'checkbox': $values[ $key ] = $second ? '0' : '1'; break;
			case 'number': $values[ $key ] = $second ? (string) $field['min'] : (string) $field['max']; break;
			case 'color': $values[ $key ] = $second ? '#246B5A' : '#C84F6A'; break;
			case 'select': $options = array_keys( $field['options'] ); $values[ $key ] = (string) ( $second ? end( $options ) : reset( $options ) ); break;
			case 'json': $values[ $key ] = wp_json_encode( array( 'rows' => array( array( 'columns' => array( array( 'width' => $second ? 40 : 50, 'align' => 'left', 'items' => array( $second ? 'logo' : 'home' ) ), array( 'width' => $second ? 60 : 50, 'align' => 'right', 'items' => array( $second ? 'cart' : 'wishlist' ) ) ) ) ) ) ); break;
			case 'image': $values[ $key ] = $second ? 'https://example.com/logo-second.png' : 'https://example.com/logo-first.png'; break;
			default: $values[ $key ] = $second ? 'Second saved value' : 'First saved value';
		}
	}
	return $values;
};
foreach ( MobiShop_Page_Layout_Store::pages() as $page => $_label ) {
	$header_first = $probe_settings( MobiShop_Page_Layout_Store::header_fields(), false );
	$footer_first = $probe_settings( MobiShop_Page_Layout_Store::footer_fields(), false );
	$first = $store->save_layout( $page, array( 'header' => array( 'enabled' => '1', 'settings' => $header_first ), 'footer' => array( 'enabled' => '1', 'settings' => $footer_first ) ) );
	$reloaded_first = $store->get_layout( $page );
	foreach ( array( 'header', 'footer' ) as $part ) {
		foreach ( $first[ $part ]['settings'] as $key => $expected_value ) {
			mobishop_page_assert( $expected_value === $reloaded_first[ $part ]['settings'][ $key ], "$page $part.$key must survive save and reload." );
		}
	}
	$header_second = $probe_settings( MobiShop_Page_Layout_Store::header_fields(), true );
	$footer_second = $probe_settings( MobiShop_Page_Layout_Store::footer_fields(), true );
	$second = $store->save_layout( $page, array( 'header' => array( 'enabled' => '1', 'settings' => $header_second ), 'footer' => array( 'enabled' => '1', 'settings' => $footer_second ) ) );
	$reloaded_second = $store->get_layout( $page );
	foreach ( array( 'header', 'footer' ) as $part ) {
		foreach ( $second[ $part ]['settings'] as $key => $expected_value ) {
			mobishop_page_assert( $expected_value === $reloaded_second[ $part ]['settings'][ $key ], "$page $part.$key must survive a second consecutive save and reload." );
		}
	}
}

$endpoint = new MobiShop_Page_Layout_Endpoint();
$endpoint->register_routes();
mobishop_page_assert( isset( $GLOBALS['mobishop_page_routes']['mobishop/v1/page-layout/(?P<page>[a-z-]+)'] ), 'The public page-layout route must register.' );
$response = $endpoint->get_layout( new WP_REST_Request( array( 'page' => 'catalog', 'locale' => 'ar' ) ) );
mobishop_page_assert( $response instanceof WP_REST_Response, 'A supported page must return a REST response.' );
mobishop_page_assert( 'no-store, no-cache, must-revalidate, max-age=0' === $response->headers['Cache-Control'], 'Page layouts must never be served stale.' );
mobishop_page_assert( 'ar' === $response->data['locale'], 'The requested locale must be returned.' );
mobishop_page_assert( $endpoint->get_layout( new WP_REST_Request( array( 'page' => 'unknown' ) ) ) instanceof WP_Error, 'Unknown page builders must return 404 errors.' );

$quick_add = $store->get_layout( 'product' );
$quick_add['footer']['settings']['quick_add_layout'] = 'wishlist_button';
$store->save_layout( 'product', $quick_add );
mobishop_page_assert( 'wishlist_button' === $store->get_layout( 'product' )['footer']['settings']['quick_add_layout'], 'Quick-add footer choice must survive save and reload.' );
$quick_add['footer']['settings']['quick_add_layout'] = 'invalid';
$store->save_layout( 'product', $quick_add );
mobishop_page_assert( 'button' === $store->get_layout( 'product' )['footer']['settings']['quick_add_layout'], 'Invalid quick-add footer choice must use the existing default.' );

foreach ( array( array( '72', 72 ), array( '1', 1 ), array( 'All', 'all' ), array( '0', 4 ), array( '1.5', 4 ) ) as list( $input_count, $saved_count ) ) {
	$layout = $store->get_layout( 'wishlist' );
	foreach ( $layout['elements'] as &$element ) {
		if ( str_ends_with( $element['type'], '_recommendations' ) ) {
			$element['settings']['limit'] = $input_count;
		}
	}
	unset( $element );
	$store->save_layout( 'wishlist', $layout );
	foreach ( $store->get_layout( 'wishlist' )['elements'] as $element ) {
		if ( str_ends_with( $element['type'], '_recommendations' ) ) {
			mobishop_page_assert( $saved_count === $element['settings']['limit'], 'Recommendation count must survive save and reload without a 12-item cap.' );
		}
	}
}

$product_layout = $store->get_layout( 'product' );
$product_elements = array_column( $product_layout['elements'], 'settings', 'type' );
mobishop_page_assert( false === $product_elements['product_summary']['show_ean'], 'EAN is opt-in on an existing product layout.' );
mobishop_page_assert( true === $product_elements['product_summary']['show_brand'] && true === $product_elements['product_summary']['show_tags'], 'Existing product layouts display both brand and tags.' );
mobishop_page_assert( false === $product_elements['variations']['show_quantity'], 'Quantity below variations is opt-in on an existing product layout.' );
mobishop_page_assert( true === $product_elements['variations']['show_available_quantity'], 'Existing product layouts show available quantity by default.' );
mobishop_page_assert( '#D92D20' === $product_elements['variations']['available_quantity_color'], 'Available quantity uses the default app color.' );
foreach ( $product_layout['elements'] as &$element ) {
	if ( 'product_summary' === $element['type'] ) {
		$element['settings']['show_ean'] = '1';
		$element['settings']['show_brand'] = '0';
	} elseif ( 'variations' === $element['type'] ) {
		$element['settings']['show_quantity'] = '1';
		$element['settings']['show_available_quantity'] = '0';
		$element['settings']['available_quantity_color'] = '#2F806E';
	}
}
unset( $element );
$store->save_layout( 'product', $product_layout );
$product_elements = array_column( $store->get_layout( 'product' )['elements'], 'settings', 'type' );
mobishop_page_assert( true === $product_elements['product_summary']['show_ean'], 'EAN must save and reload.' );
mobishop_page_assert( false === $product_elements['product_summary']['show_brand'] && true === $product_elements['product_summary']['show_tags'], 'Brand and tags have independent visibility.' );
mobishop_page_assert( true === $product_elements['variations']['show_quantity'], 'Quantity below variations must save and reload.' );
mobishop_page_assert( false === $product_elements['variations']['show_available_quantity'], 'Available quantity must save independently of the quantity selector.' );
mobishop_page_assert( '#2F806E' === $product_elements['variations']['available_quantity_color'], 'Available quantity color must save and reload.' );
fwrite( STDOUT, "Page-layout contract test passed for all application pages.\n" );
