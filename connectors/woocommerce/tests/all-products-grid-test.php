<?php
declare(strict_types=1);
define('ABSPATH', __DIR__);
function __($value, $domain = '') { return $value; }
function sanitize_key($value) { return strtolower(preg_replace('/[^a-zA-Z0-9_-]/', '', $value)); }
function sanitize_text_field($value) { return strip_tags($value); }
function sanitize_textarea_field($value) { return strip_tags($value); }
function sanitize_hex_color($value) { return preg_match('/^#[a-fA-F0-9]{6}$/', $value) ? $value : null; }
function esc_url_raw($value) { return $value; }
function absint($value) { return abs((int) $value); }
function wp_parse_args($value, $defaults) { return array_merge($defaults, $value); }
function wc_get_products($args) { $GLOBALS['grid_query'] = $args; return []; }
function get_woocommerce_currency() { return 'USD'; }
function get_woocommerce_currency_symbol($code) { return '$'; }
require __DIR__.'/../source/includes/class-mobishop-block.php';
require $argv[1] ?? __DIR__.'/../source/includes/blocks/class-mobishop-product-grid-block.php';
$block = new MobiShop_Product_Grid_Block();
$settings = array_merge($block->get_default_settings(), ['limit' => 'all']);
$data = $block->build_api_data($settings);
if ($data['limit'] !== 'all' || $GLOBALS['grid_query']['limit'] !== 20 || $data['source'] !== 'latest') throw new RuntimeException('All must survive transport while the first request stays bounded.');
foreach ([24, 37] as $limit) {
    $settings['limit'] = $limit;
    $data = $block->build_api_data($settings);
    if ($data['limit'] !== $limit || $GLOBALS['grid_query']['limit'] !== $limit) throw new RuntimeException('An explicit count must stay finite.');
}
echo "WordPress All preservation and bounded first-page query: PASS\n";
