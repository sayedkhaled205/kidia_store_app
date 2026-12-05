/* Final Home-only brand selector layer, applied after the category command fix. */
'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const SOURCE_SHA256='11f2d7c6674007ed5de9fe1e736f03fc8f60e19bde82cf8b0309da4889418d89';
const OUTPUT_SHA256='8ed604f0b2dbd6b6b42d294611814414b91d5e681e30c5d8499f004418e0d291';
const sha=value=>crypto.createHash('sha256').update(value).digest('hex');
function once(source,before,after){if(source.split(before).length!==2)throw Error('Non-unique brand patch anchor: '+before.slice(0,90));return source.replace(before,after);}
function patch(source){
  const schema=/private const HOME_FIELD_TYPES_JSON = '([^']+)';/.exec(source);if(!schema)throw Error('Home schema missing');
  const types=JSON.parse(schema[1]);if(Object.hasOwn(types.product_grid,'brand_id'))throw Error('Brand schema already exists');
  types.product_grid.brand_id='number';source=once(source,schema[1],JSON.stringify(types));
  source=once(source,'$check = static function (array $items): void {','$check = static function (array $items) use ($platform): void {');
  source=once(source,'self::productCommandSettings($block);','self::productCommandSettings($block, $platform);');
  source=once(source,'private static function productCommandSettings(array $block): void','private static function productCommandSettings(array $block, string $platform): void');
  const helperStart=source.indexOf('    private static function productCommandSettings('),helperEnd=source.indexOf('    /** New Catalog controls',helperStart);
  if(helperStart<0||helperEnd<helperStart)throw Error('Category command helper boundary changed');
  let helper=source.slice(helperStart,helperEnd);
  helper=once(helper,"        $source = $settings['source'] ?? null;",`        $source = $settings['source'] ?? null;
        if ($source === 'brand' && $platform !== 'woocommerce') self::fail('Brand product sources require WooCommerce.');`);
  helper=once(helper,"['latest', 'featured', 'on_sale', 'best_selling', 'top_rated', 'manual', 'random']","['latest', 'featured', 'on_sale', 'best_selling', 'top_rated', 'manual', 'random', 'brand']");
  helper=once(helper,'        self::productLayout($settings);',`        if (array_key_exists('brand_id', $settings)) {
            if ($settings['brand_id'] === '' && ($source !== 'brand' || $inactive)) $settings['brand_id'] = 0;
            else $settings['brand_id'] = self::number($settings['brand_id'], 'Home product_grid.brand_id');
        }
        if ($source === 'brand' && !$inactive) {
            $brand = self::integer($settings['brand_id'] ?? null, 'Home product brand');
            if ($brand <= 0) self::fail('The saved product brand must be a positive platform ID.');
        }
        self::productLayout($settings);`);
  source=source.slice(0,helperStart)+helper+source.slice(helperEnd);
  source=once(source,"['source', 'product_ids', 'category_ids', 'category_id', 'parent_id', 'hide_empty', 'starter_items', 'limit']","['source', 'product_ids', 'category_ids', 'category_id', 'brand_id', 'parent_id', 'hide_empty', 'starter_items', 'limit']");
  source=once(source,"                if ($data['view_all_action'] === null && ($settings['source'] ?? null) !== 'manual') {",`                if ($data['view_all_action'] === null && ($settings['source'] ?? null) === 'brand') {
                    $data['view_all_action'] = ['type' => 'brand', 'value' => (string) $settings['brand_id']];
                }
                if ($data['view_all_action'] === null && ($settings['source'] ?? null) !== 'manual') {`);
  const queryStart=source.indexOf('    public static function catalogQuery('),queryEnd=source.indexOf('    /** Decode persisted FormData',queryStart);
  if(queryStart<0||queryEnd<queryStart)throw Error('Catalog query boundary changed');
  const query=once(source.slice(queryStart,queryEnd),"        if ($source === 'manual') {",`        if ($source === 'brand') {
            if ($type !== 'product_grid' || $platform !== 'woocommerce') self::fail('Brand product sources require a WooCommerce Home Product Grid.');
            $brand = self::integer($s['brand_id'] ?? null, 'Home product brand');
            if ($brand <= 0) self::fail('The saved product brand must be a positive platform ID.');
            return ['kind' => 'products', 'mode' => 'brand', 'brand_id' => $brand,
                'limit' => $limit, 'sort' => 'newest'];
        }
        if ($source === 'manual') {`);
  return source.slice(0,queryStart)+query+source.slice(queryEnd);
}
function transform(bytes){if(sha(bytes)!==SOURCE_SHA256)throw Error('Pinned category-fixed source changed');const result=patch(bytes.toString('utf8'));if(sha(result)!==OUTPUT_SHA256)throw Error('Generated brand layer differs from reviewed output');return result;}
function prepare(input,output){
  const before=path.resolve(input),after=path.resolve(output);if(before.toLowerCase()===after.toLowerCase())throw Error('Use a separate output path');const result=transform(fs.readFileSync(before));
  if(fs.existsSync(after)){if(sha(fs.readFileSync(after))!==OUTPUT_SHA256)throw Error('Existing output differs');}
  else {fs.mkdirSync(path.dirname(after),{recursive:true});fs.writeFileSync(after,result,{flag:'wx'});}
  return {source_sha256:SOURCE_SHA256,output_sha256:OUTPUT_SHA256,catalog_appearance_fields_changed:false};
}
module.exports={SOURCE_SHA256,OUTPUT_SHA256,sha,once,patch,transform,prepare};
if(require.main===module){if(process.argv.length!==4){console.error('Usage: node patch-product-brand-source.cjs <category-fixed-source.php> <new-output.php>');process.exitCode=1;}else{try{console.log(JSON.stringify(prepare(...process.argv.slice(2))));}catch(error){console.error(error.message);process.exitCode=1;}}}
