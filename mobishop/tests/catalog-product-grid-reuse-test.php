<?php
/** Catalog Product Grid identity, editor and Home compatibility contracts. */
declare( strict_types=1 );
define( 'ABSPATH', __DIR__ );
set_error_handler( static function ( int $severity, string $message, string $file, int $line ): never { throw new ErrorException( $message, 0, $severity, $file, $line ); } );

$checks = 0;
function check( bool $condition, string $message ): void { global $checks; ++$checks; if ( ! $condition ) { throw new RuntimeException( $message ); } }
function __( string $text, string $domain = '' ): string { return $text; }
function esc_attr( $value ): string { return htmlspecialchars( (string) $value, ENT_QUOTES | ENT_HTML5, 'UTF-8' ); }
function esc_html( $value ): string { return esc_attr( $value ); }
function esc_html_e( string $text, string $domain = '' ): void { echo esc_html( $text ); }
function esc_attr_e( string $text, string $domain = '' ): void { echo esc_attr( $text ); }
function esc_url( $value ): string { return esc_attr( esc_url_raw( $value ) ); }
function esc_url_raw( $value, $protocols = null ): string { return filter_var( (string) $value, FILTER_VALIDATE_URL ) ? (string) $value : ''; }
function checked( $checked, $current = true ): void { if ( $checked === $current ) { echo ' checked="checked"'; } }
function selected( $selected, $current = true ): void { if ( $selected === $current ) { echo ' selected="selected"'; } }
function sanitize_key( $value ): string { return preg_replace( '/[^a-z0-9_\-]/', '', strtolower( (string) $value ) ) ?: ''; }
function sanitize_text_field( $value ): string { return trim( strip_tags( (string) $value ) ); }
function sanitize_textarea_field( $value ): string { return sanitize_text_field( $value ); }
function sanitize_hex_color( $value ): string { return preg_match( '/^#(?:[0-9a-f]{3}|[0-9a-f]{6})$/i', (string) $value ) ? (string) $value : ''; }
function absint( $value ): int { return abs( (int) $value ); }
function wp_parse_args( $args, $defaults = array() ): array { return array_merge( (array) $defaults, (array) $args ); }
function wp_json_encode( $value ): string { return json_encode( $value, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR ); }
function wp_generate_uuid4(): string { return '00000000-0000-4000-8000-000000000001'; }
function wp_specialchars_decode( string $value, int $flags = ENT_QUOTES ): string { return html_entity_decode( $value, $flags ); }
function get_woocommerce_currency(): string { return 'EGP'; }
function get_woocommerce_currency_symbol( string $currency ): string { return 'EGP'; }
function wc_get_products( array $args ): array { $GLOBALS['query'] = $args; return array(); }
function wc_get_product_ids_on_sale(): array { return array( 42 ); }
function is_wp_error( $value ): bool { return false; }
function get_term( int $id, string $taxonomy ) { return new WP_Term( $id, 'category-' . $id ); }
class WP_Term { public function __construct( public int $term_id, public string $slug ) {} }
class MobiShop_Setup_Wizard { public function identity(): array { return array( 'primary_color' => '#347A89' ); } }

$plugin = dirname( __DIR__ );
require $plugin . '/includes/class-mobishop-block.php';
require $plugin . '/includes/class-mobishop-page-layout-store.php';
require $plugin . '/includes/blocks/class-mobishop-product-grid-block.php';
require $plugin . '/admin/partials/page-builder-fields.php';
$schema = require $plugin . '/includes/schema/product-grid.php';
$catalog = MobiShop_Page_Layout_Store::product_grid_definition( 'catalog' );
$home = MobiShop_Page_Layout_Store::product_grid_definition( 'home' );
$catalog_fields = MobiShop_Page_Layout_Store::catalog_product_grid_fields( false );
$catalog_keys = array_column( $catalog_fields, 'key' );
$block = new MobiShop_Product_Grid_Block();
check( $catalog['id'] === $home['id'] && $home['id'] === $block->get_type(), 'One canonical product_grid identity.' );
check( $home['fields'] === $schema['fields'], 'Home schema delegates to canonical definition.' );
check( $schema['defaults'] === $block->get_default_settings(), 'No duplicated Home defaults.' );
check( count( array_column( $home['fields'], 'key' ) ) === count( array_unique( array_column( $home['fields'], 'key' ) ) ), 'No repeated Home field names.' );
check( count( array_column( $catalog['fields'], 'key' ) ) === count( array_unique( array_column( $catalog['fields'], 'key' ) ) ), 'No repeated Catalog presentation fields.' );
check( ! isset( $schema['defaults']['share_style_across_app'] ), 'Global sharing toggle remains in Catalog.' );
$home_card_fields = array_values( array_filter( $home['fields'], static fn ( $field ) => in_array( $field['key'], $catalog_keys, true ) ) );
check( $home_card_fields === $catalog_fields, 'Catalog field ordering, labels, options, defaults and constraints are reused exactly.' );
$count_field = array_values( array_filter( $home['fields'], static fn ( $field ) => $field['key'] === 'limit' ) )[0];
check( array_keys( $count_field['options'] ) === array_merge( array( 'all' ), range( 1, 50 ) ), 'Count offers All and every finite value 1..50.' );
foreach ( MobiShop_Page_Layout_Store::element_definitions( 'catalog' ) as $element ) {
    if ( $element['id'] === 'product_grid' ) { check( $element === $catalog, 'Catalog registry delegates to same canonical definition, including presentation.' ); }
}

