/* Home-only View All layer over the reviewed Brand source; historical transforms stay pinned. */
'use strict';
const fs=require('node:fs'),crypto=require('node:crypto'),path=require('node:path');
const SOURCE_SHA256='8ed604f0b2dbd6b6b42d294611814414b91d5e681e30c5d8499f004418e0d291',OUTPUT_SHA256='28f4d3024b0080430dbf666f0bcd6cf27f9a6313bc70e69e83aee8491672316f';
const OPTIONS={view_all_position:['bottom','top'],view_all_alignment:['center','start','end'],view_all_style:['text','filled','outlined'],view_all_shape:['pill','rectangle','rounded']};
const sha=v=>crypto.createHash('sha256').update(v).digest('hex');
function once(s,a,b){if(s.split(a).length!==2)throw Error('Non-unique View All source anchor');return s.replace(a,b);}
function patch(source){
  const schema=/private const HOME_FIELD_TYPES_JSON = '([^']+)';/.exec(source);if(!schema)throw Error('Home schema missing');
  const fields=JSON.parse(schema[1]);for(const key of Object.keys(OPTIONS)){if(Object.hasOwn(fields.product_grid,key))throw Error('View All fields already exist');fields.product_grid[key]='select';}
  source=once(source,schema[1],JSON.stringify(fields));
  source=once(source,'        // These optional Home fields never expand the canonical Catalog contract.',`        // These optional Home fields never expand the canonical Catalog contract.
        foreach (['view_all_position' => ['bottom', 'top'], 'view_all_alignment' => ['center', 'start', 'end'], 'view_all_style' => ['text', 'filled', 'outlined'], 'view_all_shape' => ['pill', 'rectangle', 'rounded']] as $key => $allowed) {
            if (array_key_exists($key, $settings) && (!is_string($settings[$key]) || !in_array($settings[$key], $allowed, true))) self::fail('Invalid Product Grid '.$key.'.');
        }`);
  source=once(source,'        self::productLayout($settings);\n        if (array_key_exists(\'products_per_page\', $settings))',`        if (!$inactive && array_key_exists('show_view_all', $settings) && self::boolean($settings['show_view_all'] === '' ? false : $settings['show_view_all'], 'Home Product Grid view all')) self::action($settings, 'Product Grid');
        self::productLayout($settings);
        if (array_key_exists('products_per_page', $settings))`);
  return once(source,"                $data['view_all_action'] = self::action($settings, $id);",`                $actionSettings = $settings;
                // An OFF More button may retain its deliberately cleared destination.
                // Only this validation copy falls back to the unchanged automatic action.
                if ($type === 'product_grid' && !($settings['show_view_all'] ?? false)
                    && ($settings['action_value'] ?? '') === ''
                    && in_array($settings['action_type'] ?? '', ['product', 'category', 'collection', 'brand', 'search', 'external'], true)) $actionSettings['action_type'] = '';
                $data['view_all_action'] = self::action($actionSettings, $id);`);
}
function transform(bytes){if(sha(bytes)!==SOURCE_SHA256)throw Error('Pinned Brand source changed');const out=patch(bytes.toString('utf8'));if(sha(out)!==OUTPUT_SHA256)throw Error('Generated View All output changed');return out;}
function prepare(input,output){if(path.resolve(input).toLowerCase()===path.resolve(output).toLowerCase())throw Error('Use a separate output');const out=transform(fs.readFileSync(input));if(fs.existsSync(output)){if(sha(fs.readFileSync(output))!==OUTPUT_SHA256)throw Error('Existing output differs');}else{fs.mkdirSync(path.dirname(path.resolve(output)),{recursive:true});fs.writeFileSync(output,out,{flag:'wx'});}return{source_sha256:SOURCE_SHA256,output_sha256:OUTPUT_SHA256};}
module.exports={SOURCE_SHA256,OUTPUT_SHA256,OPTIONS,sha,once,patch,transform,prepare};
if(require.main===module){try{if(process.argv.length!==4)throw Error('Usage: node patch-product-view-all-source.cjs <brand-source.php> <new-output.php>');console.log(JSON.stringify(prepare(...process.argv.slice(2))));}catch(e){console.error(e.message);process.exitCode=1;}}
