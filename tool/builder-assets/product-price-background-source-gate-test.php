<?php
declare(strict_types=1);
require $argv[1];
use App\Services\SavedBuilderNativeDesign as Design;
$contract=json_decode(file_get_contents($argv[2]),true,512,JSON_THROW_ON_ERROR);
$base=array_column($contract['definition']['fields'],'default','key');
$key='price_area_background_color';unset($base[$key]);
$base=array_replace($base,['margin_horizontal'=>0,'block_radius'=>0,'content_scale'=>100,'block_background'=>'#FFFFFF','source'=>'brand','brand_id'=>7,'category_id'=>83,'product_ids'=>'42,17','limit'=>8,'show_view_all'=>false,'action_type'=>'','action_value'=>'']);
$checks=0;
function price_check(bool $ok,string $message):void{global $checks;++$checks;if(!$ok)throw new RuntimeException($message);}
function price_reject(Closure $run,string $message):void{try{$run();}catch(RuntimeException){price_check(true,$message);return;}throw new RuntimeException('Expected rejection: '.$message);}
$block=static fn(array $s)=>['id'=>'existing_grid_8','library_id'=>'existing_library_8','type'=>'product_grid','enabled'=>true,'status'=>'published','order'=>1,'settings'=>$s];
$command=static fn(array $b)=>['entries'=>[['action','mobishop_save_home_builder'],['blocks_payload_encoding','base64'],['blocks_payload',base64_encode(json_encode([$b],JSON_THROW_ON_ERROR))]]];
function price_entries(array $value,string $prefix=''):array{
    $out=[];foreach($value as $name=>$item){$field=$prefix===''?(string)$name:$prefix.'['.$name.']';if(is_array($item))$out=array_merge($out,price_entries($item,$field));else $out[]=[$field,is_bool($item)?($item?'1':'0'):$item];}return $out;
}
$catalog=static fn(array $s)=>['layout'=>['page'=>'catalog','enabled'=>true,'settings'=>['page_background_color'=>'#FFFFFF'],'header'=>['id'=>'header','type'=>'app_header','enabled'=>true,'settings'=>['background_color'=>'#FFFFFF']],'footer'=>['id'=>'footer','type'=>'app_footer','enabled'=>true,'settings'=>['background_color'=>'#FFFFFF']],'elements'=>[['id'=>'product_grid','type'=>'product_grid','enabled'=>true,'settings'=>array_replace(['price_color'=>'#123456','share_style_across_app'=>false],$s)]]]];
$page=static fn(array $s)=>Design::pageFromSavedEntries('catalog',['entries'=>price_entries($catalog($s))]);
$reflection=new ReflectionClass(Design::class);$fields=json_decode($reflection->getConstant('CATALOG_GRID_FIELDS_JSON'),true,64,JSON_THROW_ON_ERROR);
price_check(count($fields)===59&&$fields[$key]===['type'=>'color'],'One optional color joins the existing shared schema');
price_check(!array_key_exists($key,Design::block($block($base),'woocommerce')['data']['catalog_settings']),'Old Home data keeps field absent, no invented white');
price_check(!array_key_exists($key,$page([])['elements'][0]['settings']),'Old Catalog data keeps field absent');
foreach(['#ABC','#abc','#AbC123','#000000','#FFFFFF'] as $color){
    $saved=array_replace($base,[$key=>$color]);$state=$command($block($saved));
    price_check(Design::validateHomeCommand($state,'woocommerce')===$state,'Home raw save command preserved');
    $out=Design::block($block($saved),'woocommerce');
    price_check($out['data']['catalog_settings'][$key]===$color&&$out['catalog_query']['brand_id']===7,'Home color and original Brand source survive');
    $again=Design::validateHomeCommand(json_decode(json_encode($state,JSON_THROW_ON_ERROR),true),'woocommerce');
    price_check($again===$state,'Home command JSON save/reopen roundtrip');
    $catalogOut=$page([$key=>$color]);
    price_check($catalogOut['elements'][0]['settings'][$key]===$color&&$catalogOut['elements'][0]['settings']['share_style_across_app']===false,'Catalog color roundtrip preserves shared style OFF');
}
foreach(['','white','transparent','#12','#1234','#12345678','#GGGGGG',' #ABC',"#ABC\n",'javascript:x',null,[],false,5] as $bad){
    $saved=array_replace($base,[$key=>$bad]);
    price_reject(fn()=>Design::validateHomeCommand($command($block($saved)),'woocommerce'),'Malformed Home color is rejected');
    price_reject(fn()=>Design::block($block($saved),'woocommerce'),'Malformed Home public color is rejected');
    $types=json_decode($reflection->getConstant('FIELD_TYPES_JSON'),true)['pages']['catalog']['product_grid'];
    price_reject(fn()=>$reflection->getMethod('castFields')->invoke(null,[$key=>$bad],$types,'element product_grid'),'Malformed Catalog color is rejected');
}
foreach(array_keys($fields) as $required){if($required===$key)continue;$saved=$base;unset($saved[$required]);price_reject(fn()=>$reflection->getMethod('catalogGridSettings')->invoke(null,$saved),'Every original canonical field remains required: '.$required);}
foreach([['show_rating'=>[]],['gap'=>999],['pagination_mode'=>'bad'],['price_color'=>'bad']] as $bad){price_reject(fn()=>Design::block($block(array_replace($base,$bad)),'woocommerce'),'Unrelated existing strict validation remains');}
$old=file_get_contents($argv[3]);eval(str_replace(['<?php','final class SavedBuilderNativeDesign'],['','final class BeforePriceBackgroundDesign'],$old));
$oldReflection=new ReflectionClass(App\Services\BeforePriceBackgroundDesign::class);
$oldFields=json_decode($oldReflection->getConstant('CATALOG_GRID_FIELDS_JSON'),true);$without=$fields;unset($without[$key]);price_check($without===$oldFields,'Every original Catalog rule and ordering stays exact');
$types=json_decode($reflection->getConstant('FIELD_TYPES_JSON'),true);unset($types['pages']['catalog']['product_grid'][$key]);price_check($types===json_decode($oldReflection->getConstant('FIELD_TYPES_JSON'),true),'No other page schema changes');
price_check($reflection->getConstant('HOME_FIELD_TYPES_JSON')===$oldReflection->getConstant('HOME_FIELD_TYPES_JSON'),'No new Home element schema');
foreach(['latest','category','manual','brand','featured','on_sale','best_selling','top_rated'] as $source){$saved=array_replace($base,['source'=>$source,'show_rating'=>false,'gap'=>0,'card_outline_width'=>1.5]);price_check(Design::block($block($saved),'woocommerce')===App\Services\BeforePriceBackgroundDesign::block($block($saved),'woocommerce'),'Absent setting preserves exact old projection and false/zero/decimal for '.$source);}
$catalogState=['entries'=>price_entries($catalog([]))];price_check(Design::pageFromSavedEntries('catalog',$catalogState)===App\Services\BeforePriceBackgroundDesign::pageFromSavedEntries('catalog',$catalogState),'Absent Catalog projection remains exact');
echo json_encode(['passed'=>$checks,'catalog_fields'=>59,'network_requests'=>0,'database_writes'=>0],JSON_THROW_ON_ERROR),PHP_EOL;
