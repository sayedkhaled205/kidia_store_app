/* Keep only normalized public brand metadata for explicitly brand-filtered preview requests. */
'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const SOURCE_SHA256='fe68311452a50680a0876a76816df40ae8e66a888ab771ab108d740ed77a74cc',OUTPUT_SHA256='2ee7f3d43d579ae08669353852a0f9e36c40136e0b39b68690cb9abdc0851b8c';
const sha=v=>crypto.createHash('sha256').update(v).digest('hex');
function once(source,before,after){if(source.split(before).length!==2)throw Error('Non-unique controller brand anchor');return source.replace(before,after);}
function patch(source){
  const crlf=source.includes('\r\n');source=source.replaceAll('\r\n','\n');
  source=once(source,"        $brandData = $this->builderBrandData($store);\n        try {",`        $brandData = $this->builderBrandData($store);
        try {
            if (array_key_exists('brand', $dataQuery) && $store->platform !== 'woocommerce') {
                throw new \\RuntimeException('Brand product sources require WooCommerce.');
            }`);
  source=once(source,"                $allowed = ['search', 'include', 'exclude', 'category', 'tag', 'brand', 'parent', 'orderby', 'order', 'min_price', 'max_price', 'on_sale', 'featured', 'type', 'stock_status[]'];\n                $productQuery = ['per_page' => $perPage, 'page' => $page];",`                $allowed = ['search', 'include', 'exclude', 'category', 'tag', 'brand', 'parent', 'orderby', 'order', 'min_price', 'max_price', 'on_sale', 'featured', 'type', 'stock_status[]'];
                $productQuery = ['per_page' => $perPage, 'page' => $page];
                if (array_key_exists('brand', $dataQuery)) {
                    $brand = $dataQuery['brand'];
                    if ((!is_string($brand) && !is_int($brand)) || strlen((string) $brand) > 200
                        || !preg_match('/^[1-9][0-9]*(?:,[1-9][0-9]*)*$/D', (string) $brand)) {
                        throw new \\RuntimeException('Invalid selected product brand.');
                    }
                }`);
  source=once(source,"                            'brands', 'attributes', 'variations',\n                        ])) : null,",`                            'brands', 'attributes', 'variations',
                        ])) + (array_key_exists('brand', $dataQuery) && is_array(data_get($item, 'extensions.mobishop_cms.brands'))
                            ? ['extensions' => ['mobishop_cms' => ['brands' => data_get($item, 'extensions.mobishop_cms.brands')]]]
                            : []) : null,`);
  return crlf?source.replaceAll('\n','\r\n'):source;
}
function transform(bytes){if(sha(bytes)!==SOURCE_SHA256)throw Error('Pinned Dashboard source changed');const result=patch(bytes.toString('utf8'));if(sha(result)!==OUTPUT_SHA256)throw Error('Generated controller differs from reviewed output');return result;}
function prepare(input,output){if(path.resolve(input).toLowerCase()===path.resolve(output).toLowerCase())throw Error('Use separate output');const result=transform(fs.readFileSync(input));if(fs.existsSync(output)){if(sha(fs.readFileSync(output))!==OUTPUT_SHA256)throw Error('Existing output differs');}else{fs.mkdirSync(path.dirname(path.resolve(output)),{recursive:true});fs.writeFileSync(output,result,{flag:'wx'});}return {source_sha256:SOURCE_SHA256,output_sha256:OUTPUT_SHA256};}
module.exports={SOURCE_SHA256,OUTPUT_SHA256,sha,patch,transform,prepare};
if(require.main===module){try{if(process.argv.length!==4)throw Error('Usage: node patch-product-brand-controller.cjs <before.php> <new-output.php>');console.log(JSON.stringify(prepare(...process.argv.slice(2))));}catch(e){console.error(e.message);process.exitCode=1;}}
