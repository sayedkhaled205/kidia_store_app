<?php
declare(strict_types=1);
define('ABSPATH', __DIR__);
function __(string $text,string $domain=''):string{return $text;}
require $argv[1] ?? dirname(__DIR__).'/includes/class-mobishop-page-layout-store.php';
$store=new MobiShop_Page_Layout_Store(); $sanitize=new ReflectionMethod($store,'sanitize_settings');
foreach (['logo_width'=>[32,220,85.5], 'logo_height'=>[20,80,29.07]] as $key=>$spec) {
 $field=array_values(array_filter(MobiShop_Page_Layout_Store::header_fields(),fn($f)=>$f['key']===$key))[0];
 if($field['min']!== (float)$spec[0] || $field['max']!== (float)$spec[1])throw new RuntimeException('Bounds changed');
 foreach([$spec[0],$spec[1],$spec[2],$spec[2]+0.000001] as $n){
  $saved=$sanitize->invoke($store,[$key=>$n],[$field]);
  if(abs($saved[$key]-$n)>1e-9)throw new RuntimeException('Value changed');
  if($field['step']!=='any' && abs(($n-$field['min'])/$field['step']-round(($n-$field['min'])/$field['step']))>1e-9)throw new RuntimeException('Step rejects '.$key.'='.$n);
 }
 foreach([$spec[0]-0.01,$spec[1]+0.01] as $n)if($n >= $field['min'] && $n <= $field['max'])throw new RuntimeException('Bounds fail');
}
echo "Logo float persistence and HTML precision compatibility passed.\n";
