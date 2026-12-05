<?php
/** Real WordPress Home save/readback in an in-memory options fixture. */
declare(strict_types=1);
$plugin=$argv[1]??dirname(__DIR__,2).'/mobishop';
$argv=[$argv[0],$plugin];
ob_start();require dirname(__DIR__,2).'/mobishop/tests/product-brand-source-test.php';ob_end_clean();
$GLOBALS['brand_options']=[];
function get_option(string $name,$default=false){return $GLOBALS['brand_options'][$name]??$default;}
function update_option(string $name,$value,bool $autoload=false):bool{$GLOBALS['brand_options'][$name]=$value;return true;}
function current_time(string $type,bool $gmt=false):string{return '2026-12-05 00:00:00';}
define('MOBISHOP_PATH',$plugin.'/');
require $plugin.'/includes/class-mobishop-block-registry.php';
require $plugin.'/includes/class-mobishop-layout-store.php';
MobiShop_Block_Registry::register($grid);
$submitted=json_decode(stream_get_contents(STDIN),true,512,JSON_THROW_ON_ERROR);
if(!array_is_list($submitted))throw new RuntimeException('Expected submitted Home blocks.');
$store=new MobiShop_Layout_Store;
$store->save_layout(MobiShop_Layout_Store::decode_submission(base64_encode(json_encode($submitted,JSON_THROW_ON_ERROR)),'base64'));
$saved=$store->get_layout();$before=$GLOBALS['brand_options'];
$runtime=array_map(static fn($item)=>MobiShop_Block_Registry::build_api_block($item),$store->get_runtime_layout());
if($GLOBALS['brand_options']!==$before)throw new RuntimeException('Runtime must not write options.');
$controls=[];foreach($saved as $index=>$item){ob_start();$grid->render_settings($index,$item['settings']);$controls[]=ob_get_clean();}
echo json_encode(['saved'=>$saved,'runtime'=>$runtime,'controls'=>$controls,'library'=>$GLOBALS['brand_options']['mobishop_product_grids']??[]],JSON_THROW_ON_ERROR|JSON_UNESCAPED_UNICODE|JSON_UNESCAPED_SLASHES);
