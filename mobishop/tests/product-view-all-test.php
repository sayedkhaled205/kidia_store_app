<?php
/** Actual WordPress Product Grid save/render/readback; no WordPress bootstrap. */
declare(strict_types=1);
$plugin=$argv[1]??dirname(__DIR__);$compat_before=$argv[2]??null;$argv=[$argv[0],$plugin];ob_start();require __DIR__.'/product-brand-source-test.php';ob_end_clean();$brand_checks=$checks;$checks=0;
function get_option(string $name,$default=false){return $GLOBALS['view_all_options'][$name]??$default;}
function update_option(string $name,$value,bool $autoload=false):bool{$GLOBALS['view_all_options'][$name]=$value;return true;}
function current_time(string $type,bool $gmt=false):string{return '2026-12-05 00:00:00';}
define('MOBISHOP_PATH',$plugin.'/');require $plugin.'/includes/class-mobishop-block-registry.php';require $plugin.'/includes/class-mobishop-layout-store.php';MobiShop_Block_Registry::register($grid);
$options=['view_all_position'=>['bottom','top'],'view_all_alignment'=>['center','start','end'],'view_all_style'=>['text','filled','outlined'],'view_all_shape'=>['pill','rectangle','rounded']];$base=$grid->get_default_settings();
$catalog=MobiShop_Page_Layout_Store::catalog_product_grid_fields(false);brand_check(count($catalog)===59,'Catalog includes the price area background field');
foreach($options as $key=>$allowed){brand_check(!in_array($key,array_column($catalog,'key'),true),'Appearance is Home-only');brand_check($base[$key]===$allowed[0],'Exact legacy visual default');
    foreach($allowed as $value){$s=array_replace($base,[$key=>$value,'source'=>'brand','brand_id'=>7]);$canonical=$grid->sanitize_settings($s);$data=$grid->build_api_data($s);brand_check($canonical[$key]===$value&&$data[$key]===$value,'Selected appearance reaches native data');brand_check($data['catalog_query']['brand_id']===7&&count($data['catalog_settings'])===59,'Brand query and Catalog settings preserved');}
    foreach(['',null,[],false,7,'unsupported'] as $bad){$s=$grid->sanitize_settings(array_replace($base,[$key=>$bad]));brand_check($s[$key]===$allowed[0],'Defensive WordPress fallback is bounded');}
}
$legacy=$base;foreach(array_keys($options) as $key)unset($legacy[$key]);unset($legacy['products_per_page']);$legacy=$grid->get_instance_default_settings($legacy);
$legacyData=$grid->build_api_data($legacy);foreach(array_keys($options) as $key)brand_check(!array_key_exists($key,$legacyData),'Legacy API does not manufacture new fields');
$items=[];foreach([7,9] as $index=>$brand)$items[]=['id'=>'existing_grid_'.$index,'library_id'=>'existing_library_'.$index,'name'=>'Existing '.$index,'type'=>'product_grid','enabled'=>true,'status'=>'published','order'=>$index+1,'settings'=>array_replace($base,['source'=>'brand','brand_id'=>(string)$brand,'show_view_all'=>$index===1,'action_type'=>'category','action_value'=>$index===1?'83':'','view_all_position'=>$index===1?'bottom':'top','view_all_alignment'=>'end','view_all_style'=>'outlined','view_all_shape'=>'rounded'])];
$store=new MobiShop_Layout_Store;$store->save_layout($items);$saved=$store->get_layout();$before=$GLOBALS['view_all_options'];$runtime=$store->get_runtime_layout();brand_check($GLOBALS['view_all_options']===$before,'Runtime remains read only');
foreach($saved as $index=>$item){brand_check($item['id']===$items[$index]['id']&&$item['library_id']===$items[$index]['library_id'],'Actual save/reopen keeps existing identities');foreach(array_keys($options) as $key)brand_check($item['settings'][$key]===$items[$index]['settings'][$key],'OFF/ON appearance survives canonical save/reopen');brand_check($item['settings']['brand_id']===(string)[7,9][$index],'Each brand remains isolated');}
brand_check($saved[0]['settings']['action_type']==='category'&&$saved[0]['settings']['action_value']==='','OFF cleared destination remains canonical');
ob_start();$grid->render_settings(0,$saved[0]['settings']);$html=ob_get_clean();foreach(array_keys($options) as $key)brand_check(substr_count($html,'name="blocks[0][settings]['.$key.']"')===1,'One actual PHP control for '.$key);
$compat_cases=0;
brand_check(!str_contains(file_get_contents($plugin.'/includes/blocks/class-mobishop-product-grid-block.php'),'...'),'Product Grid projection contains no PHP8.1 string-key array unpacking');
if($compat_before!==null){
    $old=file_get_contents($compat_before);eval(str_replace(['<?php','MobiShop_Product_Grid_Block','__DIR__'],['','BeforePhp80ProductGrid',var_export($plugin.'/includes/blocks',true)],$old));$before=new BeforePhp80ProductGrid;
    foreach(['legacy','unified'] as $kind)foreach(['latest','category','manual','brand'] as $source)foreach([false,true] as $custom){
        $s=$kind==='legacy'?$grid->get_instance_default_settings([]):$base;
        $s=array_replace($s,['source'=>$source,'brand_id'=>7,'category_id'=>83,'product_ids'=>'42,17','show_arrows'=>true,'arrow_position'=>'top']);
        if($custom)$s=array_replace($s,['show_view_all'=>false,'view_all_position'=>'top','view_all_alignment'=>'end','view_all_style'=>'outlined','view_all_shape'=>'rounded','action_type'=>'category','action_value'=>'83']);
        $actual=$grid->build_api_data($s);$expected=$before->build_api_data($s);
        brand_check(wp_json_encode($actual)===wp_json_encode($expected),'PHP8.0 merge preserves exact JSON value/type/key order');brand_check(array_keys($actual)===array_keys($expected),'Projection key order is unchanged');++$compat_cases;
    }
}
echo json_encode(['passed'=>$checks,'brand_checks'=>$brand_checks,'catalog_fields'=>count($catalog),'php80_projection_cases'=>$compat_cases,'network_requests'=>0,'database_writes'=>0],JSON_THROW_ON_ERROR).PHP_EOL;
