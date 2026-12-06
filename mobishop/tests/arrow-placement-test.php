<?php
/** New placement is independent of position and legacy layout remains intact. */
ob_start();
require __DIR__ . '/quick-links-navigation-test.php';
ob_end_clean();
$links = new MobiShop_Quick_Links_Block();
$products = new MobiShop_Product_Grid_Block();
require_once dirname(__DIR__) . '/includes/class-mobishop-block-registry.php';
MobiShop_Block_Registry::register($links);
MobiShop_Block_Registry::register($products);
$checks = 0;
function placement_check($ok) { global $checks; if (!$ok) throw new RuntimeException('Arrow placement regression'); $checks++; }
foreach ([$links, $products] as $element) {
    foreach (['sides','top','bottom'] as $position) {
        $raw = ['arrow_position'=>$position,'show_arrows'=>true,'products_per_page'=>12,'items'=>[['id'=>'x','image_url'=>'https://example.com/a.webp','label'=>'A']]];
        $fallback = $position === 'sides' ? 'inside' : 'outside';
        placement_check($element->sanitize_settings($raw)['arrow_placement'] === $fallback);
        placement_check($element->get_instance_default_settings($raw)['arrow_placement'] === $fallback);
        $api = $element->build_api_block(['id'=>'legacy','enabled'=>true,'settings'=>$raw]);
        placement_check($api['data']['arrow_placement'] === $fallback);
        $defaults = MobiShop_Block_Registry::defaults($element->get_type(), $raw);
        placement_check($defaults['arrow_placement'] === $fallback);
        ob_start(); $element->render_settings(7,$raw); $legacy=ob_get_clean();
        $dom=new DOMDocument(); @$dom->loadHTML($legacy); $xpath=new DOMXPath($dom);
        placement_check($xpath->query('//*[@name="blocks[7][settings][arrow_placement]"]/option[@selected and @value="'.$fallback.'"]')->length===1);
        foreach (['inside','outside'] as $placement) {
            $raw['arrow_placement']=$placement;
            placement_check($element->sanitize_settings($raw)['arrow_placement']===$placement);
            placement_check($element->build_api_data($raw)['arrow_placement']===$placement);
            ob_start(); $element->render_settings(7,$raw); $html=ob_get_clean();
            @$dom->loadHTML($html); $xpath=new DOMXPath($dom);
            placement_check($xpath->query('//*[@name="blocks[7][settings][arrow_placement]"]/option')->length===2);
            placement_check($xpath->query('//*[@name="blocks[7][settings][arrow_placement]"]/option[@selected and @value="'.$placement.'"]')->length===1);
        }
    }
}
echo "Arrow placement PHP: $checks checks passed.\n";
