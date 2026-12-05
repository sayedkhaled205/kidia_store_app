/* Offline preview source patch only. Immutable URLs and activation belong to the release packager. */
'use strict';
const fs=require('node:fs'),crypto=require('node:crypto'),path=require('node:path');
const sha=value=>crypto.createHash('sha256').update(value).digest('hex');
const SOURCE_SHA256='58d9bca3228df5d2e1b56ae7cacc08a0b8486a0a39784fbf47963edfe2a33c8e',OUTPUT_SHA256='c83a081ab7d5eb7ec75082257edcaf9d3fb7d0d5b46f5beeb02c74572c60e1db';
function once(source,before,after){if(source.split(before).length!==2)throw Error('Non-unique preview brand anchor: '+before.slice(0,80));return source.replace(before,after);}
function patch(source){
  source=once(source,"    } else if (source === 'on_sale') result.on_sale = true;",`    } else if (source === 'brand') {
      const brand = Number(settings.brand_id);
      if (!/^[1-9][0-9]*$/.test(String(settings.brand_id)) || !Number.isSafeInteger(brand) || brand <= 0) return null;
      result.brand = String(brand);
    } else if (source === 'on_sale') result.on_sale = true;`);
  source=once(source,'          if (selection.include) {',`          if (selection.brand && selected.some(item => {
            const raw = item.store_api_product || {};
            const brands = Array.isArray(raw.brands) && raw.brands.length ? raw.brands : raw.extensions?.mobishop_cms?.brands;
            return !Array.isArray(brands) || !brands.some(brand => Number(brand?.id) === Number(selection.brand));
          })) throw new Error('The store did not return the selected brand products.');
          if (selection.include) {`);
  source=once(source,"    if (type === 'product_grid' || type === 'product_carousel') {\n      result.view_all_action",`    if (type === 'product_grid') {
      delete result.brand_id; // Selection belongs only to the validated descriptor.
      if (settings.source === 'brand') {
        const brand = Number(settings.brand_id), limit = settings.limit === 'all' ? 20 : Number(settings.limit);
        const validBrand = /^[1-9][0-9]*$/.test(String(settings.brand_id)) && Number.isSafeInteger(brand) && brand > 0;
        const validLimit = (settings.limit === 'all' || /^(0|[1-9][0-9]*)$/.test(String(settings.limit))) && Number.isSafeInteger(limit) && limit > 0 && limit <= 100;
        if (catalog.platform === 'woocommerce' && validBrand && validLimit) result.catalog_query = {kind:'products',mode:'brand',brand_id:brand,limit,sort:'newest'};
        else { delete result.catalog_query; result.items = []; }
      }
    }
    if (type === 'product_grid' || type === 'product_carousel') {
      result.view_all_action`);
  source=once(source,"          : settings.source === 'manual'\n            ? null : action('collection', settings.source));",`          : settings.source === 'brand'
            ? (result.catalog_query ? action('brand', result.catalog_query.brand_id) : null)
            : settings.source === 'manual'
              ? null : action('collection', settings.source));`);
  source=once(source,"          : matchingProducts.slice(0, data.limit === 'all' ? 20 : Math.max(1, Math.floor(Number(data.limit) || 8)));", "          : data.source === 'brand' ? [] : matchingProducts.slice(0, data.limit === 'all' ? 20 : Math.max(1, Math.floor(Number(data.limit) || 8)));");
  return once(source,'  async function hydrate(payload) {',"  async function hydrate(payload) {\n    document.documentElement.dataset.mobishopPlatform = typeof payload.platform === 'string' ? payload.platform : 'unsupported';");
}
function transform(bytes){if(sha(bytes)!==SOURCE_SHA256)throw Error('Pinned preview source changed');const result=patch(bytes.toString('utf8'));if(sha(result)!==OUTPUT_SHA256)throw Error('Generated brand preview differs from reviewed output');return result;}
function prepare(input,output){if(path.resolve(input).toLowerCase()===path.resolve(output).toLowerCase())throw Error('Use a separate source output');const result=transform(fs.readFileSync(input));if(fs.existsSync(output)){if(sha(fs.readFileSync(output))!==OUTPUT_SHA256)throw Error('Existing output differs');}else{fs.mkdirSync(path.dirname(path.resolve(output)),{recursive:true});fs.writeFileSync(output,result,{flag:'wx'});}return {source_sha256:SOURCE_SHA256,output_sha256:OUTPUT_SHA256};}
module.exports={SOURCE_SHA256,OUTPUT_SHA256,sha,once,patch,transform,prepare};
if(require.main===module){if(process.argv.length!==4){console.error('Usage: node patch-product-brand-preview.cjs <captured-frame.js> <new-output.js>');process.exitCode=1;}else{try{console.log(JSON.stringify(prepare(...process.argv.slice(2))));}catch(e){console.error(e.message);process.exitCode=1;}}}
