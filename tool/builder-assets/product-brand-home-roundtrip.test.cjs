'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process'),crypto=require('node:crypto');
const {JSDOM}=require('jsdom');
const {editorFunction,transformHomeEditor}=require('./prepare-catalog-grid.cjs');
const root=path.resolve(__dirname,'../..'),task=process.env.KIDIA_BRAND_TASK,php=process.env.MOBISHOP_TEST_PHP;
if(!task||!php)throw Error('Set KIDIA_BRAND_TASK and MOBISHOP_TEST_PHP to the reviewed local fixture/runtime.');
const asset=name=>path.join(task,'baseline/public/mobishop-builder-v26/assets',name);
const editor=fs.readFileSync(asset('home-arrow-controls-2bcd80538c95.js'),'utf8'),frame=fs.readFileSync(asset('screen-frame-shell-58d9bca3228d.js'),'utf8'),central=fs.readFileSync(asset('central-team-8711af0e3897.js'),'utf8');
const intended=fs.readFileSync(path.join(root,'mobishop/admin/assets/home-builder.js'),'utf8'),candidateEditor=transformHomeEditor(editor,intended);
const contract=JSON.parse(fs.readFileSync(path.join(task,'editor-contract.brand.json'),'utf8'));
const runtime=path.join(task,'workspace/app/Services/SavedBuilderNativeDesign.php');
function fixture(t,count=1){
  const dom=new JSDOM('<form><input name="action" value="mobishop_save_home_builder"><div id="builder"></div></form>',{runScripts:'outside-only'});t.after(()=>dom.window.close());
  const w=dom.window,d=w.document,builder=d.getElementById('builder'),form=d.querySelector('form');w.TextEncoder=TextEncoder;w.TextDecoder=TextDecoder;
  for(let i=0;i<count;i++){
    const card=d.createElement('section');card.className='mobishop-builder-block';card.dataset.type='product_grid';
    const meta={type:'product_grid',id:'saved_grid_'+i,library_id:'saved_library_'+i,source_library_id:'',create_intent:'',name:'Existing grid '+i,status:'published',order:String(i+1)};
    for(const [key,value] of Object.entries(meta)){const n=d.createElement('input');n.type='hidden';n.name='blocks['+i+']['+key+']';n.value=value;n.className='mobishop-block-'+key.replaceAll('_','-')+(key==='name'?'-input':'');card.append(n);}
    const enabled=d.createElement('input');enabled.type='checkbox';enabled.checked=true;enabled.name='blocks['+i+'][enabled]';enabled.value='1';card.append(enabled);
    const content=d.createElement('div');content.className='mobishop-builder-settings-content';content.innerHTML=contract.controls.replaceAll('blocks[17]','blocks['+i+']');
    card.append(content);
    for(const [key,value] of Object.entries({margin_horizontal:0,block_radius:0,content_scale:100,block_background:'#FFFFFF'})){const n=d.createElement('input');n.type='hidden';n.name='blocks['+i+'][settings]['+key+']';n.value=String(value);card.append(n);}
    builder.append(card);
  }
  const mark=central.indexOf('scope.KidiaApplicationSave ='),start=central.lastIndexOf('(function (scope)',mark),end=central.indexOf('\n',central.indexOf('})(typeof window',mark));assert(start>=0&&end>mark);w.eval(central.slice(start,end));
  w.KidiaProductOutline={savedEntries:entries=>entries};
  w.eval('var screen="home-builder";var builder=document.getElementById("builder");var root=document;var actionChoices='+JSON.stringify({brand:[{value:'7',label:'Kidia'},{value:'9',label:'Other brand'}],category:[{value:'83',label:'Parent',parent:0},{value:'84',label:'Child',parent:83}]})+';'+
    ['toArray','getBlocks','settingPath','assignSetting','serializeBlocks','refreshUnifiedProducts','syncBlockVisibility'].map(n=>editorFunction(candidateEditor,n)).join('\n')+'\n'+
    ['scalarBooleanCheckboxes','setHydratedFieldValue','serialize'].map(n=>editorFunction(frame,n)).join('\n'));
  w.MobiShopSerializeHomeBlocks=w.serializeBlocks;
  function card(index=0){return builder.children[index];}
  function field(key,index=0){return card(index).querySelector('[name$="[settings]['+key+']"]');}
  function refresh(){w.refreshUnifiedProducts(builder);}
  function choose(key,value,index=0){const n=card(index).querySelector('[data-grid-'+key+'-choice]');assert(n,key);n.value=String(value);n.dispatchEvent(new w.Event('change',{bubbles:true}));refresh();}
  function state(){return {entries:JSON.parse(JSON.stringify(w.serialize(form))) };}
  function apply(blocks){const saved={entries:[['blocks_payload_encoding','base64'],['blocks_payload',Buffer.from(JSON.stringify(blocks)).toString('base64')]]};w.KidiaApplicationSave.applyHome(form,saved,w.setHydratedFieldValue);refresh();}
  refresh();return {w,form,card,field,choose,refresh,state,apply};
}
function blocks(state){return JSON.parse(Buffer.from(new Map(state.entries).get('blocks_payload'),'base64').toString('utf8'));}
function phpRun(script,args,input){const out=cp.spawnSync(php,[path.join(__dirname,script),...args],{input:JSON.stringify(input),encoding:'utf8'});assert.equal(out.status,0,out.stdout+out.stderr);return JSON.parse(out.stdout);}
function save(state){return phpRun('product-brand-home-save-fixture.php',[path.join(root,'mobishop')],blocks(state));}
function gate(state){return phpRun('product-category-save-gate-test.php',[runtime,'--command'],{state,platform:'woocommerce'});}
test('captured editor changes only the reviewed product helper and real PHP controls remain Home-only',()=>{
  assert.equal(crypto.createHash('sha256').update(editor).digest('hex').slice(0,12),'2bcd80538c95');
  assert.equal(editorFunction(candidateEditor,'serializeBlocks'),editorFunction(editor,'serializeBlocks'));
  assert.equal(editorFunction(candidateEditor,'refreshUnifiedProducts'),editorFunction(intended,'refreshUnifiedProducts'));
  assert.equal(contract.catalog_fields.length,58);assert(!contract.catalog_fields.some(f=>f.key==='brand_id'));assert(contract.definition.fields.some(f=>f.key==='brand_id'));
});
test('subcategory clear then real named Brand selection passes PHP unchanged and survives actual WP save/render/readback',t=>{
  const h=fixture(t);h.field('category_id').value='83';h.field('source').value='category';h.refresh();h.choose('source','subcategory');assert.equal(h.field('category_id').value,'');assert(!h.form.checkValidity());
  h.choose('source','brand');h.choose('brand','7');assert(h.form.checkValidity());const state=h.state(),raw=blocks(state)[0];
  assert.equal(raw.settings.category_id,'');assert.equal(raw.settings.brand_id,'7');assert.deepEqual(gate(state),{ok:true,unchanged:true});
  const out=save(state);assert.equal(out.saved[0].settings.source,'brand');assert.equal(out.saved[0].settings.brand_id,'7');assert.equal(out.library[0].settings.brand_id,'7');
  assert.equal(out.runtime[0].data.catalog_query.brand_id,7);assert.equal(out.runtime[0].data.source,'brand');assert(!Object.hasOwn(out.runtime[0].data,'brand_id'));
  assert.match(out.controls[0],/name="blocks\[0\]\[settings\]\[brand_id\]"[^>]*value="7"/);
  h.apply(out.saved);assert.equal(h.card().querySelector('[data-grid-brand-choice]').selectedOptions[0].textContent,'Kidia');assert.equal(blocks(h.state())[0].id,raw.id);assert.equal(blocks(h.state())[0].library_id,raw.library_id);assert.deepEqual(gate(h.state()),{ok:true,unchanged:true});
});
test('Brand to latest save/reopen accepts an old canonical receipt without brand_id and never reuses a brand query',t=>{
  const h=fixture(t);h.choose('source','brand');h.choose('brand','7');h.choose('source','latest');assert(h.form.checkValidity());
  const out=save(h.state());assert.equal(out.saved[0].settings.source,'latest');assert(!Object.hasOwn(out.runtime[0].data,'catalog_query'));assert(!Object.hasOwn(out.runtime[0].data,'brand_id'));
  const oldReceipt=JSON.parse(JSON.stringify(out.saved));delete oldReceipt[0].settings.brand_id;
  h.apply(oldReceipt);assert.equal(h.field('source').value,'latest');assert.equal(h.field('brand_id').value,'7','absence in a previous receipt does not erase latent choice');
  const savedAgain=save(h.state());assert.equal(savedAgain.saved[0].id,out.saved[0].id);assert.equal(savedAgain.saved[0].library_id,out.saved[0].library_id);assert.equal(savedAgain.saved[0].settings.source,'latest');assert.deepEqual(savedAgain.runtime[0],out.runtime[0]);assert.deepEqual(gate(h.state()),{ok:true,unchanged:true});
});
test('two real PHP grids retain distinct brand identities across save, apply receipt, edits and reopen',t=>{
  const h=fixture(t,2);for(const [i,id] of [[0,7],[1,9]]){h.choose('source','brand',i);h.choose('brand',id,i);}const out=save(h.state());h.apply(out.saved);
  assert.deepEqual(out.saved.map(b=>b.id),['saved_grid_0','saved_grid_1']);assert.deepEqual(out.saved.map(b=>b.library_id),['saved_library_0','saved_library_1']);
  assert.deepEqual(out.runtime.map(b=>b.data.catalog_query.brand_id),[7,9]);assert.equal(h.card(0).querySelector('[data-grid-brand-choice]').selectedOptions[0].textContent,'Kidia');assert.equal(h.card(1).querySelector('[data-grid-brand-choice]').selectedOptions[0].textContent,'Other brand');
  assert.deepEqual(gate(h.state()),{ok:true,unchanged:true});assert.deepEqual(save(h.state()).runtime,out.runtime);
  h.choose('source','latest',0);const changed=save(h.state());assert(!Object.hasOwn(changed.runtime[0].data,'catalog_query'));assert.equal(changed.runtime[1].data.catalog_query.brand_id,9);
});
