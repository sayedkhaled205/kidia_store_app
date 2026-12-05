/* Final captured-frame layer. Keep all unrelated shared validation and Brand filtering intact. */
'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {OPTIONS}=require('./patch-product-view-all-source.cjs');
const {editorFunction,transformHomeEditor}=require('./prepare-catalog-grid.cjs');
const SOURCE_SHA256='a62f671d34dc49e3f81ef4c1d3d7c472ec428b38077b62a6599576df8dc25dc3',OUTPUT_SHA256='79eebd0c537465cf003eb4d6b2579708bfa3a5c94e4b2a2989def206f2063663';
const SETTINGS_SOURCE_SHA256='0c9a5cb979c2c30fc608acb39102b4de021ea763d5c159a0484dc8354cf5c804',SETTINGS_OUTPUT_SHA256='e9262672686b0b7dc63122912e782f3d3ad836c180eb0c1d827edce909dd223d';
const sha=v=>crypto.createHash('sha256').update(v).digest('hex');
function once(s,a,b){if(s.split(a).length!==2)throw Error('Non-unique View All preview anchor: '+a.slice(0,75));return s.replace(a,b);}
function patch(source){
  source=once(source,"    if (kind && kind.value === 'section_header') {", "    if (kind && (kind.value === 'section_header' || (kind.value === 'product_grid' && type.name === block[1] + '[settings][action_type]'))) {");
  return once(source,"    if (type === 'product_grid') {\n      delete result.brand_id;",`    if (type === 'product_grid') {
      const viewAllOptions = ${JSON.stringify(OPTIONS)};
      for (const [key, allowed] of Object.entries(viewAllOptions)) {
        if (Object.prototype.hasOwnProperty.call(settings, key) && (typeof settings[key] !== 'string' || !allowed.includes(settings[key]))) throw new Error('Invalid Product Grid ' + key + '.');
      }
      delete result.brand_id;`);
}
function patchSections(source,intendedSource){
  if(sha(source)!==SETTINGS_SOURCE_SHA256)throw Error('Pinned settings section source changed');
  const count=source.split('groupArrowControls(container);').length-1;if(count!==3)throw Error('Expected three captured arrow grouping calls');
  source=source.split('groupArrowControls(container);').join('groupArrowControls(container); groupViewAllControls(container);');
  source=once(source,'show_view_all|view_all_label|action_type|action_value|show_arrows','show_view_all|view_all_(label|position|alignment|style|shape)|action_type|action_value|show_arrows');
  const out=once(source,'\tfunction groupArrowControls(container) {',editorFunction(intendedSource,'groupViewAllControls')+'\n\n\tfunction groupArrowControls(container) {');
  if(sha(out)!==SETTINGS_OUTPUT_SHA256)throw Error('Generated settings section output differs');return out;
}
function viewAllCss(source){const start=source.indexOf('.mobishop-builder-settings-content .mobishop-product-view-all-row {'),end=source.indexOf('.mobishop-builder-settings-content .mobishop-carousel-arrow-row {',start);if(start<0||end<start)throw Error('View All CSS boundary changed');return source.slice(start,end);}
function transform(bytes){if(sha(bytes)!==SOURCE_SHA256)throw Error('Pinned Brand frame source changed');const out=patch(bytes.toString('utf8'));if(sha(out)!==OUTPUT_SHA256)throw Error('View All frame output differs');return out;}
function prepare(input,output){if(path.resolve(input).toLowerCase()===path.resolve(output).toLowerCase())throw Error('Use separate output');const out=transform(fs.readFileSync(input));if(fs.existsSync(output)){if(sha(fs.readFileSync(output))!==OUTPUT_SHA256)throw Error('Existing output differs');}else{fs.mkdirSync(path.dirname(path.resolve(output)),{recursive:true});fs.writeFileSync(output,out,{flag:'wx'});}return{source_sha256:SOURCE_SHA256,output_sha256:OUTPUT_SHA256};}
module.exports={SOURCE_SHA256,OUTPUT_SHA256,SETTINGS_SOURCE_SHA256,SETTINGS_OUTPUT_SHA256,OPTIONS,sha,once,patch,patchSections,viewAllCss,transformHomeEditor,transform,prepare};
if(require.main===module){try{if(process.argv.length!==4)throw Error('Usage: node patch-product-view-all-preview.cjs <brand-frame.js> <new-output.js>');console.log(JSON.stringify(prepare(...process.argv.slice(2))));}catch(e){console.error(e.message);process.exitCode=1;}}