$defaults = $block->get_default_settings();
check( $defaults['price_area_background_color'] === '#FFFFFF', 'Price area background defaults to white.' );
check( mobishop_page_field_section( 'price_area_background_color' ) === 'Colors & appearance', 'Price area color is exposed as an appearance control.' );
ob_start(); mobishop_render_page_fields( 'blocks[0]', $schema['fields'], $defaults ); $price_color_html = ob_get_clean();
check( substr_count( $price_color_html, 'name="blocks[0][settings][price_area_background_color]"' ) === 1, 'One actual price area color picker is rendered.' );
$custom = array_merge( $defaults, array(
    'source' => 'manual', 'product_ids' => '42, 17, 42, 9', 'limit' => 'all',
    'layout' => 'carousel', 'item_width' => 115.5, 'card_radius' => 20, 'show_rating' => false,
    'gap' => 7, 'outer_horizontal_padding' => 13, 'top_spacing' => 9, 'image_inset' => 4,
    'image_radius' => 6, 'content_horizontal_padding' => 3, 'content_top_padding' => 8,
    'content_bottom_padding' => 11, 'price_prefix' => 'From <b>EGP</b>', 'price_size' => 18,
    'price_color' => '#123456', 'price_area_background_color' => '#E9F5F2', 'pagination_mode' => 'numbers', 'products_per_page' => 16,
    'pagination_label' => 'Next', 'pagination_size' => 40, 'pagination_radius' => 3,
    'pagination_color' => '#112233', 'pagination_text_color' => '#FFFFFF', 'pagination_spacing' => 12,
    'padding_vertical' => 6, 'padding_horizontal' => 4, 'margin_top' => 2, 'background_color' => '#eeeeee',
    'title_ar' => 'منتجات', 'title_en' => 'Products', 'subtitle_ar' => '', 'subtitle_en' => 'New',
    'quick_add_position' => 'top_start', 'product_wishlist_position' => 'bottom_end',
) );
$clean = $block->sanitize_settings( $custom );
$expected = MobiShop_Page_Layout_Store::sanitize_catalog_product_grid_settings( $custom );
check( array_intersect_key( $clean, $expected ) === $expected, 'Home uses Catalog sanitization for every Catalog setting.' );
check( $clean['product_ids'] === '42,17,9' && $clean['source'] === 'manual' && $clean['limit'] === 'all', 'Selection, order and All retained.' );
check( $clean['card_radius'] == 20 && $clean['show_rating'] === false, 'Existing appearance values retained over Catalog defaults.' );
check( $clean['item_width'] === 115.5 && $clean['layout'] === 'carousel', 'Existing horizontal geometry retained.' );
$api = $block->build_api_block( array( 'id' => 'existing_section_8', 'enabled' => true, 'settings' => $custom ) );
check( $api['id'] === 'existing_section_8' && $api['type'] === 'product_grid', 'Section identity and type unchanged.' );
check( $api['data']['catalog_settings'] === $expected, 'Full sanitized Catalog payload reaches Home data.catalog_settings.' );
check( $api['data']['catalog_settings']['price_area_background_color'] === '#E9F5F2', 'Custom price area color reaches the shared native settings.' );
check( $block->sanitize_settings( array_merge( $custom, array( 'price_area_background_color' => 'javascript:x' ) ) )['price_area_background_color'] === '#FFFFFF', 'Invalid price area colors use the default.' );
check( $api['data']['title_ar'] === 'منتجات' && $api['data']['subtitle_ar'] === '', 'Bilingual headings retain explicit blank translations.' );
check( $GLOBALS['query']['include'] === array( 42, 17, 9 ) && $GLOBALS['query']['orderby'] === 'include', 'Manual query order preserved.' );
check( $GLOBALS['query']['limit'] === 20, 'Legacy bounded All seed unchanged.' );
foreach ( array( 'columns', 'card_style', 'card_outline_color', 'card_outline_width', 'image_ratio', 'card_radius', 'show_name', 'show_price', 'show_rating', 'quick_add_enabled', 'quick_add_position', 'show_wishlist', 'product_wishlist_position' ) as $key ) {
    check( $api['data'][ $key ] === $expected[ $key ], 'Legacy flat API field retained: ' . $key );
}
foreach ( array( 'numbers', 'load_more', 'automatic', 'none' ) as $mode ) {
    $result = $block->build_api_data( array_merge( $custom, array( 'pagination_mode' => $mode ) ) );
    check( $result['catalog_settings']['pagination_mode'] === $mode, 'Pagination mode retained: ' . $mode );
}
$invalid = $block->sanitize_settings( array_merge( $custom, array( 'gap' => 999, 'price_size' => 1, 'products_per_page' => 200, 'pagination_mode' => 'bad', 'quick_add_position' => 'bad', 'price_color' => 'javascript:x' ) ) );
check( $invalid['gap'] == 32 && $invalid['price_size'] == 10 && $invalid['products_per_page'] == 48, 'Catalog numeric bounds applied.' );
check( $invalid['pagination_mode'] === 'load_more' && $invalid['quick_add_position'] === 'bottom_end' && $invalid['price_color'] === '#1F2933', 'Invalid Catalog values use original defaults.' );
foreach ( array( 'latest', 'featured', 'on_sale', 'best_selling', 'top_rated', 'category', 'manual', 'random' ) as $source ) {
    check( $block->sanitize_settings( array_merge( $defaults, array( 'source' => $source ) ) )['source'] === $source, 'Source retained: ' . $source );
}
check( $block->sanitize_settings( array_merge( $defaults, array( 'source' => 'sale' ) ) )['source'] === 'on_sale', 'Legacy sale alias retained.' );
check( $block->sanitize_settings( array_merge( $defaults, array( 'action_type' => 'external', 'action_value' => 'javascript:alert(1)' ) ) )['action_value'] === '', 'External action sanitation retained.' );

