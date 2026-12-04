<?php
/** Build-time export of the existing Catalog element and its actual editor. */
declare(strict_types=1);
$argv = [];
ob_start();
require dirname(__DIR__, 2) . '/mobishop/tests/catalog-product-grid-reuse-test.php';
ob_end_clean();
$settings = $block->get_default_settings();
ob_start();
$block->render_settings(17, $settings);
$block->render_heading_translations(17, $settings);
$controls = ob_get_clean();
// The capture harness has a test identity. The normal builder identity helper
// supplies the actual merchant color before a new section is edited.
$controls = str_replace('name="blocks[17][settings][card_outline_color]"', 'data-outline-brand-default="1" name="blocks[17][settings][card_outline_color]"', $controls);
echo json_encode([
    'definition' => MobiShop_Page_Layout_Store::product_grid_definition('home'),
    'catalog_fields' => MobiShop_Page_Layout_Store::catalog_product_grid_fields(false),
    'controls' => $controls,
], JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR);
