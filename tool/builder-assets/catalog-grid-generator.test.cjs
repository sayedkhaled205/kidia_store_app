'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const {JSDOM}=require('jsdom');
const generator=require('./prepare-catalog-grid.cjs');
const baseline=process.env.KIDIA_CATALOG_BASELINE;
const contractPath=process.env.KIDIA_CATALOG_CONTRACT;
const sharedPath=process.env.KIDIA_CATALOG_SHARED;
const output=process.env.KIDIA_CATALOG_TEST_OUTPUT;
if(!baseline||!contractPath||!sharedPath||!output)throw new Error('Set KIDIA_CATALOG_BASELINE/CONTRACT/SHARED/TEST_OUTPUT to isolated local paths.');
const contract=JSON.parse(fs.readFileSync(contractPath,'utf8'));
const manifest=generator.prepare(baseline,contractPath,sharedPath,output);
const originalManifest=JSON.parse(fs.readFileSync(path.join(baseline,'manifest.json'),'utf8'));
const find=(values,pattern)=>Object.keys(values).find(name=>pattern.test(name));
const beforeAsset=pattern=>fs.readFileSync(path.join(baseline,'staged',find(originalManifest.outputs,pattern)),'utf8');
const afterAsset=pattern=>fs.readFileSync(path.join(output,'staged',find(manifest.outputs,pattern)),'utf8');
const originalHome=beforeAsset(/\/home-[^/]+\.html$/),newHome=afterAsset(/\/home-[^/]+\.html$/);
const originalFrame=beforeAsset(/\/screen-frame-[^/]+\.js$/),newFrame=afterAsset(/\/screen-frame-[^/]+\.js$/);
function cardDetails(source) {
 const bounds=generator.templateBounds(source),fragment=source.slice(bounds.start,bounds.end),dom=new JSDOM(fragment,{includeNodeLocations:true});
 const card=dom.window.document.querySelector('.mobishop-builder-block'),content=card.querySelector('.mobishop-builder-settings-content'),where=dom.nodeLocation(content);
 return {dom,card,content,bounds,fragment,outer:fragment.slice(0,where.startTag.endOffset)+'<CANONICAL_CONTROLS>'+fragment.slice(where.endTag.startOffset)};
}
function preview(source) {
 const anchor=source.indexOf('// Mirror the original plugin\'s build_api_data/build_api_block boundary.');
 const start=source.lastIndexOf('(function (host)',anchor),end=source.indexOf("}(typeof window === 'object' ? window : globalThis));",anchor)+"}(typeof window === 'object' ? window : globalThis));".length;
 assert.ok(start>=0&&end>start);const sandbox={module:{exports:{}},URL};vm.runInNewContext(source.slice(start,end),sandbox);const api=sandbox.module.exports;api.catalogFields=sandbox.KidiaCatalogGridFields;return api;
}
const oldPreview=preview(originalFrame),newPreview=preview(newFrame);
const plain=value=>JSON.parse(JSON.stringify(value));
const defaults=Object.fromEntries(contract.definition.fields.map(field=>[field.key,field.default]));
const complete=()=>({...defaults,card_outline_color:'#4ea999',margin_horizontal:0,block_radius:0,content_scale:100,block_background:'#FFFFFF'});

