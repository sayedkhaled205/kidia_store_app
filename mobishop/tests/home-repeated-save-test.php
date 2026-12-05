<?php
/** Exercise the real Home save reader and writer with a single options store. */
declare(strict_types=1);

$repo = dirname(__DIR__, 2);
$connector = $repo.'/connectors/woocommerce/source';
$plugin = $argv[1] ?? $connector;
$validator = $argv[2] ?? null;
$argv = [$argv[0], $plugin];
ob_start();
require __DIR__.'/product-brand-source-test.php';
ob_end_clean();

$GLOBALS['home_save_options'] = [];
function get_option(string $key, $default = false) { return $GLOBALS['home_save_options'][$key] ?? $default; }
function update_option(string $key, $value, bool $autoload = false): bool { $GLOBALS['home_save_options'][$key] = $value; return true; }
function current_time(string $type, bool $gmt = false): string { return '2026-12-05 00:00:00'; }
define('MOBISHOP_PATH', $plugin.'/');
require $plugin.'/includes/class-mobishop-block-registry.php';
require $plugin.'/includes/class-mobishop-layout-store.php';
require $connector.'/includes/central/kidia-builder-form-state.php';
require $connector.'/includes/central/kidia-builder-application-commit.php';
MobiShop_Block_Registry::register($grid);
if ($validator !== null) require $validator;

function add_home_form_value(array &$entries, string $key, $value): void {
    if (is_array($value)) {
        foreach ($value as $name => $item) add_home_form_value($entries, $key.'['.$name.']', $item);
        return;
    }
    $entries[] = [$key, is_bool($value) ? ($value ? '1' : '0') : (string) $value];
}

function home_save_command(array $layout, array $blocks): array {
    $entries = [
        ['action', 'mobishop_save_home_builder'],
        ['builder_page', 'home'],
        ['blocks_payload_encoding', 'base64'],
        ['blocks_payload', base64_encode(wp_json_encode($blocks))],
    ];
    add_home_form_value($entries, 'layout', $layout);
    return ['entries' => $entries];
}

function home_saved_blocks(array $state): array {
    return json_decode(base64_decode(array_column($state['entries'], 1, 0)['blocks_payload'], true), true, 512, JSON_THROW_ON_ERROR);
}

function applied_home_save(array $state, ?string $validator): array {
    if ($validator !== null) App\Services\SavedBuilderNativeDesign::validateHomeCommand($state, 'woocommerce');
    $receipt = MobiShop_Central_Application_Commit::apply('home-builder', $state);
    brand_check($receipt['ok'] && $receipt['applied'] && preg_match('/^[a-f0-9]{64}$/D', $receipt['receipt']) === 1, 'Home save emits an actual applied receipt.');
    $blocks = home_saved_blocks($receipt['state']);
    brand_check($blocks === (new MobiShop_Layout_Store)->get_runtime_layout(), 'Receipt is exactly the stored Home runtime.');
    if ($validator !== null) App\Services\SavedBuilderNativeDesign::validateScreen('home-builder', $receipt['state'], 'woocommerce');
    return $blocks;
}

$checks = 0;
$layout = (new MobiShop_Page_Layout_Store)->get_layout('home');
$settings = array_replace($grid->get_default_settings(), ['source' => 'latest', 'category_id' => 0, 'brand_id' => 0, 'show_view_all' => false]);
$block = ['id' => 'existing_grid', 'library_id' => 'existing_library', 'type' => 'product_grid',
    'name' => 'Existing grid', 'enabled' => true, 'status' => 'published', 'order' => 1, 'settings' => $settings];
$baseline = null;
foreach ([14, 10, 14] as $step => $padding) {
    // A canonical numeric zero has no corresponding option in the editor.
    // The browser serializes the selection as exactly empty after hydration.
    if ($step > 0) foreach (['category_id', 'brand_id'] as $id) $block['settings'][$id] = '';
    $block['settings']['content_top_padding'] = (string) $padding;
    $blocks = applied_home_save(home_save_command($layout, [$block]), $validator);
    brand_check(count($blocks) === 1 && $blocks[0]['id'] === 'existing_grid' && $blocks[0]['library_id'] === 'existing_library', 'Repeated save retains exactly one original block and library ID.');
    $block = $blocks[0];
    foreach (['category_id', 'brand_id'] as $id) brand_check($block['settings'][$id] === 0, 'Unused '.$id.' is canonical numeric zero after every save.');
    brand_check((int) $block['settings']['content_top_padding'] === $padding, 'Each edit is persisted.');
    $unchanged = $block;
    unset($unchanged['settings']['content_top_padding']);
    $baseline ??= $unchanged;
    brand_check($unchanged === $baseline, 'All other stored settings and metadata stay exactly the same.');
}

// A selector that is still in use is not made to look valid. Controls of a
// draft/inactive block are not in use. Only the exact empty sentinel changes.
$cases = [
    ['category', '83', '', true, 'published', '83', 0],
    ['brand', '', '7', true, 'published', 0, '7'],
    ['category', '', '', true, 'published', '', 0],
    ['brand', '', '', true, 'published', 0, ''],
    ['category', '', '', false, 'published', 0, 0],
    ['brand', '', '', true, 'draft', 0, 0],
    ['latest', 'NaN', 'null', true, 'published', 'NaN', 'null'],
    ['latest', null, false, true, 'published', null, false],
    ['latest', '0', -1, true, 'published', '0', -1],
    ['unknown', '', '', true, 'published', '', ''],
];
foreach ($cases as [$source, $category, $brand, $enabled, $status, $wantCategory, $wantBrand]) {
    $commandBlock = array_replace($block, ['enabled' => $enabled, 'status' => $status]);
    $commandBlock['settings'] = array_replace($block['settings'], ['source' => $source, 'category_id' => $category, 'brand_id' => $brand]);
    // Exercise the adapter directly for deliberately invalid values that
    // the central preflight refuses before sending to WordPress.
    $item = applied_home_save(home_save_command($layout, [$commandBlock]), null)[0];
    brand_check($item['settings']['category_id'] === $wantCategory && $item['settings']['brand_id'] === $wantBrand, 'Selectors preserve their exact validation semantics.');
    brand_check($item['settings']['source'] === $source && $item['status'] === $status && $item['enabled'] === $enabled, 'Source and publication settings do not change.');
}
echo json_encode(['passed' => $checks, 'consecutive_saves' => 3, 'selector_cases' => count($cases),
    'central_validator_checked' => $validator !== null, 'network_requests' => 0, 'database_writes' => 0], JSON_THROW_ON_ERROR).PHP_EOL;
