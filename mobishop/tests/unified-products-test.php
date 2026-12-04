<?php
ob_start();require __DIR__.'/home-blocks-contract-test.php';ob_end_clean();
$grid=new MobiShop_Product_Grid_Block();
foreach(['grid','carousel'] as $layout)foreach(['latest','featured','on_sale','best_selling','top_rated','category','manual'] as $source){
 $s=array_merge($grid->get_default_settings(),['layout'=>$layout,'item_width'=>164.5,'limit'=>8,'source'=>$source,'category_id'=>23,'product_ids'=>'3, 1, 3']);
 $clean=$grid->sanitize_settings($s);
 mobishop_home_assert($clean['layout']===$layout && $clean['item_width']===164.5,'Layout and fractional width survive');
 mobishop_home_assert($clean['source']===$source && $clean['limit']===8 && $clean['product_ids']==='3,1','Selection/count/order survives');
}
$data=$grid->build_api_data(array_merge($grid->get_default_settings(),['layout'=>'carousel','item_width'=>174.5,'limit'=>'all']));
mobishop_home_assert($data['layout']==='carousel' && $data['item_width']===174.5 && $data['limit']==='all','API includes layout and finite initial All transport');
mobishop_home_assert($grid->sanitize_settings(array_merge($grid->get_default_settings(),['source'=>'sale']))['source']==='on_sale','Legacy sale normalizes explicitly');
mobishop_home_assert($grid->sanitize_settings(array_merge($grid->get_default_settings(),['source'=>'random']))['source']==='random','Do not silently change legacy random');
$old=$grid->get_default_settings();unset($old['layout'],$old['item_width']);
$defaults=$grid->sanitize_settings($old);mobishop_home_assert($defaults['layout']==='grid' && $defaults['item_width']===168.0,'Old sections stay grid');
$invalid=$grid->sanitize_settings(array_merge($grid->get_default_settings(),['layout'=>'evil','item_width'=>1000]));mobishop_home_assert($invalid['layout']==='grid' && $invalid['item_width']===260,'Invalid values bounded');
ob_start();$grid->render_settings(17,$grid->get_default_settings());$html=ob_get_clean();
foreach(['layout','item_width','columns','source','category_id','product_ids','limit'] as $key)mobishop_home_assert(substr_count($html,'name="blocks[17][settings]['.$key.']"')===1,'Exactly one '.$key);
if(isset($argv[1]))file_put_contents($argv[1],$html);
echo "Unified product PHP contracts passed.\n";
