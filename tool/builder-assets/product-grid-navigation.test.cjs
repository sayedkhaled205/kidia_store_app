/** Execute captured V3 editor functions and the real PHP-rendered Home controls. */
'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),os=require('node:os'),vm=require('node:vm');
const {JSDOM}=require('jsdom');
const generator=require('./prepare-product-grid-navigation.cjs');
const {sha,editorFunction,templateBounds}=require('./prepare-catalog-grid.cjs');
const baseline=process.env.KIDIA_GRID_NAV_BASELINE,contractPath=process.env.KIDIA_GRID_NAV_CONTRACT,homePath=process.env.KIDIA_GRID_NAV_HOME;
if(!baseline||!contractPath||!homePath)throw new Error('Set KIDIA_GRID_NAV_BASELINE/CONTRACT/HOME to verified isolated local inputs.');
const scratch=fs.mkdtempSync(path.join(os.tmpdir(),'grid-nav-tests-')),output=path.join(scratch,'package');
const manifest=generator.prepare(baseline,contractPath,homePath,output),before=JSON.parse(fs.readFileSync(path.join(baseline,'manifest.json'),'utf8')),contract=JSON.parse(fs.readFileSync(contractPath,'utf8'));
const find=(map,re)=>{const names=Object.keys(map).filter(name=>re.test(name));assert.equal(names.length,1,String(re));return names[0];};
const asset=(re,current=true)=>{const pkg=current?output:baseline,map=current?manifest.outputs:before.outputs;return fs.readFileSync(path.join(pkg,'staged',find(map,re)),'utf8');};
const home=asset(/\/home-product-nav-[^/]+\.html$/),editor=asset(/\/home-product-nav-[^/]+\.js$/),frame=asset(/\/screen-frame-product-nav-[^/]+\.js$/);
function preview(source){const marker=source.indexOf('// Mirror the original plugin\'s build_api_data/build_api_block boundary.');const start=source.lastIndexOf('(function (host)',marker),ending="}(typeof window === 'object' ? window : globalThis));",end=source.indexOf(ending,marker)+ending.length;assert.ok(start>=0&&end>start);const context={module:{exports:{}},URL};vm.runInNewContext(source.slice(start,end),context);return context.module.exports;}
const oldPreview=preview(asset(/\/screen-frame-grid-editor-[^/]+\.js$/,false)),newPreview=preview(frame);
const plain=value=>JSON.parse(JSON.stringify(value));
const defaults=()=>Object.fromEntries(contract.definition.fields.map(field=>[field.key,field.default]));
const nav=['show_arrows','arrow_style','arrow_position','arrow_size','arrow_color','arrow_background'];
function harness(t,overrides={}){
 const bounds=templateBounds(home),dom=new JSDOM('<form>'+home.slice(bounds.start,bounds.end)+'</form>',{runScripts:'outside-only',url:'https://builder.test/'});t.after(()=>dom.window.close());const w=dom.window,card=w.document.querySelector('[data-type="product_grid"]');
 const input=key=>card.querySelector((key==='show_arrows'?'input[type="checkbox"]':'')+'[name$="[settings]['+key+']"]');
 for(const [key,value] of Object.entries(overrides)){const element=input(key);assert.ok(element,key);if(element.type==='checkbox')element.checked=Boolean(value);else element.value=String(value);}
 w.eval('var actionChoices={category:[]};'+editorFunction(editor,'refreshUnifiedProducts')+';window.refresh=refreshUnifiedProducts;');w.refresh(card);
 const visible=key=>!input(key).closest('.mobishop-builder-field').hidden;
 const saved=()=>Object.fromEntries(new w.FormData(w.document.querySelector('form')).entries());
 return {w,card,input,visible,saved};
}
test.after(()=>fs.rmSync(scratch,{recursive:true,force:true}));
test('immutable dependency hashes and index-last topology preserve Integrations and V3',()=>{
 for(const [name,hash] of Object.entries(manifest.outputs))assert.equal(sha(fs.readFileSync(path.join(output,'staged',name))),hash,name);
 assert.equal(manifest.baseline['index.html'],generator.INDEX_SHA256);assert.equal(manifest.baseline[generator.HOME_PATH],generator.HOME_SHA256);assert.equal(manifest.index_last,true);assert.equal(manifest.merchant_state_changed,false);assert.equal(manifest.preview_runtime_prefix,before.preview_runtime_prefix);
 const central=asset(/\/original-central-product-nav-[^/]+\.js$/),htmlName=find(manifest.outputs,/^screen-frame-product-nav-.*\.html$/);assert.equal(central.split(htmlName).length,3);assert.ok(central.includes('integrations'));assert.ok(central.includes('builder'));
});
test('Home replaces only its Product Grid settings template, not section identity or other templates',()=>{
 const original=fs.readFileSync(homePath,'utf8'),a=templateBounds(original),b=templateBounds(home);assert.equal(home.slice(0,b.start),original.slice(0,a.start));assert.equal(home.slice(b.end),original.slice(a.end));
 const oldDom=new JSDOM(original.slice(a.start,a.end)),newDom=new JSDOM(home.slice(b.start,b.end));
 for(const selector of ['.mobishop-block-id','.mobishop-block-type','.mobishop-block-library-id','.mobishop-block-create-intent'])assert.equal(newDom.window.document.querySelector(selector)?.outerHTML,oldDom.window.document.querySelector(selector)?.outerHTML);
 oldDom.window.close();newDom.window.close();
});
test('six Home-only controls use the exported canonical definition without expanding Catalog',t=>{
 const h=harness(t);assert.equal(contract.catalog_fields.length,58);for(const key of nav){assert(!contract.catalog_fields.some(field=>field.key===key));assert.equal(h.card.querySelectorAll('[name$="[settings]['+key+']"]').length,key==='show_arrows'?2:1,key);}
});
test('navigation hides in grid and reveals arrow details only for an enabled horizontal row',t=>{
 const h=harness(t,{layout:'grid',show_arrows:false});for(const key of nav)assert.equal(h.visible(key),false,key);
 h.input('layout').value='carousel';h.input('layout').dispatchEvent(new h.w.Event('change',{bubbles:true}));assert(h.visible('show_arrows'));for(const key of nav.slice(1))assert(!h.visible(key),key);
 h.input('show_arrows').checked=true;h.input('show_arrows').dispatchEvent(new h.w.Event('change',{bubbles:true}));for(const key of nav)assert(h.visible(key),key);
});
test('layout and enable switches preserve colors, positions and sizes through serialization',t=>{
 const values={layout:'carousel',show_arrows:true,arrow_style:'plain',arrow_position:'bottom',arrow_size:29.5,arrow_color:'#123456',arrow_background:'#ABCDEF'},h=harness(t,values);
 const before=h.saved();h.input('layout').value='grid';h.input('layout').dispatchEvent(new h.w.Event('change',{bubbles:true}));for(const key of nav)assert.equal(h.saved()[h.input(key).name],before[h.input(key).name],key);
 h.input('layout').value='carousel';h.input('show_arrows').checked=false;h.input('show_arrows').dispatchEvent(new h.w.Event('change',{bubbles:true}));for(const key of nav.slice(1))assert.equal(h.saved()[h.input(key).name],before[h.input(key).name],key);assert.equal(h.saved()[h.input('show_arrows').name],'0');
 h.input('show_arrows').checked=true;h.input('show_arrows').dispatchEvent(new h.w.Event('change',{bubbles:true}));assert.equal(h.saved()[h.input('show_arrows').name],'1');
});
test('repeated refresh does not clone controls or overwrite saved choices',t=>{
 const h=harness(t,{layout:'carousel',show_arrows:true,arrow_style:'rounded',arrow_position:'bottom'}),before=h.saved();for(let i=0;i<5;i++)h.w.refresh(h.card);assert.deepEqual(h.saved(),before);for(const key of nav)assert.equal(h.card.querySelectorAll('[name$="[settings]['+key+']"]').length,key==='show_arrows'?2:1);
});
test('captured settings script groups row controls in Actions & Navigation without moving card icons',t=>{
 const h=harness(t,{layout:'carousel',show_arrows:true});
 const sections=asset(/\/settings-product-nav-[^/]+\.js$/);h.w.eval(sections);h.w.document.dispatchEvent(new h.w.Event('DOMContentLoaded'));
 for(const key of nav){let node=h.input(key).closest('.mobishop-builder-field').previousElementSibling;while(node&&!node.classList.contains('mobishop-settings-section-title'))node=node.previousElementSibling;assert.ok(node&&node.classList.contains('mobishop-settings-section-title--carousel_actions'),key);}
 assert.equal(h.card.querySelectorAll('.mobishop-product-icon-panel--quick_add').length,1);assert.equal(h.card.querySelectorAll('.mobishop-product-icon-panel--carousel_wishlist').length,1);
});
test('preview forwards Home navigation, clamps size and preserves every Catalog key',()=>{
 const saved={...defaults(),layout:'carousel',show_arrows:['0','1'],arrow_style:'plain',arrow_position:'bottom',arrow_size:'27.5',arrow_color:'#abc',arrow_background:'#ABCDEF'},data=plain(newPreview.data('product_grid',saved,{}));assert.equal(data.show_arrows,true);assert.equal(data.arrow_size,27.5);assert.equal(data.arrow_position,'bottom');assert.equal(data.arrow_style,'plain');assert.equal(data.arrow_color,'#abc');assert.equal(Object.keys(data.catalog_settings).length,58);for(const key of nav)assert(!Object.hasOwn(data.catalog_settings,key));
 for(const [value,expected] of [[0,16],[99,36]])assert.equal(newPreview.data('product_grid',{...saved,arrow_size:value},{}).arrow_size,expected);
});
test('invalid preview colors/enums safely fall back and checked 0 stays false',()=>{
 const data=plain(newPreview.data('product_grid',{...defaults(),show_arrows:'0',arrow_style:'square',arrow_position:'header',arrow_color:'red',arrow_background:'javascript:x'},{}));assert.equal(data.show_arrows,false);assert.equal(data.arrow_style,'circle');assert.equal(data.arrow_position,'sides');assert.equal(data.arrow_color,'#1F2933');assert.equal(data.arrow_background,'#FFFFFF');
});
test('legacy settings with no navigation remain identical; Quick Links and other blocks are untouched',()=>{
 const saved=defaults();for(const key of nav)delete saved[key];for(const type of ['product_grid','product_carousel','quick_links','image_banner'])assert.deepEqual(plain(newPreview.data(type,saved,{})),plain(oldPreview.data(type,saved,{})),type);
});
test('foreign/tampered source pins fail before an output is created',()=>{
 const fake=path.join(scratch,'bad-baseline');fs.mkdirSync(fake);fs.writeFileSync(path.join(fake,'manifest.json'),JSON.stringify({...before,after_index_sha256:'0'.repeat(64)}));const destination=path.join(scratch,'must-not-exist');assert.throws(()=>generator.prepare(fake,contractPath,homePath,destination),/Reconcile/);assert.equal(fs.existsSync(destination),false);
 const wrongHome=path.join(scratch,'changed-home.html');fs.writeFileSync(wrongHome,'unreviewed');assert.throws(()=>generator.prepare(baseline,contractPath,wrongHome,destination),/Home template differs/);assert.equal(fs.existsSync(destination),false);
});