test('generated immutable chain and hashes reproduce from the verified current package',()=>{
 assert.equal(Object.keys(manifest.outputs).length,7);assert.equal(manifest.merchant_state_changed,false);assert.equal(manifest.index_last,true);
 assert.equal(manifest.preview_runtime_pending,true);assert.equal(manifest.hydration_migration_pending,false);
 assert.equal(manifest.baseline['index.html'],originalManifest.after_index_sha256);
 const repeated=generator.prepare(baseline,contractPath,sharedPath,output);assert.deepEqual(repeated,manifest);
 for(const [name,hash] of Object.entries(manifest.outputs))assert.equal(generator.sha(fs.readFileSync(path.join(output,'staged',name))),hash);
 const index=fs.readFileSync(path.join(output,'staged',manifest.review),'utf8');
 const shared=find(manifest.outputs,/shared-card-controls/),central=find(manifest.outputs,/original-central/),frameHtml=find(manifest.outputs,/^screen-frame.*html$/),frame=find(manifest.outputs,/\/screen-frame/);
 assert.ok(index.includes(shared)&&index.includes(central));assert.equal(afterAsset(/original-central/).split(frameHtml).length,3);
 const shell=fs.readFileSync(path.join(output,'staged',frameHtml),'utf8');assert.ok(shell.includes(shared)&&shell.includes(frame));
 assert.ok(newFrame.includes(manifest.editor));
});
test('only the existing Product Grid settings body changes; outer identity and other templates are exact',()=>{
 const old=cardDetails(originalHome),next=cardDetails(newHome);
 assert.equal(old.outer,next.outer);assert.equal(originalHome.slice(0,old.bounds.start),newHome.slice(0,next.bounds.start));assert.equal(originalHome.slice(old.bounds.end),newHome.slice(next.bounds.end));
 for(const selector of ['.mobishop-block-id','.mobishop-block-type','.mobishop-block-library-id','.mobishop-block-source-library-id','.mobishop-block-create-intent'])assert.equal(old.card.querySelector(selector)?.outerHTML,next.card.querySelector(selector)?.outerHTML);
 old.dom.window.close();next.dom.window.close();
});
test('actual PHP controls and their ordering/options/constraints are reused without a new/nested panel',()=>{
 const next=cardDetails(newHome),expected=new JSDOM(contract.controls.replaceAll('blocks[17]','blocks[987654321]'));
 const hidden=[...next.content.querySelectorAll('[data-catalog-legacy]')];assert.equal(hidden.length,4);
 assert.deepEqual(hidden.map(input=>input.dataset.catalogLegacy),manifest.legacy_hidden_fields);for(const field of hidden)assert.equal(field.type,'hidden');
 const fields=container=>[...container.querySelectorAll('input,select,textarea')].filter(input=>!input.hasAttribute('data-catalog-legacy')).map(input=>input.outerHTML);
 assert.deepEqual(fields(next.content),fields(expected.window.document));
 assert.equal(next.content.querySelectorAll('.mobishop-page-fields,.mobishop-builder-settings-content,.mobishop-unified-products').length,0);
 assert.equal(next.content.querySelectorAll('[name$="[share_style_across_app]"]').length,0);
 for(const field of contract.definition.fields){const nodes=next.content.querySelectorAll('[name$="[settings]['+field.key+']"]');assert.equal(nodes.length,field.type==='checkbox'?2:field.type==='product_position'?4:1,field.key);}
 next.dom.window.close();expected.window.close();
});
test('new preview outputs exactly the 58 canonical keys with original scalar types',()=>{
 assert.deepEqual(plain(newPreview.catalogFields),contract.catalog_fields);
 const settings=complete(),result=plain(newPreview.data('product_grid',settings,{}));
 assert.deepEqual(Object.keys(result.catalog_settings),contract.catalog_fields.map(field=>field.key));
 for(const field of contract.catalog_fields){assert.equal(typeof result.catalog_settings[field.key],field.type==='number'?'number':field.type==='checkbox'?'boolean':'string',field.key);assert.equal(result.catalog_settings[field.key],settings[field.key],field.key);}
 assert.equal(result.catalog_settings.card_outline_color,'#4ea999');assert.equal(result.source,'latest');assert.equal(result.limit,8);
});
test('zero, false, duplicate checkbox serialization, fractional numbers and colors survive canonical preview',()=>{
 const settings=complete();Object.assign(settings,{gap:'0',image_inset:'0',show_rating:['0'],show_price:['0','1'],quick_add_enabled:'',image_ratio:'1.15',columns:'2.5',card_outline_width:'0.25',card_outline_color:'#AbC',limit:'all',layout:'carousel',item_width:'115.5'});
 const data=plain(newPreview.data('product_grid',settings,{})),out=data.catalog_settings;
 assert.equal(out.gap,0);assert.equal(out.image_inset,0);assert.equal(out.show_rating,false);assert.equal(out.show_price,true);assert.equal(out.quick_add_enabled,false);assert.equal(out.image_ratio,1.15);assert.equal(out.columns,2.5);assert.equal(out.card_outline_width,.25);assert.equal(out.card_outline_color,'#AbC');assert.equal(data.limit,'all');assert.equal(data.item_width,115.5);
});
test('new numeric preview ranges come from the exported definition; old fallbacks do not change',()=>{
 for(const field of contract.definition.fields.filter(field=>field.type==='number')) {
  const settings=complete();settings[field.key]=field.max+10;const data=plain(newPreview.data('product_grid',settings,{}));assert.equal(data[field.key],field.max,field.key);
 }
 for(const type of ['product_grid','product_carousel','quick_links','image_banner'])for(const source of ['latest','manual','category']) {
  const settings={source,category_id:84,layout:'grid',limit:type==='product_grid'?'all':8,item_width:'115.5',image_ratio:'1.15',show_name:false,columns:2};
  assert.deepEqual(plain(newPreview.data(type,settings,{})),plain(oldPreview.data(type,settings,{})),type+'/'+source);
 }
});
test('incomplete or invalid canonical settings never invent a nested map/default merchant color',()=>{
 for(const field of contract.catalog_fields){if(field.key==='products_per_page')continue;const settings=complete();delete settings[field.key];assert.equal(newPreview.data('product_grid',settings,{}).catalog_settings,undefined,field.key);}
 for(const [key,value] of [['price_color','#abc\n'],['price_color','transparent'],['gap','1e1'],['gap',null],['gap',33],['pagination_mode','other'],['quick_add_enabled',null]]){const settings=complete();settings[key]=value;assert.equal(newPreview.data('product_grid',settings,{}).catalog_settings,undefined,key);}
 const settings=complete();delete settings.products_per_page;assert.equal(newPreview.data('product_grid',settings,{}).catalog_settings,undefined);
});
test('canonical fields stay visible under global sharing; historical Home behavior remains',()=>{
 const next=cardDetails(newHome);next.card.classList.add('kidia-shared-card-active');next.content.querySelector('.mobishop-builder-field').classList.add('kidia-shared-card-appearance','kidia-shared-card-invalid');
 next.content.insertAdjacentHTML('afterbegin','<p data-kidia-home-card-sharing><span data-kidia-shared-message>old</span></p>');
 const legacy=next.card.cloneNode(true);legacy.querySelector('[name$="[products_per_page]"]').closest('.mobishop-builder-field').remove();next.card.after(legacy);
 const sandbox={window:next.dom.window};vm.runInNewContext(afterAsset(/shared-card-controls/),sandbox);
 const api=next.dom.window.KidiaSharedCardControls;
 for(const status of [{known:true,enabled:true},{known:false,enabled:false},null]) {
  api.apply(next.dom.window.document,status,()=>{});
  assert.equal(next.card.classList.contains('kidia-shared-card-active'),false);assert.equal(next.card.querySelectorAll('.kidia-shared-card-appearance,.kidia-shared-card-invalid,[data-kidia-home-card-sharing]').length,0);
 }
 api.apply(next.dom.window.document,{known:true,enabled:true},()=>{});assert.equal(legacy.classList.contains('kidia-shared-card-active'),true);assert.ok(legacy.querySelector('[data-kidia-home-card-sharing]'));
 api.apply(next.dom.window.document,{known:true,enabled:false},()=>{});assert.equal(legacy.classList.contains('kidia-shared-card-active'),false);
 next.dom.window.close();
});
test('sharing status supplies the existing Catalog settings and uses final checkbox values without fetching',()=>{
 const sandbox={};vm.runInNewContext(afterAsset(/shared-card-controls/),sandbox);const api=sandbox.KidiaSharedCardControls;
 const actual=complete();actual.share_style_across_app=true;
 const layout=api.fromLayout({elements:[{id:'product_grid',settings:actual}]});
 assert.equal(layout.enabled,true);assert.deepEqual(plain(layout.settings),actual);assert.notEqual(layout.settings,actual);
 const entries=[['layout[elements][3][id]','product_grid'],['layout[elements][3][settings][share_style_across_app]','0'],['layout[elements][3][settings][share_style_across_app]','1']];
 for(const [key,value] of Object.entries(actual))if(key!=='share_style_across_app')entries.push(['layout[elements][3][settings]['+key+']',String(value)]);
 entries.push(['layout[header][settings][title]','unrelated'],['csrf_token','not-a-grid-field']);
 const saved=api.fromEntries({entries});assert.equal(saved.enabled,true);assert.equal(saved.settings.share_style_across_app,'1');assert.equal(saved.settings.card_outline_color,'#4ea999');assert.equal(saved.settings.products_per_page,'12');assert.equal(Object.hasOwn(saved.settings,'csrf_token'),false);assert.equal(Object.hasOwn(saved.settings,'title'),true);assert.equal(saved.settings.title,'');
 assert.deepEqual(plain(api.fromEntries({entries:[]})),{known:true,enabled:false,settings:{}});assert.equal(api.fromEntries(null),null);
});
test('hydration and other page loading code stay untouched by the generated preview helper',()=>{
 const marker='  function applyHome(root, saved, setValue) {';const start=originalFrame.indexOf(marker),end=originalFrame.indexOf('\n  }',start)+4;
 assert.ok(start>=0);assert.ok(newFrame.includes(originalFrame.slice(start,end)));
 assert.equal(newFrame.includes("'catalog-builder': ['app-builder.js', 'settings-sections.js', 'chrome-layout.js', 'page-builder.js']"),true);
});
test('changed baseline source is rejected before producing output',()=>{
 const fixture=path.join(output,'cas-fixture');fs.mkdirSync(path.join(fixture,'staged'),{recursive:true});
 fs.copyFileSync(path.join(baseline,'manifest.json'),path.join(fixture,'manifest.json'));
 for(const name of Object.keys(originalManifest.outputs)){const target=path.join(fixture,'staged',name);fs.mkdirSync(path.dirname(target),{recursive:true});fs.copyFileSync(path.join(baseline,'staged',name),target);}
 const home=find(originalManifest.outputs,/\/home-[^/]+\.html$/);fs.appendFileSync(path.join(fixture,'staged',home),'changed');
 assert.throws(()=>generator.prepare(fixture,contractPath,sharedPath,path.join(output,'rejected')),/Baseline hash mismatch/);
});
