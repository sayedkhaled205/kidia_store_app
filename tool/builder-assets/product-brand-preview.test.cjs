'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const generator=require('./patch-product-brand-preview.cjs');
const sourcePath=process.env.KIDIA_BRAND_FRAME;if(!sourcePath)throw Error('Set KIDIA_BRAND_FRAME to the pinned captured preview source.');
const before=fs.readFileSync(sourcePath,'utf8'),after=generator.patch(before),plain=v=>JSON.parse(JSON.stringify(v));
function contract(source){const marker=source.indexOf('// Mirror the original plugin'),start=source.lastIndexOf('(function (host)',marker),end=source.indexOf("}(typeof window === 'object' ? window : globalThis));",marker)+"}(typeof window === 'object' ? window : globalThis));".length;assert(start>=0&&end>start);const context={module:{exports:{}},URL};vm.runInNewContext(source.slice(start,end),context);return context.module.exports;}
function catalog(source){const marker=source.indexOf('scope.KidiaHomeCatalogPreview301 ='),start=source.lastIndexOf('(function(scope)',marker),end=source.indexOf('\n',source.indexOf('})(typeof window',marker));assert(start>=0&&end>marker);const context={};vm.runInNewContext(source.slice(start,end),context);return context.KidiaHomeCatalogPreview301;}
const oldContract=contract(before),newContract=contract(after),oldCatalog=catalog(before),newCatalog=catalog(after);
const settings={source:'brand',brand_id:'7',category_id:'83',limit:'8',items:[],action_type:'',action_value:''};
test('brand preview produces typed query and automatic More only for WooCommerce',()=>{
  const data=plain(newContract.data('product_grid',settings,{platform:'woocommerce'}));
  assert.deepEqual(data.catalog_query,{kind:'products',mode:'brand',brand_id:7,limit:8,sort:'newest'});assert(!Object.hasOwn(data,'brand_id'));assert.deepEqual(data.view_all_action,{type:'brand',value:'7'});
  for(const platform of ['shopify','odoo',undefined]){const invalid=plain(newContract.data('product_grid',settings,{platform}));assert(!invalid.catalog_query);assert.deepEqual(invalid.items,[]);assert.equal(invalid.view_all_action,null);}
  const custom=plain(newContract.data('product_grid',{...settings,action_type:'category',action_value:'83'},{platform:'woocommerce'}));assert.deepEqual(custom.view_all_action,{type:'category',value:'83'});
});
test('invalid brand IDs never become an unfiltered query or preview descriptor',()=>{
  for(const brand_id of ['',0,'0',-1,2.5,'2.5','NaN','1e2','007',null,[]]){assert.equal(newCatalog.query({...settings,brand_id}),null);const data=plain(newContract.data('product_grid',{...settings,brand_id},{platform:'woocommerce'}));assert(!data.catalog_query);assert.deepEqual(data.items,[]);}
  assert.deepEqual(plain(newCatalog.query(settings)),{page:1,per_page:8,orderby:'date',order:'desc',brand:'7'});
});
test('all existing nonbrand preview query and data remain byte-equivalent',()=>{
  for(const source of ['latest','category','manual','on_sale','featured','best_selling','top_rated'])for(const type of ['product_grid','product_carousel']){const saved={source,category_id:83,product_ids:'42,17',limit:8,items:[],layout:'carousel',show_arrows:true,arrow_position:'sides'};assert.deepEqual(plain(newContract.data(type,saved,{platform:'woocommerce'})),plain(oldContract.data(type,saved,{platform:'woocommerce'})));assert.deepEqual(plain(newCatalog.query(saved)),plain(oldCatalog.query(saved)));}
  const latest=plain(newContract.data('product_grid',{source:'latest',brand_id:0},{platform:'woocommerce'}));assert(!Object.hasOwn(latest,'brand_id'));
});
const settle=()=>new Promise(resolve=>setImmediate(resolve));
const product=(id,brand)=>({id,store_api_product:{brands:[{id:brand,name:'Brand '+brand}]}});
test('two brands and stores retain separate live query caches without local filtering',async()=>{
  const calls=[];const preview=newCatalog.create({fetchProducts:async(store,query)=>{calls.push([store,plain(query)]);return [product(Number(query.brand)*10,Number(query.brand))];},changed(){}});
  preview.read('store-A',settings);preview.read('store-A',{...settings,brand_id:9});await settle();
  assert.deepEqual(plain(preview.read('store-A',settings)).map(p=>p.id),[70]);assert.deepEqual(plain(preview.read('store-A',{...settings,brand_id:9})).map(p=>p.id),[90]);
  preview.read('store-B',settings);await settle();assert.equal(calls.length,3);assert.equal(calls[2][0],'store-B');assert.equal(preview.status().error,'');
});
test('ignored brand filters or absent metadata fail closed; normalized extension remains supported',async()=>{
  for(const items of [[product(42,9)],[{id:42}], [{id:42,store_api_product:{brands:[]}}]]){
    const preview=newCatalog.create({fetchProducts:async()=>items,changed(){}});preview.read('store',settings);await settle();assert.deepEqual(plain(preview.read('store',settings)),[]);assert.match(preview.status().error,/selected brand/);
  }
  const preview=newCatalog.create({fetchProducts:async()=>[{id:42,store_api_product:{brands:[],extensions:{mobishop_cms:{brands:[{id:7,name:'Kidia'}]}}}}],changed(){}});preview.read('store',settings);await settle();assert.equal(preview.read('store',settings).length,1);assert.equal(preview.status().error,'');
});
test('source pins and repeated patch application fail closed',()=>{assert.equal(generator.sha(before),generator.SOURCE_SHA256);assert.equal(generator.sha(after),generator.OUTPUT_SHA256);assert.throws(()=>generator.patch(after),/Non-unique/);assert.throws(()=>generator.transform(Buffer.from(before+'\n')),/Pinned/);});
