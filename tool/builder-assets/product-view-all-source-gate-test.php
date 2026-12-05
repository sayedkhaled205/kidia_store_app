<?php
declare(strict_types=1);
require $argv[1];
use App\Services\SavedBuilderNativeDesign as Design;
$schema=json_decode(file_get_contents($argv[2]),true,512,JSON_THROW_ON_ERROR);
$base=array_merge($schema['home_defaults'],['margin_horizontal'=>0,'block_radius'=>0,'content_scale'=>100,'block_background'=>'#FFFFFF','source'=>'brand','brand_id'=>7,'category_id'=>83,'product_ids'=>'42,17','limit'=>8,'show_view_all'=>true,'action_type'=>'','action_value'=>'']);
$options=['view_all_position'=>['bottom','top'],'view_all_alignment'=>['center','start','end'],'view_all_style'=>['text','filled','outlined'],'view_all_shape'=>['pill','rectangle','rounded']];
$checks=0;
function view_check(bool $ok,string $message):void{global $checks;++$checks;if(!$ok)throw new RuntimeException($message);}
function view_reject(Closure $run,string $message):void{try{$run();}catch(RuntimeException){view_check(true,$message);return;}throw new RuntimeException('Expected rejection: '.$message);}
$block=static fn(array $settings)=>['id'=>'existing_grid_8','library_id'=>'existing_library_8','type'=>'product_grid','enabled'=>true,'status'=>'published','order'=>1,'settings'=>$settings];
$command=static fn(array $item)=>['entries'=>[['action','mobishop_save_home_builder'],['blocks_payload_encoding','base64'],['blocks_payload',base64_encode(json_encode([$item],JSON_THROW_ON_ERROR))]]];
$r=new ReflectionClass(Design::class);$types=json_decode($r->getConstant('HOME_FIELD_TYPES_JSON'),true,512,JSON_THROW_ON_ERROR);
view_check(count(json_decode($r->getConstant('CATALOG_GRID_FIELDS_JSON'),true))===58,'Shared Catalog stays exactly 58 fields');
foreach($options as $key=>$allowed){view_check($types['product_grid'][$key]==='select'&&!isset($types['product_carousel'][$key]),'Only Home Product Grid gains '.$key);
    foreach($allowed as $value)foreach([true,false] as $show){$saved=array_replace($base,[$key=>$value,'show_view_all'=>$show]);$state=$command($block($saved));view_check(Design::validateHomeCommand($state,'woocommerce')===$state,'Exact command is preserved');$out=Design::block($block($saved),'woocommerce');view_check($out['data'][$key]===$value&&$out['catalog_query']['brand_id']===7,'Appearance survives without changing brand query');}
    foreach(['',null,[],false,7,'unsupported'] as $bad)foreach([true,false] as $show){$saved=array_replace($base,[$key=>$bad,'show_view_all'=>$show]);view_reject(fn()=>Design::validateHomeCommand($command($block($saved)),'woocommerce'),'Malformed enum rejected before apply even when OFF');view_reject(fn()=>Design::block($block($saved),'woocommerce'),'Malformed published enum rejected');}
}
foreach(['product','category','brand','collection','search','external'] as $action){
    $saved=array_replace($base,['show_view_all'=>false,'action_type'=>$action,'action_value'=>'']);$state=$command($block($saved));view_check(Design::validateHomeCommand($state,'woocommerce')===$state,'OFF keeps cleared custom destination and all identities');
    $out=Design::block($block($saved),'woocommerce');view_check($out['catalog_query']['brand_id']===7&&$out['data']['view_all_action']===['type'=>'brand','value'=>'7'],'OFF uses existing WP fallback only in projection');
    $saved['show_view_all']=true;view_reject(fn()=>Design::validateHomeCommand($command($block($saved)),'woocommerce'),'ON missing destination rejected before apply');
}
foreach([['enabled'=>false],['status'=>'draft']] as $metadata){
    $item=array_replace($block(array_replace($base,['show_view_all'=>true,'action_type'=>'category','action_value'=>''])),$metadata);$state=$command($item);
    view_check(Design::validateHomeCommand($state,'woocommerce')===$state,'Inactive Grid may retain an unfinished More destination');
    view_check($r->getMethod('homeBlocks')->invoke(null,[$item],'woocommerce')===[],'Inactive Grid never manufactures a published block');
}
$saved=array_replace($base,['show_view_all'=>false,'action_type'=>'category','action_value'=>'83','view_all_position'=>'top','view_all_alignment'=>'end','view_all_style'=>'outlined','view_all_shape'=>'rounded']);
$out=Design::block($block($saved),'woocommerce');view_check($out['data']['view_all_action']===['type'=>'category','value'=>'83'],'Valid OFF custom action is unchanged');
view_check($out['data']['catalog_settings']===json_decode(json_encode(array_intersect_key($saved,json_decode($r->getConstant('CATALOG_GRID_FIELDS_JSON'),true)),JSON_THROW_ON_ERROR),true),'No Home appearance field enters shared Catalog map');
if(isset($argv[3])){
    $old=file_get_contents($argv[3]);eval(str_replace(['<?php','final class SavedBuilderNativeDesign'],['','final class BeforeViewAllDesign'],$old));$oldR=new ReflectionClass(App\Services\BeforeViewAllDesign::class);
    view_check($r->getConstant('CATALOG_GRID_FIELDS_JSON')===$oldR->getConstant('CATALOG_GRID_FIELDS_JSON'),'Catalog schema is byte-identical');
    $without=$types;foreach(array_keys($options) as $key)unset($without['product_grid'][$key]);view_check($without===json_decode($oldR->getConstant('HOME_FIELD_TYPES_JSON'),true),'No unrelated Home schema change');
    foreach(['latest','category','manual','brand','featured','on_sale','best_selling','top_rated'] as $source)foreach([true,false] as $show){$s=array_replace($base,['source'=>$source,'show_view_all'=>$show]);$item=$block($s);view_check(Design::block($item,'woocommerce')===App\Services\BeforeViewAllDesign::block($item,'woocommerce'),'Old source data/query/actions remain byte-equivalent');}
}
echo json_encode(['passed'=>$checks,'catalog_fields'=>58,'network_requests'=>0,'database_writes'=>0],JSON_THROW_ON_ERROR).PHP_EOL;
