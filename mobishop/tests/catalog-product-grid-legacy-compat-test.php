<?php
/** Existing Home records must not acquire the Catalog migration marker on read. */
declare( strict_types=1 );
$target_plugin = isset( $argv[1] ) ? rtrim( $argv[1], '/\\' ) : dirname( __DIR__ );
define( 'MOBISHOP_PATH', $target_plugin . '/' );
$argv = array();
ob_start(); require $target_plugin . '/tests/catalog-product-grid-reuse-test.php'; ob_end_clean();
$canonical_checks = $checks; $checks = 0;
function wp_parse_url( string $url, int $component = -1 ) { return parse_url( $url, $component ); }
$GLOBALS['compat_options'] = array(); $GLOBALS['compat_writes'] = 0;
function get_option( string $name, $default = false ) { return array_key_exists( $name, $GLOBALS['compat_options'] ) ? $GLOBALS['compat_options'][ $name ] : $default; }
function update_option( string $name, $value, bool $autoload = false ): bool { ++$GLOBALS['compat_writes']; $GLOBALS['compat_options'][ $name ] = $value; return true; }
function current_time( string $type, bool $gmt = false ): string { return '2026-12-04 00:00:00'; }
require $target_plugin . '/includes/class-mobishop-block-registry.php';
require $target_plugin . '/includes/class-mobishop-layout-store.php';
MobiShop_Block_Registry::register( $block );
$store = new MobiShop_Layout_Store();
$fixture = json_decode( file_get_contents( __DIR__ . '/fixtures/catalog-product-grid-legacy-contract.json' ), true, 512, JSON_THROW_ON_ERROR );
function same_json( $actual, $expected, string $label ): void { check( wp_json_encode( $actual ) === wp_json_encode( $expected ), $label ); }
function no_catalog_marker( array $settings, string $label ): void { check( ! array_key_exists( 'products_per_page', $settings ) && ! array_key_exists( 'pagination_mode', $settings ), $label ); }
function layout_record( array $case, string $name ): array { return array( 'id'=>'compat_'.$name, 'library_id'=>'compat_'.$name, 'type'=>'product_grid','name'=>'Existing '.$name, 'enabled'=>true,'status'=>'published','order'=>1,'settings'=>$case['saved_settings'] ); }

