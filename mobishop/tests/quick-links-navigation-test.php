<?php
/** Quick Links settings survive the PHP editor / API boundary in both directions. */
ob_start();
require __DIR__ . '/home-blocks-contract-test.php';
ob_end_clean();
$block = new MobiShop_Quick_Links_Block();
$settings = array_merge($block->get_default_settings(), [
    'items' => [['id'=>'one','image_url'=>'https://example.com/item.webp','label'=>'One','action_type'=>'category','action_value'=>'84']],
    'show_arrows'=>true, 'arrow_style'=>'rounded', 'arrow_size'=>27.5,
    'arrow_color'=>'#123456', 'arrow_background'=>'#ABCDEF', 'show_dots'=>true,
    'auto_play'=>true, 'interval_ms'=>7200, 'loop'=>false,
]);
$keys = ['show_arrows','arrow_style','arrow_size','arrow_color','arrow_background','show_dots','auto_play','interval_ms','loop'];
$api = $block->build_api_data($settings);
foreach ($keys as $key) mobishop_home_assert($api[$key] === $settings[$key], 'API must retain '.$key);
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
