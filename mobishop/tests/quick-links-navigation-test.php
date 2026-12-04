<?php
/** Quick Links settings survive the PHP editor / API boundary in both directions. */
ob_start();
require __DIR__ . '/home-blocks-contract-test.php';
ob_end_clean();
$block = new MobiShop_Quick_Links_Block();
$settings = array_merge($block->get_default_settings(), [
    'items' => [['id'=>'one','image_url'=>'https://example.com/item.webp','label'=>'One','action_type'=>'category','action_value'=>'84']],
    'show_arrows'=>true, 'arrow_style'=>'rounded', 'arrow_position'=>'top', 'arrow_size'=>27.5,
    'arrow_color'=>'#123456', 'arrow_background'=>'#ABCDEF', 'show_dots'=>true,
    'auto_play'=>true, 'interval_ms'=>7200, 'loop'=>false,
]);
$keys = ['show_arrows','arrow_style','arrow_position','arrow_size','arrow_color','arrow_background','show_dots','auto_play','interval_ms','loop'];
$api = $block->build_api_data($settings);
foreach ($keys as $key) mobishop_home_assert($api[$key] === $settings[$key], 'API must retain '.$key);
$schema = require dirname(__DIR__).'/includes/schema/quick-links.php';
mobishop_home_assert($schema['defaults']['arrow_position'] === 'sides' && $block->get_default_settings()['arrow_position'] === 'sides', 'Missing position defaults to sides.');
$positionField = array_column($schema['fields'], null, 'key')['arrow_position'];
mobishop_home_assert(array_keys($positionField['options']) === ['sides','top','bottom'], 'Schema exposes exactly the three positions.');
foreach (['circle','rounded','plain'] as $style) foreach (['sides','top','bottom'] as $position) {
    $candidate = array_merge($settings, ['arrow_style'=>$style, 'arrow_position'=>$position]);
    $data = $block->build_api_data($candidate);
    mobishop_home_assert($data['arrow_style'] === $style && $data['arrow_position'] === $position, 'Style and position survive API serialization.');
    ob_start(); $block->render_settings(17, $candidate); $html = ob_get_clean();
    $dom = new DOMDocument(); @$dom->loadHTML($html); $xpath = new DOMXPath($dom);
    $select = '//*[@name="blocks[17][settings][arrow_position]"]';
    mobishop_home_assert($xpath->query($select)->length===1 && $xpath->query($select.'/option')->length===3, 'Editor renders one position selector.');
    mobishop_home_assert($xpath->query($select.'/option[@selected and @value="'.$position.'"]')->length===1, 'Editor reopens the saved position.');
    foreach (['arrow_style','arrow_position','arrow_size','arrow_color','arrow_background'] as $field) {
        mobishop_home_assert($xpath->query('//*[@name="blocks[17][settings]['.$field.']"]/ancestor::*[@data-quick-arrow-field]')->length===1, 'Arrow grouping hook retains '.$field);
    }
}
foreach (['header','',null,[],false,1] as $invalidPosition) {
    mobishop_home_assert($block->sanitize_settings(['arrow_position'=>$invalidPosition])['arrow_position']==='sides', 'Invalid position uses safe default.');
}
$legacy = $settings; unset($legacy['arrow_position']);
mobishop_home_assert($block->build_api_data($legacy)['arrow_position']==='sides', 'Legacy position omission gets sides.');
mobishop_home_assert($block->sanitize_settings([])['show_arrows']===false, 'Legacy arrows stay off.');
foreach (['show_arrows','show_dots','auto_play','loop'] as $key) {
    foreach (['', '0', 0, false] as $off) {
        $candidate = $settings; $candidate[$key] = $off;
        mobishop_home_assert($block->build_api_data($candidate)[$key] === false, $key.' must switch off');
    }
}
$limits=$block->sanitize_settings(['arrow_size'=>500,'interval_ms'=>10,'arrow_style'=>'evil','arrow_color'=>'red']);
mobishop_home_assert($limits['arrow_size']===32 && $limits['interval_ms']===2000 && $limits['arrow_style']==='circle' && $limits['arrow_color']==='#1F2933', 'Invalid input must not escape PHP boundary');
ob_start(); $block->render_settings(17, $settings); $markup = ob_get_clean();
foreach ($keys as $key) mobishop_home_assert(str_contains($markup,'blocks[17][settings]['.$key.']'), 'Editor must expose '.$key);
mobishop_home_assert(substr_count($markup,'data-quick-carousel-controls')===1, 'One navigation section');
if (isset($argv[1])) {
    ob_start(); $block->render_settings(17, $block->get_default_settings());
    file_put_contents($argv[1], ob_get_clean());
}
echo "Quick Links PHP navigation contracts passed.\n";
