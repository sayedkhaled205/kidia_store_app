'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs'), path=require('node:path'), crypto=require('node:crypto');
const {JSDOM,VirtualConsole}=require('jsdom');
const packagePath=process.env.KIDIA_REVIEW_PACKAGE || process.env.KIDIA_CATALOG_TEST_OUTPUT;
const contractPath=process.env.KIDIA_CATALOG_CONTRACT;
if(!packagePath||!contractPath||!process.env.KIDIA_CATALOG_BASELINE)throw new Error('Set KIDIA_REVIEW_PACKAGE (or KIDIA_CATALOG_TEST_OUTPUT), KIDIA_CATALOG_CONTRACT and KIDIA_CATALOG_BASELINE to verified isolated local paths.');
const manifest=JSON.parse(fs.readFileSync(path.join(packagePath,'manifest.json'),'utf8'));
const contract=JSON.parse(fs.readFileSync(contractPath,'utf8'));
const sha=b=>crypto.createHash('sha256').update(b).digest('hex');
function asset(pattern) {
  const names=Object.keys(manifest.outputs).filter(n=>pattern.test(n));
  assert.equal(names.length,1,String(pattern));
  const bytes=fs.readFileSync(path.join(packagePath,'staged',names[0]));
  assert.equal(sha(bytes),manifest.outputs[names[0]],names[0]);
  return bytes.toString('utf8');
}
const frame=asset(/\/screen-frame-[^/]+\.js$/),editor=asset(/\/home-[^/]+\.js$/),home=asset(/\/home-[^/]+\.html$/),shared=asset(/shared-card-controls/);
function declaration(source,name,indent='  ') {
  const re=new RegExp('^'+indent+(name==='hydrate'?'async ':'(?:async )?')+'function '+name+'\\(','m'), found=re.exec(source);
  assert.ok(found,'function '+name);
  const end=source.indexOf('\n'+indent+'}',found.index)+indent.length+3;
  assert.ok(end>found.index,'end '+name);
  return source.slice(found.index,end);
}
const plain=value=>JSON.parse(JSON.stringify(value));
const defaults=Object.fromEntries(contract.definition.fields.map(f=>[f.key,f.default]));
function settings(overrides={}) {return {...defaults,margin_horizontal:7,block_radius:4,content_scale:100,block_background:'#abcdef',title:'Products',subtitle:'Subheading',title_ar:'منتجات',title_en:'Products',subtitle_ar:'اختيارات',subtitle_en:'Selected',source:'manual',product_ids:'42,17',category_id:84,limit:'all',action_type:'category',action_value:'84',card_outline_color:'#123456',card_outline_width:0.75,columns:2,gap:0,image_inset:0,show_rating:false,show_price:true,quick_add_enabled:false,quick_add_position:'top_start',product_wishlist_position:'bottom_end',space_up:17,space_down:9,...overrides};}
function block(saved) {return {id:'existing_grid_8',library_id:'existing_library_8',source_library_id:'',create_intent:'',type:'product_grid',name:'Existing grid',enabled:true,status:'published',order:1,settings:saved};}
function state(blocks) {return {entries:[['action','mobishop_save_home_builder'],['blocks_payload_encoding','base64'],['blocks_payload',Buffer.from(JSON.stringify(blocks)).toString('base64')]]};}
function decode(entries) {const encoded=new Map(entries).get('blocks_payload');assert.ok(encoded,'serialized blocks_payload exists');return JSON.parse(Buffer.from(encoded,'base64').toString('utf8'));}
function payload(blocks,status={known:true,enabled:true,settings:settings({card_outline_color:'#3a7b6e',space_up:0,space_down:0})}) {return {store:{public_id:'test-store',connection_status:'connected'},identity:{primary_color:'#347a89'},shared_card_style:status,settings:state(blocks)};}
async function harness(t,editorSource=editor) {
  const errors=[];const console=new VirtualConsole();console.on('jsdomError',e=>errors.push(e.message));
  const dom=new JSDOM('<!doctype html><div id="root">'+home+'</div><div id="mobishop-flutter-preview"></div>',{url:'https://builder.test/?screen=home-builder',runScripts:'outside-only',pretendToBeVisual:true,virtualConsole:console});
  t.after(()=>dom.window.close());
  const w=dom.window,root=w.document.getElementById('root');
  w.TextEncoder=TextEncoder;w.TextDecoder=TextDecoder;
  root.querySelector('#mobishop-home-builder').replaceChildren();
  const main=frame.indexOf("(function () {\r\n  'use strict';\r\n\r\n  const params");
  const mainLF=frame.indexOf("(function () {\n  'use strict';\n\n  const params");
  const offset=main<0?mainLF:main;assert.ok(offset>0,'actual helper prefix boundary');
  w.eval(frame.slice(0,offset));
  w.eval(shared);
  w.eval('var root=document.getElementById("root"); var screen="home-builder";\n'+['valuesByName','scalarBooleanCheckboxes','setHydratedFieldValue','updateDestinationWarnings','hydrate','serialize'].map(n=>declaration(frame,n)).join('\n'));
  const migrationStart=frame.indexOf('(function (host)',frame.indexOf('function updateDestinationWarnings'));
  const migrationEnd=frame.indexOf("})(typeof window === 'undefined' ? globalThis : window);",migrationStart)+"})(typeof window === 'undefined' ? globalThis : window);".length;
  assert.ok(migrationStart>0&&migrationEnd>migrationStart);w.eval(frame.slice(migrationStart,migrationEnd));
  w.KidiaActionValueRequired.prepare(root);w.KidiaHomeHeadings.prepare(root);w.KidiaProductOutline.prepare(root);
  w.mobishopHomeBuilder={actionChoices:{category:[{value:'10',label:'Baby essentials',parent:0},{value:'84',label:'Chairs',parent:10},{value:'83',label:'Clothes',parent:0}],product:[{value:'42',label:'Item42'},{value:'17',label:'Item17'}],brand:[],collection:[]}};
  w.eval(editorSource);
  async function settle(){await new Promise(resolve=>w.setTimeout(resolve,15));}
  const form=root.querySelector('#mobishop-home-builder-form');
  function fields(key){return [...root.querySelectorAll('.mobishop-builder-block [name$="[settings]['+key+']"]')];}
  function field(key){return fields(key).find(f=>f.type!=='hidden')||fields(key)[0];}
  function edit(key,value){const f=field(key);assert.ok(f,key);if(f.type==='checkbox')f.checked=value;else if(f.type==='radio')fields(key).forEach(f=>f.checked=f.value===value);else f.value=String(value);f.dispatchEvent(new w.Event('input',{bubbles:true}));f.dispatchEvent(new w.Event('change',{bubbles:true}));}
  async function hydrate(p){await w.hydrate(p);w.KidiaSharedCardControls.apply(root,p.shared_card_style,()=>{});await settle();}
  function ordinarySave(){form.dispatchEvent(new w.Event('submit',{bubbles:true,cancelable:true}));return w.serialize(form);}
  function flush(){return w.serialize(form);}
  function invalid(){return [...root.querySelectorAll('.mobishop-builder-block input,.mobishop-builder-block select')].filter(f=>!f.checkValidity()).map(f=>({name:f.name,value:f.value,step:f.step,message:f.validationMessage}));}
  async function readback(saved){w.KidiaApplicationSave.applyHome(root,{entries:saved},(f,v)=>w.setHydratedFieldValue(f,v));await settle();}
  return {w,root,form,errors,fields,field,edit,hydrate,ordinarySave,flush,invalid,readback,settle};
}
function assertValues(h,expected,keys=Object.keys(expected)) {
  for(const key of keys){const f=h.field(key);if(!f)continue;const actual=f.type==='checkbox'?f.checked:f.type==='radio'?h.fields(key).find(x=>x.checked)?.value:f.value;const normalized=value=>f.type==='color'?String(value).toLowerCase():String(value);assert.equal(normalized(actual),normalized(expected[key]),'hydrated '+key);}
}

