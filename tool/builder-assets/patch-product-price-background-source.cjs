/* Optional Price area background over the exact deployed View All/Brand source. */
'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const SOURCE_SHA256='28f4d3024b0080430dbf666f0bcd6cf27f9a6313bc70e69e83aee8491672316f';
const FIELD='price_area_background_color';
const sha=value=>crypto.createHash('sha256').update(value).digest('hex');
function once(source,before,after){if(source.split(before).length!==2)throw Error('Price background source anchor changed');return source.replace(before,after);}
function insertAfter(fields,anchor,key,value){
  if(!Object.hasOwn(fields,anchor)||Object.hasOwn(fields,key))throw Error('Price background schema changed');
  const out={};for(const [name,field] of Object.entries(fields)){out[name]=field;if(name===anchor)out[key]=value;}return out;
}
function constant(source,name,edit){
  const pattern=new RegExp("private const "+name+" = '([^']+)';",'g'),matches=[...source.matchAll(pattern)];
  if(matches.length!==1)throw Error('Price background constant boundary changed');
  const found=matches[0],value=JSON.stringify(edit(JSON.parse(found[1]))).replaceAll("'",'\\u0027');
  return once(source,found[0],"private const "+name+" = '"+value+"';");
}
function patch(source){
  source=constant(source,'CATALOG_GRID_FIELDS_JSON',fields=>insertAfter(fields,'price_color',FIELD,{type:'color'}));
  source=constant(source,'FIELD_TYPES_JSON',fields=>{fields.pages.catalog.product_grid=insertAfter(fields.pages.catalog.product_grid,'price_color',FIELD,'color');return fields;});
  const missing="            if (!array_key_exists($key, $settings)) self::fail('Saved Home Product Grid is missing Catalog field '.$key.'.');";
  source=once(source,missing,"            // This new optional field preserves the existing card surface when absent.\n            if ($key === '"+FIELD+"' && !array_key_exists($key, $settings)) continue;\n"+missing);
  const guard="            if ($key === '"+FIELD+"' && (!is_string($value) || !preg_match('/^#(?:[a-fA-F0-9]{3}|[a-fA-F0-9]{6})$/D', $value))) self::fail('Invalid Product Grid price area background color.');";
  const page="            if ($key === 'card_outline_color') self::color($value, 'product outline color');";
  const home="            if ($key === 'card_outline_color' && !$catalogGrid) self::color($value, 'product outline color');";
  source=once(source,page,page+'\n'+guard);
  return once(source,home,home+'\n'+guard);
}
function transform(bytes){if(sha(bytes)!==SOURCE_SHA256)throw Error('Pinned View All/Brand source changed');return patch(bytes.toString('utf8'));}
function prepare(input,output){
  if(path.resolve(input).toLowerCase()===path.resolve(output).toLowerCase())throw Error('Use a separate output');
  const out=transform(fs.readFileSync(input));
  if(fs.existsSync(output)){if(sha(fs.readFileSync(output))!==sha(out))throw Error('Existing output differs');}
  else{fs.mkdirSync(path.dirname(path.resolve(output)),{recursive:true});fs.writeFileSync(output,out,{flag:'wx'});}
  return{source_sha256:SOURCE_SHA256,output_sha256:sha(out),field:FIELD,absent_retained:true};
}
module.exports={SOURCE_SHA256,FIELD,sha,once,insertAfter,constant,patch,transform,prepare};
if(require.main===module){try{if(process.argv.length!==4)throw Error('Usage: node patch-product-price-background-source.cjs <reviewed-source.php> <new-output.php>');console.log(JSON.stringify(prepare(...process.argv.slice(2))));}catch(e){console.error(e.message);process.exitCode=1;}}
