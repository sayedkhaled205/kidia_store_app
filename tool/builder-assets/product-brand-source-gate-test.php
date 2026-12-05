<?php
declare(strict_types=1);
require $argv[1];
use App\Services\SavedBuilderNativeDesign as Design;
$schema=json_decode(file_get_contents($argv[2]),true,512,JSON_THROW_ON_ERROR);
$settings=array_merge($schema['home_defaults'],['margin_horizontal'=>0,'block_radius'=>0,'content_scale'=>100,'block_background'=>'#FFFFFF','source'=>'brand','brand_id'=>7,'category_id'=>83,'product_ids'=>'42,17','limit'=>8]);
$checks=0;
function brand_gate_check(bool $ok,string $message):void{global $checks;++$checks;if(!$ok)throw new RuntimeException($message);}
function brand_gate_reject(Closure $run,string $message):void{try{$run();}catch(RuntimeException){brand_gate_check(true,$message);return;}throw new RuntimeException('Expected rejection: '.$message);}
$block=static fn(array $s,array $metadata=[])=>array_replace(['id'=>'existing_grid_8','type'=>'product_grid','enabled'=>true,'order'=>1,'library_id'=>'existing_library_8','status'=>'published','settings'=>$s],$metadata);
$command=static fn(array $item)=>['entries'=>[['action','mobishop_save_home_builder'],['blocks_payload_encoding','base64'],['blocks_payload',base64_encode(json_encode([$item],JSON_THROW_ON_ERROR))]]];
$reflection=new ReflectionClass(Design::class);
$catalog=$reflection->getConstant('CATALOG_GRID_FIELDS_JSON');$types=json_decode($reflection->getConstant('HOME_FIELD_TYPES_JSON'),true,64,JSON_THROW_ON_ERROR);
brand_gate_check(count(json_decode($catalog,true))===58,'Exactly 58 shared Catalog fields');
brand_gate_check($types['product_grid']['brand_id']==='number'&&!isset($types['product_carousel']['brand_id']),'Brand ID belongs to Home Product Grid only');
foreach([7,'7',83,'83'] as $id){
    $saved=array_replace($settings,['brand_id'=>$id]);$state=$command($block($saved));
    brand_gate_check(Design::validateHomeCommand($state,'woocommerce')===$state,'Brand command and original selected ID are unchanged');
    $out=Design::block($block($saved),'woocommerce');
    brand_gate_check($out['catalog_query']===['kind'=>'products','mode'=>'brand','brand_id'=>(int)$id,'limit'=>8,'sort'=>'newest'],'Exact typed brand query');
    brand_gate_check(!isset($out['data']['brand_id'])&&!isset($out['data']['source'])&&$out['data']['items']===[],'No ignored brand selector or source leaks into bundle data');
    brand_gate_check($out['data']['view_all_action']===['type'=>'brand','value'=>(string)$id],'Automatic More links selected brand');
    $out=Design::block($block(array_replace($saved,['action_type'=>'category','action_value'=>'83'])),'woocommerce');
    brand_gate_check($out['data']['view_all_action']===['type'=>'category','value'=>'83'],'Custom More remains explicit');
}
foreach(['shopify','odoo'] as $platform)foreach([[],['status'=>'draft'],['enabled'=>false]] as $metadata){
    brand_gate_reject(fn()=>Design::validateHomeCommand($command($block($settings,$metadata)),$platform),'Foreign platforms cannot save brand source');
    brand_gate_reject(fn()=>Design::block($block($settings),$platform),'Foreign brand projection fails closed');
}
foreach(['',0,'0',-1,'-1',2.5,'2.5',null,[],false,'NaN','1e2','Kidia'] as $id){
    $saved=array_replace($settings,['brand_id'=>$id]);brand_gate_reject(fn()=>Design::validateHomeCommand($command($block($saved)),'woocommerce'),'Invalid active brand rejected before application');
    brand_gate_reject(fn()=>Design::block($block($saved),'woocommerce'),'Invalid published brand rejected');
}
foreach([['status'=>'draft'],['enabled'=>false],['enabled'=>'']] as $metadata){
    $item=$block(array_replace($settings,['brand_id'=>'']),$metadata);$state=$command($item);
    brand_gate_check(Design::validateHomeCommand($state,'woocommerce')===$state,'Proven inactive empty brand saves unchanged');
    brand_gate_check($reflection->getMethod('homeBlocks')->invoke(null,[$item],'woocommerce')===[],'Inactive brand is not published');
}
foreach(['latest','on_sale','manual'] as $source){
    $saved=array_replace($settings,['source'=>$source,'brand_id'=>'']);$state=$command($block($saved));
    brand_gate_check(Design::validateHomeCommand($state,'woocommerce')===$state,'Unused empty brand is accepted only in validation copy');
    foreach([null,[],false,'NaN','name'] as $bad)brand_gate_reject(fn()=>Design::validateHomeCommand($command($block(array_replace($saved,['brand_id'=>$bad]))),'woocommerce'),'Unused nonnumeric brand stays strict');
}
$bothEmpty=array_replace($settings,['category_id'=>'']);$state=$command($block($bothEmpty));
brand_gate_check(Design::validateHomeCommand($state,'woocommerce')===$state,'Brand selection may retain the intentionally cleared unused category');
foreach([['enabled'=>null],['enabled'=>'false'],['status'=>null],['status'=>'archived']] as $metadata)brand_gate_reject(fn()=>Design::validateHomeCommand($command($block(array_replace($settings,['brand_id'=>'']),$metadata)),'woocommerce'),'Malformed metadata cannot manufacture inactive brand');
if(isset($argv[3])){
    $before=file_get_contents($argv[3]);eval(str_replace(['<?php','final class SavedBuilderNativeDesign'],['','final class BeforeBrandDesign'],$before));
    $old=new ReflectionClass(App\Services\BeforeBrandDesign::class);
    brand_gate_check($old->getConstant('CATALOG_GRID_FIELDS_JSON')===$catalog,'Catalog appearance schema remains byte-identical');
    $oldTypes=json_decode($old->getConstant('HOME_FIELD_TYPES_JSON'),true,64,JSON_THROW_ON_ERROR);$withoutBrand=$types;unset($withoutBrand['product_grid']['brand_id']);brand_gate_check($withoutBrand===$oldTypes,'No other Home schema changed');
    foreach(['woocommerce','shopify','odoo'] as $platform)foreach(['latest','category','manual','featured','on_sale','best_selling','top_rated'] as $source){
        if($platform!=='woocommerce'&&!in_array($source,['latest','category','manual'],true))continue;
        $saved=$settings;unset($saved['brand_id']);$saved['source']=$source;$item=$block($saved);
        brand_gate_check(Design::block($item,$platform)===App\Services\BeforeBrandDesign::block($item,$platform),'Every supported old query/data remains byte-equivalent');
        $state=$command($item);brand_gate_check(Design::validateHomeCommand($state,$platform)===App\Services\BeforeBrandDesign::validateHomeCommand($state,$platform),'Every old command remains byte-equivalent');
    }
}
echo json_encode(['passed'=>$checks,'catalog_fields'=>58,'baseline_checked'=>isset($argv[3]),'network_requests'=>0,'database_writes'=>0],JSON_THROW_ON_ERROR).PHP_EOL;
