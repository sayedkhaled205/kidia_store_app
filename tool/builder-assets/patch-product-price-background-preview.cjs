/* Data bridge only: retain every existing frame handler and all unrelated fields. */
'use strict';
const fs=require('node:fs'),path=require('node:path');
const {FIELD,sha,once}=require('./patch-product-price-background-source.cjs');
const SOURCE_SHA256='190761bb07c9bfa9249425d437e0fbdc2c3cdaaa78ae5e5996acd37ecc571247';
const DEFINITION={key:FIELD,label:'Price area background',type:'color',default:'#FFFFFF',options:[],min:0,max:100,step:1};
function patch(source){
  const matches=[...source.matchAll(/const catalogGridFields = (\[[^\n]+\]);/g)];
  if(matches.length!==1)throw Error('Captured Catalog fields boundary changed');
  const fields=JSON.parse(matches[0][1]);
  if(fields.length!==58||fields.some(field=>field.key===FIELD)||fields.filter(field=>field.key==='price_color').length!==1)throw Error('Captured Catalog field baseline changed');
  fields.splice(fields.findIndex(field=>field.key==='price_color')+1,0,DEFINITION);
  source=once(source,matches[0][0],'const catalogGridFields = '+JSON.stringify(fields)+';');
  const missing='      if (!Object.prototype.hasOwnProperty.call(settings, key)) return null;';
  return once(source,missing,"      if (key === '"+FIELD+"' && !Object.prototype.hasOwnProperty.call(settings, key)) continue;\n"+missing);
}
function transform(bytes){if(sha(bytes)!==SOURCE_SHA256)throw Error('Pinned Brand picker frame changed');return patch(bytes.toString('utf8'));}
function prepare(input,output){
  if(path.resolve(input).toLowerCase()===path.resolve(output).toLowerCase())throw Error('Use a separate output');
  const out=transform(fs.readFileSync(input));
  if(fs.existsSync(output)){if(sha(fs.readFileSync(output))!==sha(out))throw Error('Existing output differs');}
  else{fs.mkdirSync(path.dirname(path.resolve(output)),{recursive:true});fs.writeFileSync(output,out,{flag:'wx'});}
  return{source_sha256:SOURCE_SHA256,output_sha256:sha(out),field:FIELD,catalog_fields:59,editor_markup_changed:false,runtime_changed:false};
}
module.exports={SOURCE_SHA256,DEFINITION,patch,transform,prepare};
if(require.main===module){try{if(process.argv.length!==4)throw Error('Usage: node patch-product-price-background-preview.cjs <reviewed-frame.js> <new-output.js>');console.log(JSON.stringify(prepare(...process.argv.slice(2))));}catch(e){console.error(e.message);process.exitCode=1;}}
