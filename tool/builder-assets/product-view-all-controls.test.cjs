'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process'),vm=require('node:vm');
const {JSDOM}=require('jsdom');const {editorFunction}=require('./prepare-catalog-grid.cjs');
const layer=require('./patch-product-view-all-preview.cjs'),service=require('./patch-product-view-all-source.cjs');
const task=process.env.KIDIA_VIEW_ALL_TASK,php=process.env.MOBISHOP_TEST_PHP;if(!task||!php)throw Error('Set KIDIA_VIEW_ALL_TASK and MOBISHOP_TEST_PHP.');
const root=path.resolve(__dirname,'../..'),base=path.join(task,'baseline/public/mobishop-builder-v26');
const read=n=>fs.readFileSync(path.join(base,n),'utf8');
const frameBefore=read('assets/screen-frame-product-brand-a62f671d34dc.js'),frame=layer.transform(Buffer.from(frameBefore));
const editor=layer.transformHomeEditor(read('assets/home-product-brand-72d132f08481.js'),fs.readFileSync(path.join(root,'mobishop/admin/assets/home-builder.js'),'utf8'));
const editorSettings=fs.readFileSync(path.join(root,'mobishop/admin/assets/settings-sections.js'),'utf8');
const viewAllSections=layer.patchSections(read('assets/settings-arrow-controls-0c9a5cb979c2.js'),editorSettings);
const {patchBrandPickerPlacement}=require('./patch-brand-picker-placement.cjs');
const sections=patchBrandPickerPlacement(viewAllSections,editorSettings);
const central=read('assets/central-team-product-brand-077a0b3be6d8.js'),contract=JSON.parse(fs.readFileSync(path.join(task,'editor-contract.view-all.json'),'utf8'));
const keys=['view_all_position','view_all_alignment','view_all_style','view_all_shape'];
function fixture(t,{count=1,type='product_grid',oldRequired=false}={}){
  const dom=new JSDOM('<form><input name="action" value="mobishop_save_home_builder"><div id="mobishop-home-builder"></div></form>',{runScripts:'outside-only'});t.after(()=>dom.window.close());const w=dom.window,d=w.document,builder=d.getElementById('mobishop-home-builder'),form=d.querySelector('form');w.TextEncoder=TextEncoder;w.TextDecoder=TextDecoder;
  for(let i=0;i<count;i++){
    const card=d.createElement('section');card.className='mobishop-builder-block';card.dataset.type=type;
    for(const [key,value] of Object.entries({id:'existing_grid_'+i,library_id:'existing_library_'+i,source_library_id:'',create_intent:'',type,name:'Existing '+i,status:'published',order:i+1})){
      const n=d.createElement('input');n.type='hidden';n.name='blocks['+i+']['+key+']';n.value=String(value);n.className='mobishop-block-'+key.replaceAll('_','-')+(key==='name'?'-input':'');card.append(n);
    }
    const enabled=d.createElement('input');enabled.type='checkbox';enabled.name='blocks['+i+'][enabled]';enabled.value='1';enabled.checked=true;card.append(enabled);
    const content=d.createElement('div');content.className='mobishop-builder-settings-content';content.innerHTML=contract.controls.replaceAll('blocks[17]','blocks['+i+']');card.append(content);
    for(const [key,value] of Object.entries({margin_horizontal:0,block_radius:0,content_scale:100,block_background:'#FFFFFF'})){const n=d.createElement('input');n.type='hidden';n.name='blocks['+i+'][settings]['+key+']';n.value=String(value);card.append(n);}builder.append(card);
  }
  const req=oldRequired?frameBefore:frame;w.eval(req.slice(0,req.indexOf('})(window);')+'})(window);'.length));
  const mark=central.indexOf('scope.KidiaApplicationSave ='),start=central.lastIndexOf('(function (scope)',mark),end=central.indexOf('\n',central.indexOf('})(typeof window',mark));w.eval(central.slice(start,end));w.KidiaProductOutline={savedEntries:e=>e};
  w.eval('var screen="home-builder";var root=document;var builder=document.getElementById("mobishop-home-builder");var labels={};var config={platform:"woocommerce"};var actionValueControls=new WeakSet();var actionChoices='+JSON.stringify({brand:[{value:'7',label:'Kidia'},{value:'9',label:'Another'}],category:[{value:'83',label:'Parent',parent:0},{value:'84',label:'Child',parent:83}]})+';'+
    ['toArray','getBlocks','settingPath','assignSetting','serializeBlocks','refreshUnifiedProducts','syncBlockVisibility','actionValueField','makeActionValueControl','refreshActionValueControls'].map(n=>editorFunction(editor,n)).join('\n')+'\n'+
    ['scalarBooleanCheckboxes','serialize','setHydratedFieldValue'].map(n=>editorFunction(frame,n)).join('\n'));
  w.MobiShopSerializeHomeBlocks=w.serializeBlocks;w.eval(sections);d.dispatchEvent(new w.Event('DOMContentLoaded'));w.refreshUnifiedProducts(builder);w.refreshActionValueControls(builder);w.KidiaActionValueRequired.prepare(form);
  const card=(i=0)=>builder.children[i],field=(key,i=0)=>card(i).querySelector((key==='show_view_all'?'input[type="checkbox"]':'')+'[name$="[settings]['+key+']"]');
  function change(key,value,i=0){const n=field(key,i);if(n.type==='checkbox')n.checked=value;else n.value=String(value);n.dispatchEvent(new w.Event('change',{bubbles:true}));w.refreshUnifiedProducts(card(i));}
  function action(kind,value,i=0){const n=field('action_type',i);n.value=kind;w.makeActionValueControl(n,true);field('action_value',i).value=value;field('action_value',i).dispatchEvent(new w.Event('change',{bubbles:true}));}
  function state(){return{entries:JSON.parse(JSON.stringify(w.serialize(form)))};}
  function apply(items){w.KidiaApplicationSave.applyHome(form,{entries:[['blocks_payload_encoding','base64'],['blocks_payload',Buffer.from(JSON.stringify(items)).toString('base64')]]},w.setHydratedFieldValue);w.refreshUnifiedProducts(builder);w.KidiaActionValueRequired.refresh(form);}
  return{w,d,form,builder,card,field,change,action,state,apply};
}
const settle=()=>new Promise(resolve=>setImmediate(resolve));
function blocks(state){return JSON.parse(Buffer.from(new Map(state.entries).get('blocks_payload'),'base64').toString('utf8'));}
function phpJson(script,args,input){const out=cp.spawnSync(php,[path.join(__dirname,script),...args],{input:JSON.stringify(input),encoding:'utf8'});assert.equal(out.status,0,out.stdout+out.stderr);return JSON.parse(out.stdout);}
const gate=state=>phpJson('product-category-save-gate-test.php',[path.join(task,'workspace/app/Services/SavedBuilderNativeDesign.php'),'--command'],{state,platform:'woocommerce'});
const save=state=>phpJson('product-brand-home-save-fixture.php',[path.join(root,'mobishop')],blocks(state));
test('Home Brand picker appears alongside the product source and retains the selection when toggled',async t=>{
  const h=fixture(t);
  const sectionFor=element=>{
    let row=element.closest('.mobishop-builder-field');
    while(row&&!row.matches('.mobishop-settings-section-title')) row=row.previousElementSibling;
    return row;
  };
  const source=h.card().querySelector('[data-grid-source-choice]');
  const setChoice=(control,value)=>{control.value=value;control.dispatchEvent(new h.w.Event('change',{bubbles:true}));};
  setChoice(source,'brand');await settle();
  const brand=h.card().querySelector('[data-grid-brand-choice]');
  assert.equal(sectionFor(brand),sectionFor(h.field('source')));
  assert.equal(sectionFor(brand),sectionFor(h.field('limit')));
  assert.equal(sectionFor(brand).textContent,'Content & Data');
  assert(!brand.closest('.mobishop-builder-field').hidden);
  setChoice(brand,'7');setChoice(source,'latest');await settle();
  assert(brand.closest('.mobishop-builder-field').hidden);
  setChoice(source,'brand');await settle();
  assert(!brand.closest('.mobishop-builder-field').hidden);
  assert.equal(brand.value,'7');
  assert.equal(brand.selectedOptions[0].textContent,'Kidia');
});
test('real PHP fields join one dedicated row with the original toggle, label and destination controls',async t=>{
  const h=fixture(t);await settle();const rows=h.card().querySelectorAll('.mobishop-product-view-all-row');assert.equal(rows.length,1);const row=rows[0];
  for(const key of ['show_view_all','view_all_label','action_type','action_value',...keys]){assert(row.contains(h.field(key)));assert.equal(h.card().querySelectorAll((key==='show_view_all'?'input[type="checkbox"]':'')+'[name$="[settings]['+key+']"]').length,1,key);}
  assert.equal(row.parentElement,h.card().querySelector('.mobishop-builder-settings-content'));assert(!row.closest('.mobishop-carousel-arrow-row'));assert.equal(contract.catalog_fields.length,58);assert(!contract.catalog_fields.some(f=>keys.includes(f.key)));
  const names=Array.from(h.form.querySelectorAll('[name]'),n=>n.name);for(let i=0;i<4;i++)h.w.refreshUnifiedProducts(h.builder);await settle();assert.deepEqual(Array.from(h.form.querySelectorAll('[name]'),n=>n.name),names,'refresh does not clone or reorder named controls');
});
test('old required helper reproduces hidden OFF destination failure; patched actual helper clears it after asynchronous refresh',async t=>{
  const old=fixture(t,{oldRequired:true});old.action('category','');old.change('show_view_all',false);await settle();assert.equal(old.field('action_value').required,true);assert.equal(old.form.checkValidity(),false);
  const h=fixture(t);h.action('category','');await settle();assert.equal(h.field('action_value').required,true);assert.equal(h.w.KidiaActionValueRequired.validate(h.form),false);
  h.change('show_view_all',false);await settle();h.w.KidiaActionValueRequired.refresh(h.form);assert.equal(h.field('action_value').required,false);assert.equal(h.field('action_value').validationMessage,'');assert(h.card().querySelector('.mobishop-product-view-all-controls').hidden);assert(h.form.checkValidity());assert(h.w.KidiaActionValueRequired.validate(h.form));
  const state=h.state(),before=JSON.stringify(state);assert.deepEqual(gate(state),{ok:true,unchanged:true});const item=blocks(state)[0];assert.equal(item.settings.action_type,'category');assert.equal(item.settings.action_value,'');assert.equal(JSON.stringify(state),before);
  h.change('show_view_all',true);await settle();assert.equal(h.field('action_value').required,true);assert.equal(gate(h.state()).ok,false,'ON is rejected before application');
});
test('OFF preserves every named appearance/source value through actual WordPress save, receipt apply and reopen',async t=>{
  const h=fixture(t);for(const [key,value] of Object.entries({source:'brand',brand_id:'7',view_all_position:'top',view_all_alignment:'end',view_all_style:'outlined',view_all_shape:'rounded'}))h.change(key,value);h.action('category','');h.change('show_view_all',false);await settle();const original=blocks(h.state())[0],out=save(h.state());h.apply(out.saved);await settle();
  assert.equal(out.saved[0].id,original.id);assert.equal(out.saved[0].library_id,original.library_id);for(const key of ['source','brand_id','action_type','action_value',...keys])assert.equal(out.saved[0].settings[key],original.settings[key],key);for(const key of keys)assert.equal(h.field(key).value,original.settings[key]);assert.equal(h.field('show_view_all').checked,false);assert(h.card().querySelector('.mobishop-product-view-all-controls').hidden);assert(h.form.checkValidity());assert.deepEqual(gate(h.state()),{ok:true,unchanged:true});
});
test('two grids and a duplicated/reindexed row keep independent toggle, appearance, identities and brand selection',async t=>{
  const h=fixture(t,{count:2});for(const [i,id,position] of [[0,7,'top'],[1,9,'bottom']]){h.change('source','brand',i);h.change('brand_id',id,i);h.change('view_all_position',position,i);}h.change('show_view_all',false,0);h.action('category','',0);h.action('category','83',1);await settle();let out=save(h.state());h.apply(out.saved);await settle();assert.deepEqual(out.saved.map(b=>b.settings.brand_id),['7','9']);assert.deepEqual(out.saved.map(b=>b.settings.view_all_position),['top','bottom']);
  const clone=h.card(1).cloneNode(true);clone.querySelectorAll('[name]').forEach(n=>n.name=n.name.replace('blocks[1]','blocks[2]'));clone.querySelector('.mobishop-block-id').value='existing_grid_2';clone.querySelector('.mobishop-block-library-id').value='existing_library_2';h.builder.append(clone);h.w.refreshUnifiedProducts(h.builder);await settle();h.change('view_all_style','filled',2);h.change('show_view_all',false,2);await settle();assert.equal(clone.querySelectorAll('.mobishop-product-view-all-row').length,1);assert.equal(h.field('view_all_style',1).value,'text');assert.equal(h.field('show_view_all',1).checked,true);assert.equal(h.field('show_view_all',2).checked,false);assert.deepEqual(gate(h.state()),{ok:true,unchanged:true});assert.deepEqual(save(h.state()).saved.map(b=>b.id),['existing_grid_0','existing_grid_1','existing_grid_2']);
});
test('OFF exemption stays scoped to the Product Grid More action and existing Section Header rule',async t=>{
  const other=fixture(t,{type:'product_carousel'});other.action('category','');other.change('show_view_all',false);await settle();assert.equal(other.field('action_value').required,true);assert.equal(other.form.checkValidity(),false);assert.equal(other.card().querySelector('.mobishop-product-view-all-row'),null);
  const h=fixture(t);h.action('category','');h.change('show_view_all',false);
  for(const [key,value] of [['action_type','category'],['action_value','']]){const n=h.d.createElement('input');n.name='blocks[0][settings][items][2]['+key+']';n.value=value;h.card().append(n);}
  await settle();h.w.KidiaActionValueRequired.refresh(h.form);assert.equal(h.field('action_value').required,false);assert.equal(h.card().querySelector('[name="blocks[0][settings][items][2][action_value]"]').required,true,'nested item action is never covered by the More exemption');
});
test('disabled and draft Product Grid with More ON keep the existing incomplete-action save contract',async t=>{
  for(const status of ['disabled','draft']){
    const h=fixture(t);h.action('category','');
    if(status==='disabled'){h.card().querySelector('input[name$="[enabled]"]').checked=false;h.w.syncBlockVisibility(h.card());}
    else h.card().querySelector('.mobishop-block-status').value='draft';
    h.w.refreshUnifiedProducts(h.card());await settle();assert.equal(h.field('action_value').required,false);assert(h.form.checkValidity());
    // The actual captured serializer publishes status from the enabled toggle.
    if(status==='disabled')assert.deepEqual(gate(h.state()),{ok:true,unchanged:true});
  }
});
function preview(source){const mark=source.indexOf('// Mirror the original plugin'),start=source.lastIndexOf('(function (host)',mark),ending="}(typeof window === 'object' ? window : globalThis));",end=source.indexOf(ending,mark)+ending.length,context={module:{exports:{}},URL};vm.runInNewContext(source.slice(start,end),context);return context.module.exports;}
test('preview carries all four fields, rejects malformed enums and preserves unchanged Brand and other source descriptors',()=>{
  const old=preview(frameBefore),current=preview(frame),plain=v=>JSON.parse(JSON.stringify(v));const settings={source:'brand',brand_id:7,limit:8,show_view_all:false,action_type:'category',action_value:''};
  for(const [key,values] of Object.entries(layer.OPTIONS)){for(const value of values){const data=current.data('product_grid',{...settings,[key]:value},{platform:'woocommerce'});assert.equal(data[key],value);assert.equal(data.catalog_query.brand_id,7);}for(const bad of ['',null,[],false,7,'unsupported'])assert.throws(()=>current.data('product_grid',{...settings,[key]:bad},{platform:'woocommerce'}),/Invalid Product Grid/);}
  for(const source of ['latest','category','manual','brand','featured','on_sale']){const s={...settings,source,category_id:83,product_ids:'42,17'};assert.deepEqual(plain(current.data('product_grid',s,{platform:'woocommerce'})),plain(old.data('product_grid',s,{platform:'woocommerce'})));}
});
test('source and preview final layers reproduce frozen candidates and retain strict pins; desktop row wraps only at narrow breakpoint',()=>{
  const before=fs.readFileSync(path.join(task,'baseline/app/Services/SavedBuilderNativeDesign.php')),after=fs.readFileSync(path.join(task,'workspace/app/Services/SavedBuilderNativeDesign.php'));
  assert.equal(service.transform(before),after.toString('utf8'));assert.throws(()=>service.patch(after.toString('utf8')));assert.throws(()=>layer.patch(frame));assert.throws(()=>layer.transform(Buffer.from(frameBefore+'\n')));
  const css=layer.viewAllCss(fs.readFileSync(path.join(root,'mobishop/admin/assets/home-builder.css'),'utf8'));assert.match(css,/grid-column: 1 \/ -1/);assert.match(css,/repeat\(auto-fit, minmax\(110px, 1fr\)\)/);assert.match(css,/@media \(max-width: 782px\)/);assert.match(css,/controls\[hidden\] \{ display: none !important; \}/);
});
test('real control row resolves its minimum track width from available editor space while names and values stay intact',async t=>{
  const h=fixture(t);h.action('category','83');await settle();
  const style=h.d.createElement('style');style.textContent=layer.viewAllCss(fs.readFileSync(path.join(root,'mobishop/admin/assets/home-builder.css'),'utf8'));h.d.head.append(style);
  const row=h.card().querySelector('.mobishop-product-view-all-row'),controls=Array.from(row.querySelectorAll('[name]'),n=>[n.name,n.value,n.checked]);
  assert.equal(row.querySelectorAll('.mobishop-builder-field').length,8);
  // JSDOM resolves CSS declarations, not painted geometry. Check the actual DOM's
  // track constraint at the observed548px and976px editors plus a wider editor.
  for(const [width,expectedColumns] of [[548,4],[976,8],[1280,8]]){
    row.style.width=width+'px';const computed=h.w.getComputedStyle(row);
    const rule=/^repeat\(auto-fit, minmax\((\d+)px, 1fr\)\)$/.exec(computed.gridTemplateColumns);assert(rule,'available-width auto-fit must replace fixed eight tracks');
    const minimum=Number(rule[1]),gap=Number.parseFloat(computed.gap),columns=Math.min(8,Math.floor((Number.parseFloat(computed.width)+gap)/(minimum+gap)));
    assert.equal(columns,expectedColumns);assert((width-gap*(columns-1))/columns>=110,'every track retains its readable minimum');
  }
  assert.deepEqual(Array.from(row.querySelectorAll('[name]'),n=>[n.name,n.value,n.checked]),controls,'responsive CSS cannot change saved control state');
});
