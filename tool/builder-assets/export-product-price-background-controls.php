<?php
/** Export this one field using the same existing PHP definition and field renderer. */
declare(strict_types=1);
$plugin=$argv[1]??'';
if(!is_dir($plugin)||!is_file($plugin.'/tests/catalog-product-grid-reuse-test.php'))throw new RuntimeException('Existing plugin test harness required');
$argv=[];ob_start();require $plugin.'/tests/catalog-product-grid-reuse-test.php';ob_end_clean();
$key='price_area_background_color';
$found=array_values(array_filter(MobiShop_Page_Layout_Store::catalog_product_grid_fields(false),static fn($f)=>$f['key']==='price_area_background_color'));
if(count($found)!==1||$found[0]['type']!=='color'||$found[0]['default']!=='#FFFFFF')throw new RuntimeException('Canonical price background field mismatch');
$field=$found[0];$settings=[$key=>$field['default']];
ob_start();mobishop_render_page_fields('blocks[987654321]',[$field],$settings,'mobishop-builder-field');$home=ob_get_clean();
ob_start();mobishop_render_page_fields('layout[elements][987654321]',[$field],$settings);$catalog=ob_get_clean();
echo json_encode(['protocol'=>1,'field'=>$field,'home_controls'=>$home,'catalog_controls'=>$catalog,
    'source_hashes'=>['includes/class-mobishop-page-layout-store.php'=>hash_file('sha256',$plugin.'/includes/class-mobishop-page-layout-store.php'),'admin/partials/page-builder-fields.php'=>hash_file('sha256',$plugin.'/admin/partials/page-builder-fields.php')]],JSON_UNESCAPED_UNICODE|JSON_UNESCAPED_SLASHES|JSON_THROW_ON_ERROR),PHP_EOL;
