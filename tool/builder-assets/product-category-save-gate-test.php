<?php
declare(strict_types=1);
// Pure source contract: no Laravel/WordPress bootstrap, persistence or provider requests.
require $argv[1];
use App\Services\SavedBuilderNativeDesign as Design;

if (($argv[2] ?? '') === '--command') {
    $input = json_decode(stream_get_contents(STDIN), true, 512, JSON_THROW_ON_ERROR);
    try {
        $result = Design::validateHomeCommand($input['state'], $input['platform']);
        echo json_encode(['ok' => true, 'unchanged' => $result === $input['state']], JSON_THROW_ON_ERROR).PHP_EOL;
    } catch (RuntimeException $error) {
        echo json_encode(['ok' => false, 'error' => $error->getMessage()], JSON_THROW_ON_ERROR).PHP_EOL;
    }
    exit;
}

$contract = json_decode(file_get_contents($argv[2]), true, 512, JSON_THROW_ON_ERROR);
$settings = array_merge($contract['home_defaults'], ['margin_horizontal'=>0, 'block_radius'=>0,
    'content_scale'=>100, 'block_background'=>'#FFFFFF', 'source'=>'latest', 'limit'=>8,
    'category_id'=>83, 'product_ids'=>'42,17']);
$count = 0; $failures = [];
function check(bool $ok, string $name): void {global $count, $failures; ++$count; if (!$ok) $failures[] = $name;}
function rejects(Closure $run, string $name): void {try {$run(); check(false, $name);} catch (RuntimeException) {check(true, $name);}}
$block = static fn(array $s, array $metadata = []): array => array_replace([
    'id'=>'existing_grid_8', 'type'=>'product_grid', 'enabled'=>true, 'order'=>1,
    'library_id'=>'existing_library_8', 'status'=>'published', 'settings'=>$s,
], $metadata);
$command = static function(array $blocks, bool $raw = false): array {
    $entries = [['action','mobishop_save_home_builder'], ['blocks_payload_encoding','base64'],
        ['blocks_payload',base64_encode(json_encode($blocks, JSON_THROW_ON_ERROR))]];
    if ($raw) foreach ($blocks as $index=>$item) foreach ($item as $key=>$value) {
        if (is_array($value)) foreach ($value as $field=>$setting) $entries[] = ["blocks[$index][$key][$field]", is_bool($setting) ? ($setting ? '1' : '') : (string)$setting];
        else $entries[] = ["blocks[$index][$key]", is_bool($value) ? ($value ? '1' : '') : (string)$value];
    }
    return ['entries'=>$entries];
};
$homeSettings = (new ReflectionClass(Design::class))->getMethod('homeSettings');
$homeBlocks = (new ReflectionClass(Design::class))->getMethod('homeBlocks');