// Reproduces the original regression through the actual public read path first.
$GLOBALS['compat_options'] = array( 'mobishop_home_layout_v5' => array( layout_record( $fixture['cases']['defaults'], 'defaults' ) ) );
$initial_runtime = $store->get_runtime_layout();
no_catalog_marker( $initial_runtime[0]['settings'], 'Public read must not silently acquire new Catalog settings.' );
same_json( $block->get_instance_default_settings( array() ), $fixture['defaults'], 'Raw saved empty instance keeps the exact old default contract.' );
no_catalog_marker( MobiShop_Block_Registry::defaults( 'product_grid', array() ), 'Registry saved-record defaults do not inject marker.' );
check( array_key_exists( 'products_per_page', MobiShop_Block_Registry::defaults( 'product_grid' ) ), 'Registry new-record defaults use the one canonical Product Grid.' );
check( array_key_exists( 'products_per_page', MobiShop_Block_Registry::create( 'product_grid' )['settings'] ), 'Add Element creates canonical settings.' );
foreach ( $fixture['cases'] as $name=>$case ) {
 $record=layout_record($case,$name);
 $normalized=$block->normalize_instance($record,1);
 same_json($normalized,$case['normalized'],'Base normalization unchanged: '.$name);
 no_catalog_marker($normalized['settings'],'Base does not mark legacy record: '.$name);
 $registered=MobiShop_Block_Registry::normalize($record,1);
 unset($registered['name']); same_json($registered,$case['normalized'],'Registry normalization unchanged: '.$name);
 same_json($block->build_api_block($record),$case['api'],'Direct API contract unchanged: '.$name);
 same_json($GLOBALS['query'],$case['query'],'Direct query unchanged: '.$name);
 $GLOBALS['compat_options']=array('mobishop_home_layout_v5'=>array($record));
 $GLOBALS['compat_writes']=0;
 $runtime=$store->get_runtime_layout();
 check(count($runtime)===1,'Runtime retains one record: '.$name);
 no_catalog_marker($runtime[0]['settings'],'Layout read does not migrate: '.$name);
 same_json(MobiShop_Block_Registry::build_api_block($runtime[0]),$case['api'],'Layout / Registry / Block API unchanged: '.$name);
 same_json($GLOBALS['query'],$case['query'],'Runtime query unchanged: '.$name);
 check($GLOBALS['compat_writes']===0,'Runtime read remains read only: '.$name);
 // Existing v4 references hydrate through the real library path.
 $reference=$record; unset($reference['settings']);
 $GLOBALS['compat_options']=array('mobishop_home_layout_v4'=>array($reference),'mobishop_product_grids'=>array($record));
 $runtime=$store->get_runtime_layout();
 no_catalog_marker($runtime[0]['settings'],'v4 library hydration does not migrate: '.$name);
 same_json(MobiShop_Block_Registry::build_api_block($runtime[0]),$case['api'],'v4 library API unchanged: '.$name);
 check($GLOBALS['compat_writes']===0,'v4 runtime read remains read only: '.$name);
 // Remaining compatibility paths are private helpers used for library updates/copying.
 $append=new ReflectionMethod($store,'append_missing_library_items');
 if(PHP_VERSION_ID<80100)$append->setAccessible(true);
 $appended=$append->invoke($store,array());
 no_catalog_marker($appended[0]['settings'],'Append library retains legacy contract: '.$name);
 same_json(MobiShop_Block_Registry::build_api_block($appended[0]),$case['api'],'Appended API unchanged: '.$name);
 $preserve=new ReflectionMethod($store,'preserve_library_state');
 if(PHP_VERSION_ID<80100)$preserve->setAccessible(true);
 $preserved=$preserve->invoke($store,array($reference));
 no_catalog_marker($preserved[0]['settings'],'Preserve existing library retains legacy contract: '.$name);
 same_json(MobiShop_Block_Registry::build_api_block($preserved[0]),$case['api'],'Preserved API unchanged: '.$name);
 $copy=$reference; $copy['id']='copy_'.$name; $copy['library_id']='copy_'.$name; $copy['source_library_id']=$record['id'];
 $copied=$preserve->invoke($store,array($copy));
 no_catalog_marker($copied[0]['settings'],'Copy old library retains legacy contract: '.$name);
 $copied_api=MobiShop_Block_Registry::build_api_block($copied[0]); $copied_api['id']=$case['api']['id'];
 same_json($copied_api,$case['api'],'Copied API unchanged except intended ID/status: '.$name);
}
// Partial old records are defaulted in the real layout path before sanitization.
$partial=array('id'=>'partial','library_id'=>'partial','type'=>'product_grid','name'=>'Partial','enabled'=>true,'status'=>'published','order'=>1,'settings'=>array('source'=>'latest','show_price'=>false,'card_outline_width'=>0.75));
$GLOBALS['compat_options']=array('mobishop_home_layout_v5'=>array($partial));
$runtime=$store->get_runtime_layout();
no_catalog_marker($runtime[0]['settings'],'Partial old record remains legacy.');
$partial_api=MobiShop_Block_Registry::build_api_block($runtime[0]);
check($partial_api['data']['card_radius']===20 && $partial_api['data']['show_rating']===false,'Partial old record preserves old appearance defaults.');
check($partial_api['data']['show_price']===false && $partial_api['data']['card_outline_width']===0.75,'Partial values false/decimal survive.');
check(!isset($partial_api['data']['catalog_settings']),'Legacy API never sends invented Catalog map.');

// Explicit migration uses the canonical shared fields, including zero, false and fractional values.
$canonical=array_merge($block->get_default_settings(),array('products_per_page'=>16,'card_outline_width'=>0.75,'gap'=>0,'show_price'=>false,'show_wishlist'=>false,'quick_add_enabled'=>false,'price_color'=>'#abc','pagination_mode'=>'none','space_up'=>17,'space_down'=>9));
$canonical_expected=MobiShop_Page_Layout_Store::sanitize_catalog_product_grid_settings($canonical);
$migrated=$partial; $migrated['settings']=$canonical;
$GLOBALS['compat_options']=array('mobishop_home_layout_v5'=>array($migrated));
$runtime=$store->get_runtime_layout();
$api=MobiShop_Block_Registry::build_api_block($runtime[0]);
same_json($api['data']['catalog_settings'],$canonical_expected,'Explicit migration keeps the exact canonical Catalog map.');
check($api['data']['catalog_settings']['price_area_background_color']==='#FFFFFF','New price area color uses its canonical default.');
$store->save_layout(array($migrated));
$reloaded=$store->get_layout();
same_json(MobiShop_Block_Registry::build_api_block($reloaded[0])['data']['catalog_settings'],$canonical_expected,'Canonical shared settings survive actual save/reload.');
check($reloaded[0]['settings']['card_outline_width']===0.75 && $reloaded[0]['settings']['show_price']===false && $reloaded[0]['settings']['gap']===0,'False, zero and fractional values persist without fallback.');
// A new record without a source still intentionally gets canonical defaults.
$preserve=new ReflectionMethod($store,'preserve_library_state');
if(PHP_VERSION_ID<80100)$preserve->setAccessible(true);
$fresh=$partial; $fresh['id']='new_record'; $fresh['library_id']='new_record';
$new=$preserve->invoke($store,array($fresh));
check(isset($new[0]['settings']['products_per_page']),'Genuinely new record remains canonical.');
echo json_encode(array('passed'=>$checks,'canonical_checks'=>$canonical_checks,'legacy_fixtures'=>count($fixture['cases']),'legacy_source'=>$fixture['source_commit']),JSON_THROW_ON_ERROR).PHP_EOL;
