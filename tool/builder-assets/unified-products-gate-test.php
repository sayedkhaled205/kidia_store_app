<?php
declare(strict_types=1);
require $argv[1];
$class=new ReflectionClass('App\\Services\\SavedBuilderNativeDesign');
$method=$class->getMethod('homeSettings');$count=0;
function check(bool $ok):void {global $count;if(!$ok)throw new RuntimeException('Unified products gate failed');$count++;}
function reject(Closure $f):void {try{$f();}catch(RuntimeException $e){check(true);return;}check(false);}
foreach(['grid','carousel'] as $layout)foreach([110,168.5,260] as $width){$out=$method->invoke(null,'product_grid',['layout'=>$layout,'item_width'=>$width]);check($out['layout']===$layout && $out['item_width']===$width);}
$method->invoke(null,'product_grid',[]);check(true);
foreach(['',null,[],false,'row'] as $layout)reject(fn()=>$method->invoke(null,'product_grid',['layout'=>$layout]));
foreach([109,261,'',null,[],false,'nan'] as $width)reject(fn()=>$method->invoke(null,'product_grid',['item_width'=>$width]));
$settings=['layout'=>'carousel','item_width'=>168.5,'source'=>'on_sale','limit'=>'all','columns'=>2];
check($method->invoke(null,'product_grid',$settings)['limit']==='all');
$command=fn($s)=>['entries'=>[['action','mobishop_save_home_builder'],['blocks_payload',base64_encode(json_encode([['id'=>'p','type'=>'product_grid','settings'=>$s]]))],['blocks_payload_encoding','base64']]];
$class->getMethod('validateHomeCommand')->invoke(null,$command($settings),'woocommerce');check(true);
reject(fn()=>$class->getMethod('validateHomeCommand')->invoke(null,$command(['layout'=>'bad']),'woocommerce'));
echo "Unified products gate: $count checks passed.\n";