test('actual generated hydrate keeps explicitly saved outline color through native input/change handlers',async t=>{
  const h=await harness(t),saved=settings();await h.hydrate(payload([block(saved)]));
  assert.equal(h.field('card_outline_color').value,'#123456');
  assertValues(h,saved);assert.deepEqual(h.errors,[]);
});
test('ordinary save and readback preserve complete canonical controls, false/zero/radio and source/actions',async t=>{
  const h=await harness(t),saved=settings();await h.hydrate(payload([block(saved)]));
  h.edit('card_outline_color','#2468ac');h.edit('quick_add_enabled',true);h.edit('quick_add_enabled',false);h.edit('show_price',false);h.edit('quick_add_position','bottom_start');h.edit('image_inset',0);h.edit('card_outline_width',0.25);await h.settle();
  const entries=h.ordinarySave(),b=decode(entries)[0];
  assert.equal(b.id,'existing_grid_8');assert.equal(b.library_id,'existing_library_8');assert.equal(b.settings.quick_add_enabled,'');assert.equal(b.settings.show_price,'');assert.equal(b.settings.image_inset,'0');assert.equal(b.settings.card_outline_width,'0.25');assert.equal(b.settings.card_outline_color,'#2468ac');assert.equal(b.settings.quick_add_position,'bottom_start');assert.equal(b.settings.source,'manual');assert.equal(b.settings.product_ids,'42,17');assert.equal(b.settings.action_type,'category');assert.equal(b.settings.action_value,'84');
  await h.readback(entries);assert.equal(h.field('quick_add_enabled').checked,false);assert.equal(h.field('show_price').checked,false);assert.equal(h.fields('show_price').find(f=>f.type==='hidden').value,'0');
  const reload=await harness(t);await reload.hydrate({...payload([]),settings:{entries}});assert.equal(reload.field('card_outline_color').value,'#2468ac');assert.equal(reload.field('show_price').checked,false);assert.equal(reload.field('action_value').value,'84');assert.deepEqual(reload.invalid(),[]);assert.deepEqual(h.errors,[]);assert.deepEqual(reload.errors,[]);
});
test('Publish flush reads current unsaved values without relying on a prior form submit',async t=>{
  const h=await harness(t);await h.hydrate(payload([block(settings())]));
  h.ordinarySave();h.edit('pagination_label','Fresh unsaved label');h.edit('card_outline_width',0.25);
  const current=decode(h.flush())[0];assert.equal(current.settings.pagination_label,'Fresh unsaved label');assert.equal(current.settings.card_outline_width,'0.25');
});
test('legacy migration runs before insertion and preserves Home values while taking real shared appearance',async t=>{
  const h=await harness(t);const old={title:'Old section',subtitle:'',title_ar:'قديم',title_en:'Old',subtitle_ar:'',subtitle_en:'',source:'manual',product_ids:'42,17',category_id:84,limit:'all',layout:'grid',item_width:168,show_view_all:false,view_all_label:'',action_type:'category',action_value:'84',columns:3,show_name:false,show_price:true,show_regular_price:false,show_rating:false,show_badge:false,margin_top:0,margin_bottom:0,space_up:17,space_down:9,padding_vertical:0,padding_horizontal:0,margin_horizontal:7,block_radius:0,content_scale:100,block_background:'#abcdef',card_radius:20};
  await h.hydrate(payload([block(old)]));assert.equal(h.field('products_per_page').value,'12');assert.equal(h.field('card_outline_color').value,'#3a7b6e');assert.equal(h.field('space_up').value,'17');assert.equal(h.field('space_down').value,'9');assert.equal(h.field('show_name').checked,false);assert.equal(h.field('columns').value,'3');assert.equal(h.field('product_ids').value,'42,17');
  assert.equal(h.root.querySelectorAll('.kidia-shared-card-appearance,.kidia-shared-card-invalid,[data-kidia-home-card-sharing]').length,0);assert.deepEqual(h.invalid(),[]);
});
test('unavailable migration data rejects before inserting a section with invented defaults',async t=>{
  const h=await harness(t);await assert.rejects(h.hydrate(payload([block({source:'latest',limit:8})],{known:false})),/Catalog Product Grid/);assert.equal(h.root.querySelectorAll('.mobishop-builder-block').length,0);
});
test('fractional values accepted by current Catalog editor remain valid in Home',async t=>{
  const h=await harness(t);await h.hydrate(payload([block(settings({card_outline_width:0.75,item_width:168.5,image_ratio:1.2}))]));assert.deepEqual(h.invalid(),[]);
});
test('original active product source and destination validation survive editor reuse',async t=>{
  const h=await harness(t);await h.hydrate(payload([block(settings())]));
  h.edit('product_ids','');h.edit('action_value','');await h.settle();
  assert.ok(h.invalid().some(f=>f.name.endsWith('[product_ids]')),'empty manual selection is rejected');
  assert.ok(h.invalid().some(f=>f.name.endsWith('[action_value]')),'empty category action is rejected');
  h.edit('product_ids','42,17');h.edit('action_value','84');await h.settle();assert.deepEqual(h.invalid(),[]);
});
test('migrated section survives unavailable Catalog settings on a full reload',async t=>{
  const h=await harness(t);await h.hydrate(payload([block(settings())],null));h.edit('card_outline_color','#204060');h.edit('space_up',17);
  const entries=h.ordinarySave();const reload=await harness(t);await reload.hydrate({...payload([],null),settings:{entries}});
  assert.equal(reload.field('card_outline_color').value,'#204060');assert.equal(reload.field('space_up').value,'17');assert.deepEqual(reload.invalid(),[]);
});
test('pinned live editor is byte-identical outside the intended Product Grid helper',()=>{
  const baseline=process.env.KIDIA_CATALOG_BASELINE;
  assert.ok(baseline,'Set KIDIA_CATALOG_BASELINE to the pinned live package');
  const before=JSON.parse(fs.readFileSync(path.join(baseline,'manifest.json'),'utf8'));
  const name=Object.keys(before.outputs).find(n=>/\/home-[^/]+\.js$/.test(n));
  const bytes=fs.readFileSync(path.join(baseline,'staged',name));assert.equal(sha(bytes),before.outputs[name]);
  const original=bytes.toString('utf8');
  const strip=s=>s.replace(declaration(s,'refreshUnifiedProducts','\t'),'<PRODUCT_GRID_HELPER>');
  assert.equal(strip(editor),strip(original));
  assert.ok(editor.includes('window.MobiShopSerializeHomeBlocks = serializeBlocks;'));
});

