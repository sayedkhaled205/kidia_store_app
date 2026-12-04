/* Optional Home Product Grid navigation; canonical Catalog fields are unchanged. */
'use strict';
const fs=require('node:fs');
const crypto=require('node:crypto');
const SOURCE_SHA256='990b415c59162efc2179f7d6e589f86ad86f4be82e3e6eb148705894ec92ecab';
const sha=value=>crypto.createHash('sha256').update(value).digest('hex');
const FIELDS={show_arrows:'checkbox',arrow_style:'text',arrow_position:'text',arrow_size:'number',arrow_color:'text',arrow_background:'text'};
function once(source,from,to){if(source.split(from).length!==2)throw new Error('Central source anchor changed: '+from);return source.replace(from,to);}
function transform(bytes){
 if(sha(bytes)!==SOURCE_SHA256)throw new Error('Reconcile the current saved-design source before patching');
 let source=bytes.toString('utf8').replace(/\r\n/g,'\n');
 const found=source.match(/private const HOME_FIELD_TYPES_JSON = '(.*?)';/);
 if(!found)throw new Error('Home field schema missing');
 const fields=JSON.parse(found[1]);
 for(const [key,type] of Object.entries(FIELDS)){
  if(Object.prototype.hasOwnProperty.call(fields.product_grid,key))throw new Error('Navigation already exists: '+key);
  fields.product_grid[key]=type;
 }
 source=once(source,found[0],"private const HOME_FIELD_TYPES_JSON = '"+JSON.stringify(fields).replaceAll("'",'\\u0027')+"';");
 const anchor='    private static function productLayout(array $settings): void\n    {';
 const guard=`
        // These optional Home fields never expand the canonical Catalog contract.
        if (array_key_exists('show_arrows', $settings)) self::boolean($settings['show_arrows'] === '' ? false : $settings['show_arrows'], 'Product Grid arrows');
        foreach (['arrow_style' => ['circle', 'rounded', 'plain'], 'arrow_position' => ['sides', 'bottom']] as $key => $allowed) {
            if (array_key_exists($key, $settings) && (!is_string($settings[$key]) || !in_array($settings[$key], $allowed, true))) self::fail('Invalid Product Grid '.$key.'.');
        }
        if (array_key_exists('arrow_size', $settings)) {
            $size = self::number($settings['arrow_size'], 'Product Grid arrow size');
            if ($size < 16 || $size > 36) self::fail('Product Grid arrow size must be between 16 and 36.');
        }
        foreach (['arrow_color', 'arrow_background'] as $key) {
            if (array_key_exists($key, $settings) && (!is_string($settings[$key]) || !preg_match('/^#(?:[a-fA-F0-9]{3}|[a-fA-F0-9]{6})$/D', $settings[$key]))) self::fail('Invalid Product Grid color.');
        }`;
 source=once(source,anchor,anchor+guard);
 return source;
}
function prepare(input,output){
 if(require('node:path').resolve(input)===require('node:path').resolve(output))throw new Error('Use a separate candidate path');
 const value=transform(fs.readFileSync(input));
 fs.writeFileSync(output,value,{flag:'wx'});
 return {before:SOURCE_SHA256,after:sha(value),optional_home_fields:Object.keys(FIELDS),catalog_fields_changed:false};
}
module.exports={SOURCE_SHA256,FIELDS,sha,transform,prepare};
if(require.main===module){if(process.argv.length!==4)throw new Error('Usage: node patch-product-grid-navigation-central.cjs before.php candidate.php');console.log(JSON.stringify(prepare(process.argv[2],process.argv[3])));}