foreach (['woocommerce','shopify','odoo'] as $platform) {
    foreach (['latest','on_sale','manual'] as $source) foreach ([false,true] as $raw) {
        $saved = array_replace($settings, ['source'=>$source, 'category_id'=>'']);
        $state = $command([$block($saved)], $raw); $before = json_encode($state, JSON_THROW_ON_ERROR);
        try {
            $result = Design::validateHomeCommand($state, $platform);
            check($result === $state && json_encode($result, JSON_THROW_ON_ERROR) === $before, "$platform/$source preserves exact empty-selector command and metadata");
        } catch (RuntimeException $e) {check(false, "$platform/$source accepts unused empty selector: ".$e->getMessage());}
        rejects(fn()=>$homeSettings->invoke(null, 'product_grid', $saved), "$platform/$source publication settings still reject empty selector");
        // The unchanged WordPress adapter is responsible for canonicalizing '' to 0.
        $receipt = array_replace($saved, ['category_id'=>0]);
        check($homeSettings->invoke(null, 'product_grid', $receipt)['category_id'] === 0, "$platform/$source canonical numeric receipt remains valid");
        if ($source !== 'on_sale' || $platform === 'woocommerce') {
            $query = Design::block($block($receipt), $platform)['catalog_query'];
            check(!array_key_exists('category_id', $query) && $query['mode'] === ($source === 'manual' ? 'ids' : $source), "$platform/$source query has no category filter");
        }
    }
    foreach ([['status'=>'draft'], ['enabled'=>false], ['enabled'=>''], ['enabled'=>'0'], ['enabled'=>0]] as $metadata) {
        $saved = array_replace($settings, ['source'=>'category', 'category_id'=>'']);
        foreach ([false,true] as $raw) {
            $item = $block($saved, $metadata); $state = $command([$item], $raw);
            try {check(Design::validateHomeCommand($state, $platform) === $state, "$platform proven inactive selector saves unchanged");}
            catch (RuntimeException $e) {check(false, "$platform proven inactive selector accepted: ".$e->getMessage());}
            check($homeBlocks->invoke(null, [$item], $platform) === [], "$platform draft/disabled block stays excluded from publication");
        }
    }
    foreach (['',0,'0',-1,'-1',2.5,'2.5',null,[],false,'NaN','1e2',' '] as $id) {
        $saved = array_replace($settings, ['source'=>'category', 'category_id'=>$id]);
        rejects(fn()=>Design::validateHomeCommand($command([$block($saved)]), $platform), "$platform active invalid category rejected before application");
    }
    foreach ([[], ['enabled'=>true], ['status'=>'published']] as $metadata) {
        $item = $block(array_replace($settings, ['source'=>'category', 'category_id'=>'']));
        unset($item['enabled'], $item['status']); $item = array_replace($item, $metadata);
        rejects(fn()=>Design::validateHomeCommand($command([$item]), $platform), "$platform absent publication metadata never proves inactive");
    }
    foreach ([['enabled'=>'false'], ['enabled'=>null], ['enabled'=>[]], ['status'=>null], ['status'=>'archived'], ['status'=>[]]] as $metadata) {
        rejects(fn()=>Design::validateHomeCommand($command([$block(array_replace($settings, ['source'=>'category', 'category_id'=>'']), $metadata)]), $platform), "$platform malformed publication metadata cannot bypass category selection");
    }
    foreach (['latest','manual'] as $source) foreach ([null,[],false,'NaN','1e2',' ', 'garbage'] as $id) {
        rejects(fn()=>Design::validateHomeCommand($command([$block(array_replace($settings, ['source'=>$source, 'category_id'=>$id]))]), $platform), "$platform unused nonempty/non-numeric category remains invalid");
    }
    foreach ([83,'83'] as $id) {
        $saved = array_replace($settings, ['source'=>'category', 'category_id'=>$id]);
        $state = $command([$block($saved)]);
        check(Design::validateHomeCommand($state, $platform) === $state, "$platform real category command unchanged");
        check(Design::block($block($saved), $platform)['catalog_query']['category_id'] === 83, "$platform real category still projects as canonical integer");
    }
    foreach (['gap','products_per_page','item_width','arrow_size'] as $field) foreach (['',null,[],false,'NaN',99999] as $bad) {
        // This branch also proves that marking the block draft never skips other numeric checks.
        rejects(fn()=>Design::validateHomeCommand($command([$block(array_replace($settings, ['category_id'=>'', $field=>$bad]), ['status'=>'draft'])]), $platform), "$platform unrelated number/range stays strict in draft: $field");
    }
    $legacy = $settings; unset($legacy['products_per_page']);
    foreach (['latest','category'] as $source) {
        $state = $command([$block(array_replace($legacy, ['source'=>$source, 'category_id'=>83]))]);
        check(Design::validateHomeCommand($state, $platform) === $state, "$platform valid legacy source retains behavior");
    }
    $encoded = $block(array_replace($settings, ['source'=>'latest', 'category_id'=>83]));
    $rawState = $command([$encoded], true);
    foreach ($rawState['entries'] as &$entry) if ($entry[0] === 'blocks[0][settings][category_id]') $entry[1] = 'NaN'; unset($entry);
    rejects(fn()=>Design::validateHomeCommand($rawState, $platform), "$platform raw FormData is checked independently of encoded payload");
}
echo json_encode(['passed'=>$count-count($failures), 'total'=>$count, 'failures'=>$failures], JSON_THROW_ON_ERROR).PHP_EOL;
exit($failures ? 1 : 0);