test('named category and subcategory choices survive actual ordinary save and full hydration',async t=>{
  const h=await harness(t);await h.hydrate(payload([block(settings({source:'category',category_id:84}))]));
  const source=h.root.querySelector('[data-grid-source-choice]');
  const category=h.root.querySelector('[data-grid-category-choice]');
  assert.equal(source.value,'subcategory');assert.equal(category.selectedOptions[0].textContent,'Baby essentials / Chairs');
  source.value='category';source.dispatchEvent(new h.w.Event('change',{bubbles:true}));
  assert.equal(h.field('source').value,'category');assert.equal(h.field('category_id').value,'');assert.equal(category.checkValidity(),false);
  category.value='83';category.dispatchEvent(new h.w.Event('change',{bubbles:true}));await h.settle();
  const entries=h.ordinarySave(),saved=decode(entries)[0];assert.equal(saved.settings.source,'category');assert.equal(saved.settings.category_id,'83');
  assert.equal(Object.keys(saved.settings).some(key=>/choice|subcategory/.test(key)),false);
  const reload=await harness(t);await reload.hydrate({...payload([]),settings:{entries}});
  assert.equal(reload.root.querySelector('[data-grid-source-choice]').value,'category');assert.equal(reload.root.querySelector('[data-grid-category-choice]').value,'83');
  const nextSource=reload.root.querySelector('[data-grid-source-choice]');nextSource.value='subcategory';nextSource.dispatchEvent(new reload.w.Event('change',{bubbles:true}));
  const nextCategory=reload.root.querySelector('[data-grid-category-choice]');nextCategory.value='84';nextCategory.dispatchEvent(new reload.w.Event('change',{bubbles:true}));await reload.settle();
  const next=reload.ordinarySave();assert.equal(decode(next)[0].settings.category_id,'84');assert.equal(decode(next)[0].settings.source,'category');
  await reload.readback(next);assert.equal(nextSource.value,'subcategory');assert.equal(nextCategory.value,'84');assert.deepEqual(reload.invalid(),[]);assert.deepEqual(h.errors.concat(reload.errors),[]);
});