function fields_dom( string $markup ): DOMXPath {
    $document = new DOMDocument();
    $previous = libxml_use_internal_errors( true );
    $document->loadHTML( '<?xml encoding="UTF-8">' . $markup );
    libxml_clear_errors(); libxml_use_internal_errors( $previous );
    return new DOMXPath( $document );
}
ob_start(); $block->render_settings( 7, $custom ); $markup = (string) ob_get_clean();
$xpath = fields_dom( $markup );
check( ! str_contains( $markup, 'share_style_across_app' ), 'No global toggle emitted in Home.' );
check( ! str_contains( $markup, 'mobishop-unified-products' ), 'No alternate Products panel.' );
foreach ( $home['fields'] as $field ) {
    $name = 'blocks[7][settings][' . $field['key'] . ']';
    $nodes = $xpath->query( '//*[@name="' . $name . '"]' );
    $expected_count = $field['type'] === 'checkbox' ? 2 : ( $field['type'] === 'product_position' ? 4 : 1 );
    check( $nodes->length === $expected_count, 'One logical control per field: ' . $field['key'] );
    if ( $field['type'] === 'checkbox' ) { check( $nodes[0]->getAttribute( 'type' ) === 'hidden' && $nodes[0]->getAttribute( 'value' ) === '0', 'Unchecked value retained: ' . $field['key'] ); }
    if ( $field['type'] === 'product_position' ) { check( $xpath->query( '//*[@name="' . $name . '" and @checked]' )->length === 1, 'One selected visual position: ' . $field['key'] ); }
}
$live = json_decode( file_get_contents( __DIR__ . '/fixtures/catalog-product-grid-live-controls.json' ), true, 512, JSON_THROW_ON_ERROR );
foreach ( $live as $field ) {
    if ( $field['key'] === 'share_style_across_app' ) { continue; }
    $nodes = $xpath->query( '//*[@name="blocks[7][settings][' . $field['key'] . ']"]' );
    $types = array(); $options = array();
    foreach ( $nodes as $node ) {
        $types[] = strtolower( $node->nodeName ) === 'select' ? 'select-one' : $node->getAttribute( 'type' );
        foreach ( $node->getElementsByTagName( 'option' ) as $option ) { $options[] = array( 'value' => $option->getAttribute( 'value' ), 'text' => $option->textContent ); }
    }
    check( $types === ( $field['key'] === 'price_prefix' ? array( 'hidden' ) : $field['types'] ), 'Same Catalog controls, with obsolete prefix hidden: ' . $field['key'] );
    if ( isset( $field['options'] ) ) { check( $options == $field['options'], 'Same select options as captured live Catalog: ' . $field['key'] ); }
}

