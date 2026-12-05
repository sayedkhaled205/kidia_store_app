<?php
declare(strict_types=1);
define('ABSPATH',__DIR__);
set_error_handler(static function(int $severity,string $message,string $file,int $line):void{throw new ErrorException($message,0,$severity,$file,$line);});
$checks=0;
function brand_check(bool $ok,string $message):void{global $checks;++$checks;if(!$ok)throw new RuntimeException($message);}
function __(string $text,string $domain=''):string{return $text;}
function esc_attr($v):string{return htmlspecialchars((string)$v,ENT_QUOTES|ENT_HTML5,'UTF-8');}
function esc_html($v):string{return esc_attr($v);}
function esc_html_e(string $v,string $domain=''):void{echo esc_html($v);}
function esc_attr_e(string $v,string $domain=''):void{echo esc_attr($v);}
function esc_url($v):string{return esc_attr(esc_url_raw($v));}
function esc_url_raw($v,$protocols=null):string{return filter_var((string)$v,FILTER_VALIDATE_URL)?(string)$v:'';}
function checked($v,$current=true):void{if($v===$current)echo ' checked="checked"';}
function selected($v,$current=true):void{if($v===$current)echo ' selected="selected"';}
function sanitize_key($v):string{return preg_replace('/[^a-z0-9_\-]/','',strtolower((string)$v))?:'';}
function sanitize_text_field($v):string{return trim(strip_tags((string)$v));}
function sanitize_textarea_field($v):string{return sanitize_text_field($v);}
function sanitize_hex_color($v):string{return preg_match('/^#(?:[0-9a-f]{3}|[0-9a-f]{6})$/i',(string)$v)?(string)$v:'';}
function absint($v):int{return abs((int)$v);}
function wp_parse_args($a,$defaults=[]):array{return array_merge((array)$defaults,(array)$a);}
function wp_json_encode($v):string{return json_encode($v,JSON_UNESCAPED_UNICODE|JSON_THROW_ON_ERROR);}
function wp_generate_uuid4():string{return '00000000-0000-4000-8000-000000000001';}
function wp_specialchars_decode(string $v,int $flags=ENT_QUOTES):string{return html_entity_decode($v,$flags);}
function get_woocommerce_currency():string{return 'EGP';}
function get_woocommerce_currency_symbol(string $currency):string{return 'EGP';}
function wc_get_products(array $args):array{$GLOBALS['queries'][]=$args;return [];}
function wc_get_product_ids_on_sale():array{return [42];}
function taxonomy_exists(string $taxonomy):bool{return in_array($taxonomy,$GLOBALS['brand_taxonomies'],true);}
function get_term(int $id,string $taxonomy){return $taxonomy==='product_cat'||(in_array($id,[7,9],true)&&taxonomy_exists($taxonomy))?new WP_Term($id,'term-'.$id,$taxonomy):null;}
function is_wp_error($v):bool{return $v instanceof WP_Error;}
class WP_Error{}
class WP_Term{public function __construct(public int $term_id,public string $slug,public string $taxonomy){}}
class MobiShop_Setup_Wizard{public function identity():array{return ['primary_color'=>'#347A89'];}}
class WP_REST_Request{
    public function __construct(private array $query=[],private array $body=[],private $default=null){}
    public function get_query_params():array{return $this->query;}
    public function get_body_params():array{return $this->body;}
    public function get_param(string $name){return $this->body[$name]??$this->query[$name]??$this->default;}
}
$plugin=$argv[1]??dirname(__DIR__);
require $plugin.'/includes/class-mobishop-block.php';
require $plugin.'/includes/class-mobishop-page-layout-store.php';
require $plugin.'/includes/blocks/class-mobishop-product-grid-block.php';
// Packaged connector PHP reuses the shared build-time editor partial.
require dirname(__DIR__).'/admin/partials/page-builder-fields.php';
require $plugin.'/api/class-product-brand-bridge.php';
$GLOBALS['brand_taxonomies']=['product_brand'];$GLOBALS['queries']=[];
$grid=new MobiShop_Product_Grid_Block;$bridge=new MobiShop_Product_Brand_Bridge;
$home=MobiShop_Page_Layout_Store::product_grid_definition('home');$catalog=MobiShop_Page_Layout_Store::catalog_product_grid_fields(false);
brand_check(count($catalog)===59,'Shared Catalog appearance includes the price area background field');
brand_check(in_array('price_area_background_color',array_column($catalog,'key'),true),'Price area background belongs to the shared schema');
brand_check(!in_array('brand_id',array_column($catalog,'key'),true),'Brand selector is Home-only');
$fields=array_column($home['fields'],null,'key');
brand_check(isset($fields['source']['options']['brand'])&&$fields['brand_id']['type']==='number','Home has explicit brand source and typed ID');
$base=$grid->get_default_settings();
foreach(['product_brand','pwb-brand','yith_product_brand'] as $taxonomy){
    $GLOBALS['brand_taxonomies']=[$taxonomy];
    foreach([7,'7'] as $id){
        $raw=array_replace($base,['source'=>'brand','brand_id'=>$id,'limit'=>8]);$saved=$grid->sanitize_settings($raw);
        brand_check($saved['source']==='brand'&&$saved['brand_id']===7,'Canonical brand ID remains positive integer');
        brand_check($grid->sanitize_settings(json_decode(json_encode($saved),true))===$saved,'Canonical save/reload is stable');
        $GLOBALS['queries']=[];$data=$grid->build_api_data($saved);
        brand_check(count($GLOBALS['queries'])===1,'Exactly one scoped product query');$args=$GLOBALS['queries'][0];
        brand_check($args['tax_query']===[['taxonomy'=>$taxonomy,'field'=>'term_id','terms'=>[7],'operator'=>'IN']]&&$args['orderby']==='date'&&$args['order']==='DESC','Exact selected taxonomy/brand is applied');
        brand_check($data['catalog_query']===['kind'=>'products','mode'=>'brand','brand_id'=>7,'limit'=>8,'sort'=>'newest'],'Brand preview descriptor is typed and complete');
        brand_check(!array_key_exists('brand_id',$data)&&$data['source']==='brand','Brand ID only travels in catalog query');
        brand_check($data['view_all_action']===['type'=>'brand','value'=>'7'],'Automatic More opens selected brand');
        $custom=$grid->build_api_data(array_replace($saved,['action_type'=>'collection','action_value'=>'featured']));
        brand_check($custom['view_all_action']===['type'=>'collection','value'=>'featured'],'Explicit custom More remains unchanged');
        if(is_file($plugin.'/admin/partials/page-builder-fields.php')){
            ob_start();$grid->render_settings(5,$saved);$html=ob_get_clean();
            brand_check(substr_count($html,'name="blocks[5][settings][brand_id]"')===1&&preg_match('/<option value="brand"\s+selected="selected">/',$html)===1,'Actual PHP settings render selected source and one brand field');
        }
    }
}
$GLOBALS['brand_taxonomies']=['product_brand'];
foreach([0,'0',-7,'-7',7.5,'7.5','007','1e2',null,[],true,'missing'] as $id){
    $GLOBALS['queries']=[];$saved=$grid->sanitize_settings(array_replace($base,['source'=>'brand','brand_id'=>$id]));
    brand_check($saved['source']==='brand'&&$saved['brand_id']===0,'Invalid brand never becomes another valid ID or source');
    brand_check($grid->build_api_data($saved)===null&&$GLOBALS['queries']===[],'Invalid brand never triggers an unfiltered query');
}
foreach([[],['other_taxonomy']] as $taxonomies){$GLOBALS['brand_taxonomies']=$taxonomies;$GLOBALS['queries']=[];brand_check($grid->build_api_data(array_replace($base,['source'=>'brand','brand_id'=>7]))===null&&$GLOBALS['queries']===[],'Missing supported taxonomy fails closed');}
$GLOBALS['brand_taxonomies']=['product_brand'];$GLOBALS['queries']=[];
brand_check($grid->build_api_data(array_replace($base,['source'=>'brand','brand_id'=>999]))===null&&$GLOBALS['queries']===[],'Deleted or missing brand fails closed');
$original=['post__in'=>[42],'tax_query'=>['relation'=>'OR',['taxonomy'=>'product_cat','terms'=>[83]],['taxonomy'=>'product_cat','terms'=>[84]]]];
foreach([new WP_REST_Request(),new WP_REST_Request([],[],[]),new WP_REST_Request([],[],0)] as $request)brand_check($bridge->filter_product_query($original,$request)===$original,'Unfiltered request including default params is byte-equivalent');
foreach([['brand'=>'7'],['brand'=>'7,9'],['brand'=>['7','9']]] as $params){$filtered=$bridge->filter_product_query($original,new WP_REST_Request($params));brand_check($filtered['tax_query']['relation']==='AND'&&$filtered['tax_query'][0]===$original['tax_query']&&$filtered['tax_query'][1]['taxonomy']==='product_brand','Brand cannot be bypassed by an existing OR filter');}
foreach(['',[],null,0,'0',-7,'-7','NaN','7,missing','007','7.5',false,['7',[]],'999'] as $bad){$filtered=$bridge->filter_product_query($original,new WP_REST_Request(['brand'=>$bad]));brand_check($filtered['post__in']===[0],'Malformed/deleted explicit brand filter returns no products');}
$GLOBALS['brand_taxonomies']=[];brand_check($bridge->filter_product_query($original,new WP_REST_Request(['brand'=>'7']))['post__in']===[0],'Store API with missing taxonomy fails closed');
$GLOBALS['brand_taxonomies']=['product_brand'];
if(isset($argv[2])){
    $old=file_get_contents($argv[2]);eval(str_replace(['<?php','MobiShop_Product_Grid_Block','__DIR__'],['','LegacyMobiShop_Product_Grid_Block',var_export($plugin.'/includes/blocks',true)],$old));$legacy=new LegacyMobiShop_Product_Grid_Block;
    foreach(['latest','featured','on_sale','best_selling','top_rated','category','manual','random'] as $source){
        $raw=array_replace($base,['source'=>$source,'category_id'=>83,'product_ids'=>'42,17','brand_id'=>7]);
        brand_check($grid->sanitize_settings($raw)===$legacy->sanitize_settings($raw),'Every nonbrand canonical receipt remains byte-equivalent: '.$source);
        brand_check($grid->build_api_data($raw)===$legacy->build_api_data($raw),'Every nonbrand preview data/query/action remains byte-equivalent: '.$source);
    }
}
echo json_encode(['passed'=>$checks,'catalog_fields'=>count($catalog),'baseline_checked'=>isset($argv[2]),'editor_render_checked'=>is_file($plugin.'/admin/partials/page-builder-fields.php'),'network_requests'=>0,'database_writes'=>0],JSON_THROW_ON_ERROR).PHP_EOL;
