<?php
/** Optional Home Product Grid fields use the existing pre-save gate. */
declare(strict_types=1);
require $argv[1];
$class = new ReflectionClass('App\\Services\\SavedBuilderNativeDesign');
$layout=$class->getMethod('productLayout');$home=$class->getMethod('homeSettings');$count=0;
function check(bool $ok): void { global $count; if (!$ok) throw new RuntimeException('Product Grid navigation gate failed'); $count++; }
function rejected(Closure $run): void { try {$run();} catch (RuntimeException $e) {check(true);return;} check(false); }
$valid=['show_arrows'=>'1','arrow_style'=>'rounded','arrow_position'=>'bottom','arrow_size'=>25.5,'arrow_color'=>'#AbC','arrow_background'=>'#FEDCBA'];
$clean=$home->invoke(null,'product_grid',$valid);
check($clean['show_arrows']===true && $clean['arrow_style']==='rounded' && $clean['arrow_position']==='bottom');
check($clean['arrow_size']===25.5 && $clean['arrow_color']==='#AbC');
$layout->invoke(null,[]);check(true);check($home->invoke(null,'product_grid',[])===[]);
foreach (['circle','rounded','plain'] as $style) foreach(['sides','top','bottom'] as $position) {$out=$home->invoke(null,'product_grid',['arrow_style'=>$style,'arrow_position'=>$position]);check($out['arrow_style']===$style && $out['arrow_position']===$position);}
foreach ([16,22,36,25.5,'16','36'] as $value) {$layout->invoke(null,['arrow_size'=>$value]);check(true);}
foreach (['',0,'0',false,1,'1',true] as $value) {$layout->invoke(null,['show_arrows'=>$value]);check(true);}
foreach (['#fff','#AbC','#123456','#ABCDEF'] as $value) {$layout->invoke(null,['arrow_color'=>$value,'arrow_background'=>$value]);check(true);}
foreach (['show_arrows'=>['yes','true',null,[]],'arrow_style'=>['square','',null,[]],'arrow_position'=>['header','',null,[]],'arrow_size'=>[15,37,'nan',null,[]],'arrow_color'=>['red','#ffff','transparent',null,[]],'arrow_background'=>['red','#ffff',null,[]]] as $key=>$values) foreach($values as $value) rejected(fn()=> $layout->invoke(null,[$key=>$value]));
rejected(fn()=> $home->invoke(null,'product_grid',['unsupported_nav'=>'x']));
$spec=$class->getConstant('CATALOG_GRID_FIELDS_JSON');check(count(json_decode($spec,true))===58);
foreach (array_keys($valid) as $key) check(!array_key_exists($key,json_decode($spec,true)));
$blocks=[['id'=>'products','library_id'=>'mobishop_product_grid','type'=>'product_grid','name'=>'Products','enabled'=>true,'status'=>'published','settings'=>['layout'=>'carousel']+$valid]];
$state=['entries'=>[['action','mobishop_save_home_builder'],['blocks_payload',base64_encode(json_encode($blocks))],['blocks_payload_encoding','base64']]];
$class->getMethod('validateHomeCommand')->invoke(null,$state,'woocommerce');check(true);
$blocks[0]['settings']['arrow_position']='header';$state['entries'][1][1]=base64_encode(json_encode($blocks));
rejected(fn()=> $class->getMethod('validateHomeCommand')->invoke(null,$state,'woocommerce'));
echo "Product Grid navigation gate: $count checks passed.\n";
