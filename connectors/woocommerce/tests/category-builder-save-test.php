<?php
/** Round-trip category edits through the central WooCommerce save and its publication receipt. */
declare(strict_types=1);
define('ABSPATH', __DIR__);

$options = [];
$available = [12, 23, 34, 45];
$queries = 0;
function check(bool $ok, string $message): void {
    if (!$ok) throw new RuntimeException($message);
}
function get_option($name, $default = false) { return $GLOBALS['options'][$name] ?? $default; }
function update_option($name, $value, $autoload = false): bool { $GLOBALS['options'][$name] = $value; return true; }
function __($s): string { return $s; }
function esc_url_raw($s): string { return (string)$s; }
function absint($n): int { return abs((int)$n); }
function sanitize_key($s): string { return preg_replace('/[^a-z0-9_-]/', '', strtolower((string)$s)); }
function sanitize_hex_color($s): string { return preg_match('/^#[0-9a-f]{6}$/i', (string)$s) ? $s : ''; }
function sanitize_text_field($s): string { return trim(strip_tags((string)$s)); }
function wp_json_encode($data): string { return json_encode($data, JSON_THROW_ON_ERROR); }
function wp_parse_args($args, $defaults = []): array { return array_merge($defaults, $args); }
function current_time($format): string { return '2026-12-17 00:00:00'; }
class WP_Error {}
function is_wp_error($error): bool { return $error instanceof WP_Error; }
function get_terms(array $args) {
    $GLOBALS['queries']++;
    check($args['taxonomy'] === 'product_cat' && $args['fields'] === 'ids' && !$args['hide_empty'], 'Include empty product categories.');
    check(!empty($args['include']), 'Never fetch an unbounded catalog.');
    if ($GLOBALS['available'] === null) return new WP_Error();
    return array_intersect($GLOBALS['available'], $args['include']);
}

$includes = dirname(__DIR__).'/source/includes/';
require $includes.'class-mobishop-category-page-store.php';
require $includes.'class-mobishop-page-layout-store.php';
require $includes.'central/kidia-builder-form-state.php';
require $includes.'central/kidia-builder-application-commit.php';

function save_categories(array $changes): array {
    $entries = array_merge([
        ['layout[enabled]', '1'], ['category_element_enabled', '1'],
        ['category_general[category_layout]', 'visual_grid'],
    ], $changes);
    $receipt = MobiShop_Central_Application_Commit::apply('category-builder', ['entries' => $entries]);
    return MobiShop_Central_Form_State::decode($receipt['state']['entries'])['categories'] ?? [];
}

$store = new MobiShop_Category_Page_Store();
$store->save_settings(['categories' => [
    12 => ['image_id'=>101, 'name'=>'Parent', 'order'=>2],
    23 => ['image_id'=>102, 'parent'=>12, 'hidden'=>true],
    34 => ['image_id'=>103, 'parent'=>23],
    56 => ['image_id'=>104],
]]);
$rows = save_categories([]);
check(array_column($rows, 'image_id') === ['101','102','103'], 'Missing controls must preserve all three levels and prune deleted categories.');
check($queries === 1, 'Validate IDs in one query.');
check($store->get_settings()['general']['category_layout'] === 'visual_grid', 'Apply general edits during a failed catalog load.');

$rows = save_categories([
    ['categories[23][order]', '4'], ['categories[34][image_id]', '105'],
    ['categories[45][image_id]', '106'], ['categories[56][image_id]', '107'],
]);
check($rows[23]['order'] === '4' && $rows[23]['hidden'] === '1' && $rows[23]['parent'] === '12' && $rows[23]['image_id'] === '102', 'Partial edits preserve omitted fields.');
check($rows[12]['image_id'] === '101' && $rows[34]['image_id'] === '105' && $rows[45]['image_id'] === '106' && !isset($rows[56]), 'Apply updates and additions only to existing terms.');

$rows = save_categories([
    ['categories[12][name]', ''], ['categories[12][image_id]', '0'],
    ['categories[23][hidden]', '1'], ['categories[23][hidden]', '0'],
    ['categories[34][hidden]', '1'],
]);
check($rows[12]['name'] === '' && $rows[12]['image_id'] === '0', 'Clear name and use website image.');
check($rows[23]['hidden'] === '0' && $rows[34]['hidden'] === '1', 'Respect checked and unchecked Show controls.');
check(save_categories([]) === $rows, 'Later saves cannot undo an explicit clear.');

$available = null;
$before = $options;
try {
    save_categories([]);
    throw new LogicException('Expected a category lookup failure.');
} catch (RuntimeException $e) {
    check($e->getMessage() === 'Unable to verify product categories.', 'Unexpected lookup failure.');
    check($options === $before, 'Do not write on a taxonomy error.');
}
$options = [];
$available = [12, 23, 34, 45];
check(save_categories([]) === [], 'No category artwork leaks to another store.');
$options = $before;
$available = [];
check(save_categories([]) === [] && $store->get_settings()['categories'] === [], 'All terms deleted is a valid empty catalog.');
echo "category-builder-save-test: ok\n";
