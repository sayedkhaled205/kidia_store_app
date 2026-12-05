<?php
declare(strict_types=1);
namespace App\Http\Controllers { class Controller {} }
namespace Illuminate\Support\Facades {
    class Cache {public static array $values=[];public static function remember($key,$ttl,$callback){return self::$values[$key]??= $callback();}}
    class Log {public static function warning($message,$context):void{}}
    class Http {public static array $calls=[];public static $responder;public static function acceptJson(){return new class {
        public function withOptions($v){return $this;}public function withBasicAuth($a,$b){return $this;}
        public function get($url,$query){Http::$calls[]=['url'=>$url,'query'=>$query];return (Http::$responder)($url,$query);}
    };}}
}
namespace {
require $argv[1];
class BrandResponse {public function __construct(private array $items,private array $headers=['X-WP-Total'=>'1','X-WP-TotalPages'=>'1']){}public function json(){return $this->items;}public function header($key){return $this->headers[$key]??null;}public function throw(){return $this;}}
class BrandCollection {public function __construct(private array $items){}public function take($n){return new self(array_slice($this->items,0,$n));}public function map($f){return new self(array_map($f,$this->items));}public function filter(){return new self(array_filter($this->items));}public function values(){return new self(array_values($this->items));}public function all(){return $this->items;}}
function collect($v){return new BrandCollection((array)$v);}
function data_get($v,$path,$default=null){foreach(explode('.',$path) as $key){if(!is_array($v)||!array_key_exists($key,$v))return $default;$v=$v[$key];}return $v;}
function report($e):void{}
function app($class){if($class==='App\Services\BuilderStoreRequest')return new class {public function send($callback,$timeout){return $callback(['timeout'=>$timeout]);}};throw new RuntimeException('Unexpected service');}
function check_brand(bool $ok,string $name):void{global $checks;++$checks;if(!$ok)throw new RuntimeException($name);}
$checks=0;
$store=new class {public string $public_id='fixture-store';public string $site_url='https://fixture.invalid';public string $platform='woocommerce';public string $wordpress_user='';public string $wordpress_application_password='';public string $currency='EGP';public function isShopify(){return $this->platform==='shopify';}public function isOdoo(){return $this->platform==='odoo';}};
$product=['id'=>42,'name'=>'Scoped product','prices'=>['price'=>'10000','currency_minor_unit'=>2,'currency_code'=>'EGP'],'extensions'=>['mobishop_cms'=>['brands'=>[['id'=>7,'name'=>'Kidia','slug'=>'kidia']],'unrelated'=>'ignored'],'other_extension'=>['private_fixture'=>'ignored']]];
$reset=static function() use($product):void {
    Illuminate\Support\Facades\Cache::$values=[];Illuminate\Support\Facades\Http::$calls=[];
    Illuminate\Support\Facades\Http::$responder=static function($url,$query) use($product){if(str_ends_with($url,'/brands'))return new BrandResponse([['id'=>7,'name'=>'Kidia']]);if(str_ends_with($url,'/categories'))return new BrandResponse([]);return new BrandResponse([$product]);};
};
$controller=new App\Http\Controllers\Portal\DashboardController;$method=new ReflectionMethod($controller,'builderStoreData');
foreach(['7','7,9',7] as $brand){$reset();$out=$method->invoke($controller,$store,2,['brand'=>$brand,'per_page'=>12]);$raw=$out['product_items'][0]['store_api_product'];
    check_brand($raw['extensions']===['mobishop_cms'=>['brands'=>$product['extensions']['mobishop_cms']['brands']]],'Only normalized public brand metadata survives filtered preview');
    $calls=array_values(array_filter(Illuminate\Support\Facades\Http::$calls,static fn($call)=>str_ends_with($call['url'],'/products')));
    check_brand(count($calls)===1&&$calls[0]['query']['brand']===$brand&&$calls[0]['query']['page']===2,'Selected brand and page reach actual product request');
}
foreach([null,[],false,0,'0','-7','7.5','NaN','Kidia','7,bad'] as $brand){$reset();$out=$method->invoke($controller,$store,1,['brand'=>$brand]);
    check_brand($out['product_items']===[]&&isset($out['items_error']),'Invalid selected brand fails closed');
    check_brand(!array_filter(Illuminate\Support\Facades\Http::$calls,static fn($call)=>str_ends_with($call['url'],'/products')),'Invalid brand never sends an unfiltered products request');
}
$reset();$out=$method->invoke($controller,$store,1,[]);check_brand(!isset($out['product_items'][0]['store_api_product']['extensions']),'Unfiltered legacy mapping is unchanged');
foreach(['shopify','odoo'] as $platform){$store->platform=$platform;$reset();$out=$method->invoke($controller,$store,1,['brand'=>'7']);check_brand($out['product_items']===[]&&isset($out['items_error']),'Foreign brand request fails closed');check_brand(Illuminate\Support\Facades\Http::$calls===[],'Foreign brand request never falls back to an unfiltered product read');}$store->platform='woocommerce';
if(isset($argv[2])){$old=file_get_contents($argv[2]);eval(str_replace(['<?php','class DashboardController'],['','class BeforeBrandDashboardController'],$old));$before=new App\Http\Controllers\Portal\BeforeBrandDashboardController;$oldMethod=new ReflectionMethod($before,'builderStoreData');$reset();$legacy=$oldMethod->invoke($before,$store,1,[]);$reset();check_brand($method->invoke($controller,$store,1,[])===$legacy,'Full unfiltered response remains byte-equivalent');}
echo json_encode(['passed'=>$checks,'network_requests'=>0,'database_writes'=>0,'baseline_checked'=>isset($argv[2])],JSON_THROW_ON_ERROR).PHP_EOL;
}
