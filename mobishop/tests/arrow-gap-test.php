<?php
/** Optional arrow spacing must not manufacture zero for legacy records. */
ob_start();
require __DIR__ . '/quick-links-navigation-test.php';
ob_end_clean();
$checks = 0;
function gap_check(bool $ok, string $message): void { global $checks; if (!$ok) throw new RuntimeException($message); $checks++; }
foreach ([new MobiShop_Quick_Links_Block(), new MobiShop_Product_Grid_Block()] as $element) {
    $raw = ['products_per_page'=>12, 'show_arrows'=>true, 'arrow_placement'=>'outside', 'items'=>[['id'=>'a','image_url'=>'https://example.com/a.webp','label'=>'A']]];
    foreach ([0, 4.5, 24, '0', '4.5', '24'] as $value) {
        $candidate = array_merge($raw, ['arrow_gap'=>$value]);
        foreach (['inside','outside'] as $placement) foreach ([false,true] as $enabled) {
            $candidate['arrow_placement'] = $placement; $candidate['show_arrows'] = $enabled;
            gap_check($element->sanitize_settings($candidate)['arrow_gap'] === (float)$value, 'Sanitizer lost configured spacing');
            gap_check($element->build_api_data($candidate)['arrow_gap'] === (float)$value, 'API lost configured spacing');
        }
        ob_start(); $element->render_settings(17, $candidate); $html = ob_get_clean();
        $dom = new DOMDocument(); @$dom->loadHTML($html); $xpath = new DOMXPath($dom);
        $fields = $xpath->query('//*[@name="blocks[17][settings][arrow_gap]"]');
        gap_check($fields->length === 1, 'Exactly one spacing input');
        $field = $fields->item(0);
        gap_check($field->getAttribute('value') === (string)$value && $field->getAttribute('step') === 'any' && $field->getAttribute('min') === '0' && $field->getAttribute('max') === '24' && !$field->hasAttribute('required'), 'Numeric editor contract');
    }
    foreach ([null, '', false, true, [], new stdClass(), 'NaN', 'Infinity', INF, NAN, -1, 24.1, '4px'] as $value) {
        $candidate = array_merge($raw, ['arrow_gap'=>$value]);
        gap_check(!array_key_exists('arrow_gap', $element->sanitize_settings($candidate)), 'Invalid/Auto sanitizer must omit');
        gap_check(!array_key_exists('arrow_gap', $element->build_api_data($candidate)), 'Invalid/Auto API must omit');
    }
    gap_check(!array_key_exists('arrow_gap', $element->build_api_data($raw)), 'Missing preserves legacy');
    ob_start(); $element->render_settings(17, $raw); $html=ob_get_clean();
    $dom=new DOMDocument(); @$dom->loadHTML($html); $xpath=new DOMXPath($dom);
    gap_check($xpath->query('//*[@name="blocks[17][settings][arrow_gap]" and @value="" and @placeholder="Auto"]')->length===1, 'Legacy renders Auto');
}
$catalog=MobiShop_Page_Layout_Store::catalog_product_grid_fields(false);
gap_check(!in_array('arrow_gap', array_column($catalog, 'key'), true), 'Catalog contract unchanged');
echo "Arrow spacing PHP: $checks checks passed.\n";
