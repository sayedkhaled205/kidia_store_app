<?php
declare(strict_types=1);
require $argv[1];
$class = new ReflectionClass('App\\Services\\SavedBuilderNativeDesign');
$sizes = $class->getMethod('quickLinkSizes');
$settings = $class->getMethod('homeSettings');
$count=0;
function check(bool $ok): void { global $count; if (!$ok) throw new RuntimeException('Navigation gate contract failed'); $count++; }
function rejected(Closure $run): void { try { $run(); } catch (RuntimeException $e) { check(true); return; } check(false); }
$valid = ['show_arrows'=>'1','show_dots'=>'0','auto_play'=>'','loop'=>true,'arrow_style'=>'plain','arrow_position'=>'top','arrow_size'=>27.5,'arrow_color'=>'#123','arrow_background'=>'#FFFFFF','interval_ms'=>7200];
$clean=$settings->invoke(null,'quick_links',$valid);
check($clean['show_arrows']===true && $clean['show_dots']===false && $clean['auto_play']===false && $clean['loop']===true);
check($clean['arrow_size']===27.5 && $clean['interval_ms']===7200);
$sizes->invoke(null,[]); check(true);
check($settings->invoke(null,'quick_links',[])===[]);
foreach (['circle','rounded','plain'] as $style) foreach (['sides','top','bottom'] as $position) {
    $out=$settings->invoke(null,'quick_links',array_merge($valid,['arrow_style'=>$style,'arrow_position'=>$position]));
    check($out['arrow_style']===$style && $out['arrow_position']===$position);
}
foreach (['header','',null,[],false,1] as $invalid) rejected(fn()=> $sizes->invoke(null,['arrow_position'=>$invalid]));
foreach (['arrow_size'=>[16,32], 'interval_ms'=>[2000,15000]] as $key=>$values) foreach($values as $value) { $sizes->invoke(null,[$key=>$value]); check(true); }
foreach (['arrow_size'=>[15,33,'nan',null,[]], 'interval_ms'=>[1999,15001,2500.5,null,[]], 'arrow_style'=>['square','',null], 'arrow_color'=>['red','#ffff',null], 'arrow_background'=>['transparent',null], 'auto_play'=>['true','yes',null,[]], 'loop'=>['false',null]] as $key=>$values) foreach($values as $value) rejected(fn()=> $sizes->invoke(null,[$key=>$value]));
foreach (['show_arrows','show_dots','auto_play','loop'] as $key) foreach(['',0,'0',false,1,'1',true] as $value) { $sizes->invoke(null,[$key=>$value]); check(true); }
rejected(fn()=> $settings->invoke(null,'quick_links',['unrelated'=>'value']));
// Exercise the public pre-save command so a malformed setting is rejected before WP writes.
$blocks=[['id'=>'links','library_id'=>'mobishop_quick_links','type'=>'quick_links','name'=>'Links','enabled'=>true,'status'=>'published','settings'=>$valid]];
$state=['entries'=>[['action','mobishop_save_home_builder'],['blocks_payload',base64_encode(json_encode($blocks))],['blocks_payload_encoding','base64']]];
$class->getMethod('validateHomeCommand')->invoke(null,$state,'woocommerce'); check(true);
$blocks[0]['settings']['arrow_position']='header';
$state['entries'][1][1]=base64_encode(json_encode($blocks));
rejected(fn()=> $class->getMethod('validateHomeCommand')->invoke(null,$state,'woocommerce'));
$blocks[0]['settings']['arrow_position']='bottom';
$blocks[0]['settings']['arrow_size']=33;
$state['entries'][1][1]=base64_encode(json_encode($blocks));
rejected(fn()=> $class->getMethod('validateHomeCommand')->invoke(null,$state,'woocommerce'));
echo "Quick Links central gate: $count checks passed.\n";
