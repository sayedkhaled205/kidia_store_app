/* Final command-validation layer after the historical Catalog/navigation/arrow generators. */
'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const SOURCE_SHA256='5ec75bb7895911cf9e9c03b252e60e80c5f4bae5a62fdd8e8bff6873cfa0d63f';
const OUTPUT_SHA256='11f2d7c6674007ed5de9fe1e736f03fc8f60e19bde82cf8b0309da4889418d89';
const sha=value=>crypto.createHash('sha256').update(value).digest('hex');
function replace(source,before,after){if(source.split(before).length!==2)throw Error('Non-unique source anchor');return source.replace(before,after);}
const PRODUCT_COMMAND_SETTINGS = `    /** Check the editor command without changing its payload or published-state validation. */
    private static function productCommandSettings(array $block): void
    {
        $settings = $block['settings'];
        $inactive = false;
        if (array_key_exists('enabled', $block)) {
            $inactive = !self::boolean($block['enabled'] === '' ? false : $block['enabled'], 'Home Product Grid enabled');
        }
        if (array_key_exists('status', $block)) {
            if (!in_array($block['status'], ['draft', 'published'], true)) self::fail('Saved Home Product Grid has an invalid publication status.');
            $inactive = $inactive || $block['status'] === 'draft';
        }
        $source = $settings['source'] ?? null;
        $unusedCategory = in_array($source, ['latest', 'featured', 'on_sale', 'best_selling', 'top_rated', 'manual', 'random'], true);
        if (array_key_exists('category_id', $settings)) {
            // The UI deliberately clears a selector when changing category modes. WordPress
            // turns this exact empty sentinel into 0 in its canonical receipt. Validate only
            // a copy when that selector cannot run; retain every original command value.
            if ($settings['category_id'] === '' && ($unusedCategory || $inactive)) $settings['category_id'] = 0;
            else $settings['category_id'] = self::number($settings['category_id'], 'Home product_grid.category_id');
        }
        if ($source === 'category' && !$inactive) {
            $category = self::integer($settings['category_id'] ?? null, 'Home product category');
            if ($category <= 0) self::fail('The saved product category must be a positive platform ID.');
        }
        self::productLayout($settings);
        if (array_key_exists('products_per_page', $settings)) self::homeSettings('product_grid', $settings);
    }

`;
function patchProductCategoryCommand(source) {
  source = replace(source, `                    self::productLayout($block['settings']);
                    if (array_key_exists('products_per_page', $block['settings'])) self::homeSettings('product_grid', $block['settings']);`, '                    self::productCommandSettings($block);');
  const anchor = '    /** New Catalog controls are explicit saved state; never default an incomplete migration. */';
  return replace(source, anchor, PRODUCT_COMMAND_SETTINGS + anchor);
}
function transform(bytes){
  if(sha(bytes)!==SOURCE_SHA256)throw Error('Pinned post-arrow source changed');
  const result=patchProductCategoryCommand(bytes.toString('utf8'));
  if(sha(result)!==OUTPUT_SHA256)throw Error('Generated command layer differs from reviewed output');
  return result;
}
function prepare(sourcePath,outputPath){
  const source=path.resolve(sourcePath),output=path.resolve(outputPath);
  if((process.platform==='win32'?source.toLowerCase():source)===(process.platform==='win32'?output.toLowerCase():output))throw Error('Source and output must be separate');
  const result=transform(fs.readFileSync(source));
  if(fs.existsSync(output)){if(sha(fs.readFileSync(output))!==OUTPUT_SHA256)throw Error('Existing output differs');}
  else {fs.mkdirSync(path.dirname(output),{recursive:true});fs.writeFileSync(output,result,{flag:'wx'});}
  return {source_sha256:SOURCE_SHA256,output_sha256:OUTPUT_SHA256};
}
module.exports={SOURCE_SHA256,OUTPUT_SHA256,PRODUCT_COMMAND_SETTINGS,patchProductCategoryCommand,transform,prepare,sha};
if(require.main===module){
  if(process.argv.length!==4){console.error('Usage: node patch-product-category-command.cjs <post-arrow-source.php> <new-output.php>');process.exitCode=1;}
  else {try{console.log(JSON.stringify(prepare(...process.argv.slice(2))));}catch(error){console.error(error.message);process.exitCode=1;}}
}
