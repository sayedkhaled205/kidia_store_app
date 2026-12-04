<?php
/** Home-only Product Grid arrow controls preserve the canonical Catalog fields. */
declare(strict_types=1);
require __DIR__ . '/catalog-product-grid-reuse-test.php';
$initial = $checks;
$navigation = [
    'show_arrows' => false, 'arrow_style' => 'circle', 'arrow_position' => 'sides',
    'arrow_size' => 22, 'arrow_color' => '#1F2933', 'arrow_background' => '#FFFFFF',
];
$homeFields = array_column($home['fields'], null, 'key');
foreach ($navigation as $key => $default) {
    check($schema['defaults'][$key] === $default, 'Home default retained: '.$key);
    check(!in_array($key, $catalog_keys, true), 'Navigation does not enter Catalog schema: '.$key);
    check(isset($homeFields[$key]), 'One canonical Home control: '.$key);
}
$legacy = $block->sanitize_settings(['layout' => 'carousel']);
foreach ($navigation as $key => $default) check(!array_key_exists($key, $legacy), 'Legacy read does not add navigation: '.$key);
$canonical = $block->sanitize_settings(['products_per_page'=>12]);
foreach ($navigation as $key => $default) check($canonical[$key] == $default, 'New canonical row has a safe default: '.$key);
check(array_keys($homeFields['arrow_position']['options']) === ['sides','top','bottom'], 'Home offers every arrow position.');
check($homeFields['show_arrows']['label'] === 'Show arrows', 'Arrow toggle uses the concise label.');
foreach (['circle', 'rounded', 'plain'] as $style) foreach (['sides', 'top', 'bottom'] as $position) {
    $raw = array_merge($custom, ['show_arrows' => true, 'arrow_style' => $style, 'arrow_position' => $position, 'arrow_size' => 27.5, 'arrow_color' => '#123', 'arrow_background' => '#FEDCBA']);
    $clean = $block->sanitize_settings($raw);
    check($clean['show_arrows'] && $clean['arrow_style'] === $style && $clean['arrow_position'] === $position, 'Saved navigation enum choices retained.');
    check($clean['arrow_size'] === 27.5 && $clean['arrow_color'] === '#123' && $clean['arrow_background'] === '#FEDCBA', 'Fractional size and colors retained.');
    $data = $block->build_api_data($raw);
    foreach (array_keys($navigation) as $key) check($data[$key] === $clean[$key], 'Navigation reaches API data: '.$key);
    foreach (array_keys($navigation) as $key) check(!array_key_exists($key, $data['catalog_settings']), 'Catalog payload remains canonical: '.$key);
    ob_start(); $block->render_settings(17, $raw); $positionMarkup=ob_get_clean();
    check(fields_dom($positionMarkup)->query('//*[@name="blocks[17][settings][arrow_position]"]/option[@selected and @value="'.$position.'"]')->length===1, 'Saved position reopens in shared editor.');
}
foreach (['', '0', 0, false] as $off) check($block->sanitize_settings(array_merge($custom,['show_arrows'=>$off]))['show_arrows']===false, 'False arrow toggle survives canonical save.');
foreach (['header','',null,[],false,1] as $position) check($block->sanitize_settings(array_merge($custom,['arrow_position'=>$position]))['arrow_position']==='sides', 'Invalid position uses safe sides default.');
foreach ([['arrow_size' => 0], ['arrow_size' => 500]] as $raw) {
    $clean = $block->sanitize_settings($raw);
    check((float) $clean['arrow_size'] === (float) ($raw['arrow_size'] === 0 ? 16 : 36), 'Arrow size follows its bounds.');
}
$invalid = $block->sanitize_settings(['arrow_style' => 'square', 'arrow_position' => 'header', 'arrow_color' => 'red', 'arrow_background' => 'javascript:x']);
foreach (['arrow_style','arrow_position','arrow_color','arrow_background'] as $key) check($invalid[$key] === $navigation[$key], 'Invalid value uses safe Home default: '.$key);
$markup = (function () use ($block, $custom) { ob_start(); $block->render_settings(17, array_merge($custom, ['show_arrows'=>true])); return ob_get_clean(); })();
$xpath = fields_dom($markup);
foreach ($navigation as $key => $default) {
    $nodes = $xpath->query('//*[@name="blocks[17][settings]['.$key.']"]');
    check($nodes->length === ($key === 'show_arrows' ? 2 : 1), 'Only one logical editor control: '.$key);
}
echo 'Product Grid navigation: '.($checks-$initial)." checks passed.\n";