$prefix = $xpath->query( '//*[@name="blocks[7][settings][price_prefix]"]' );
check( $prefix->length === 1 && $prefix[0]->getAttribute( 'type' ) === 'hidden', 'Price prefix has no visible editor or duplicate input.' );
check( $prefix[0]->getAttribute( 'value' ) === $clean['price_prefix'], 'Hiding Price prefix preserves the existing sanitized saved value.' );
$prefix_fields = array_values( array_filter( $catalog_fields, static fn ( $field ) => $field['key'] === 'price_prefix' ) );
ob_start(); mobishop_render_page_fields( 'layout[elements][1]', $prefix_fields, array( 'price_prefix' => '' ) ); $prefix_only = (string) ob_get_clean();
check( ! str_contains( $prefix_only, 'mobishop-settings-section-title' ), 'Removing the last visible General field removes its empty heading.' );

// Optional baseline comparison proves moving the original renderer does not change any page controls.
if ( isset( $argv[1] ) ) {
    $baseline = rtrim( $argv[1], '/\\' );
    $old_store = file_get_contents( $baseline . '/mobishop/includes/class-mobishop-page-layout-store.php' );
    eval( str_replace( array( '<?php', 'MobiShop_Page_Layout_Store' ), array( '', 'Original_Page_Layout_Store' ), $old_store ) );
    foreach ( array_keys( MobiShop_Page_Layout_Store::pages() ) as $page ) {
        $before_definitions = Original_Page_Layout_Store::element_definitions( $page );
        // The live Catalog already permits fractional outlines such as 0.75.
        // Reconcile that one control into its shared PHP source.
        if ( 'catalog' === $page ) {
            foreach ( $before_definitions as &$definition ) {
                if ( 'product_grid' !== $definition['id'] ) { continue; }
                foreach ( $definition['fields'] as &$field ) {
                    if ( 'card_outline_width' === $field['key'] ) { $field['step'] = 'any'; }
                }
                unset( $field );
            }
            unset( $definition );
        }
        check( $before_definitions === MobiShop_Page_Layout_Store::element_definitions( $page ), 'Original page definition retained with live outline constraint: ' . $page );
    }
    $old_block_source = file_get_contents( $baseline . '/mobishop/includes/blocks/class-mobishop-product-grid-block.php' );
    eval( str_replace( 'MobiShop_Product_Grid_Block', 'Original_Product_Grid_Block', preg_replace( '/^<\?php/', '', $old_block_source ) ) );
    $old_block = new Original_Product_Grid_Block();
    $old_api = $old_block->build_api_block( array( 'id' => 'existing_section_8', 'enabled' => true, 'settings' => $custom ) );
    foreach ( $old_api['data'] as $key => $value ) {
        check( wp_json_encode( $value ) === wp_json_encode( $api['data'][ $key ] ), 'Old binary receives the identical existing field: ' . $key );
    }
    $old_page = file_get_contents( $baseline . '/mobishop/admin/pages/page-builder.php' );
    $start = strpos( $old_page, '$field_section = static function' );
    $end = strpos( $old_page, '$definition_map = array();' );
    eval( substr( $old_page, $start, $end - $start ) );
    ob_start(); $render_fields( 'layout[elements][1]', $catalog['fields'], $custom ); $before = (string) ob_get_clean();
    ob_start(); mobishop_render_page_fields( 'layout[elements][1]', $catalog['fields'], $custom ); $after = (string) ob_get_clean();
    $controls_except_prefix = static function ( string $html ): array {
        $xpath = fields_dom( $html ); $result = array();
        foreach ( $xpath->query( '//*[@name and not(contains(@name,"[price_prefix]"))]' ) as $node ) {
            $result[] = $node->C14N();
        }
        return $result;
    };
    check( $controls_except_prefix( $before ) === $controls_except_prefix( $after ), 'Original Catalog inputs remain identical except for the retired Price prefix control.' );
}
echo json_encode( array( 'passed' => $checks, 'catalog_fields' => count( $catalog['fields'] ), 'home_fields' => count( $home['fields'] ), 'baseline_checked' => isset( $argv[1] ) ), JSON_THROW_ON_ERROR ) . PHP_EOL;
