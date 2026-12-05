'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process'),crypto=require('node:crypto');
const {JSDOM}=require('jsdom');
const {editorFunction}=require('./prepare-catalog-grid.cjs');
const php=process.env.MOBISHOP_TEST_PHP,runtime=process.env.KIDIA_CATEGORY_RUNTIME,baseline=process.env.KIDIA_CATEGORY_BASELINE;
const schema=process.env.KIDIA_CATEGORY_SCHEMA,editorFile=process.env.KIDIA_CATEGORY_EDITOR,frameFile=process.env.KIDIA_CATEGORY_FRAME,centralFile=process.env.KIDIA_CATEGORY_CENTRAL;
if(!php||!runtime||!baseline||!schema||!editorFile||!frameFile||!centralFile)throw Error('Set MOBISHOP_TEST_PHP and KIDIA_CATEGORY_{RUNTIME,BASELINE,SCHEMA,EDITOR,FRAME,CENTRAL} to reviewed local files.');
const editor=fs.readFileSync(editorFile,'utf8'),frame=fs.readFileSync(frameFile,'utf8'),central=fs.readFileSync(centralFile,'utf8');
const contract=JSON.parse(fs.readFileSync(schema,'utf8'));
const sha=bytes=>crypto.createHash('sha256').update(bytes).digest('hex');
const defaults={...contract.home_defaults,margin_horizontal:0,block_radius:0,content_scale:100,block_background:'#FFFFFF',layout:'grid',item_width:168,source:'category',category_id:83,product_ids:'42,17',limit:8};
function fixture(t) {
  const dom=new JSDOM('<form><input name="action" value="mobishop_save_home_builder"><div id="builder"><section class="mobishop-builder-block" data-type="product_grid"></section></div></form>',{runScripts:'outside-only'});
  t.after(()=>dom.window.close());const w=dom.window,d=w.document,card=d.querySelector('section'),form=d.querySelector('form');
  function input(name,value,cls,type='hidden') {const n=d.createElement('input');n.name=name;n.value=String(value);n.className=cls||'';n.type=type;card.append(n);return n;}
  input('blocks[0][type]','product_grid','mobishop-block-type');input('blocks[0][id]','existing_grid_8','mobishop-block-id');
  input('blocks[0][library_id]','existing_library_8','mobishop-block-library-id');
  const enabled=input('blocks[0][enabled]','1','','checkbox');enabled.checked=true;
  const status=input('blocks[0][status]','published','mobishop-block-status');
  const content=d.createElement('div');content.className='mobishop-builder-settings-content';card.append(content);
  for(const [key,value] of Object.entries(defaults)) {
    const wrap=d.createElement('div');wrap.className='mobishop-builder-field';const label=d.createElement('label');label.textContent=key;wrap.append(label);
    const n=d.createElement(key==='source'?'select':'input');n.name='blocks[0][settings]['+key+']';
    if(key==='source')for(const source of ['latest','category','manual','on_sale','featured','best_selling','top_rated','random'])n.add(new w.Option(source,source));
    else n.type=typeof value==='boolean'?'checkbox':key==='category_id'?'number':'text';
    if(typeof value==='boolean'){n.value='1';n.checked=value;}else n.value=String(value);
    if(key==='category_id'){n.min='0';n.max='999999999';}
    wrap.append(n);content.append(wrap);
  }
  const moduleMark=central.indexOf('scope.KidiaApplicationSave =');assert(moduleMark>0);
  const moduleStart=central.lastIndexOf('(function (scope)',moduleMark),moduleEnd=central.indexOf('\n',central.indexOf('})(typeof window',moduleMark));
  assert(moduleStart>=0&&moduleEnd>moduleMark);w.eval(central.slice(moduleStart,moduleEnd));
  // Product-outline processing has a separate contract and no category selector behavior.
  w.KidiaProductOutline={savedEntries:entries=>entries};
  w.eval('var screen="home-builder";var builder=document.getElementById("builder");var actionChoices={category:[{value:"83",label:"Parent",parent:0},{value:"84",label:"Child",parent:83}]};'+
    ['toArray','getBlocks','settingPath','assignSetting','serializeBlocks','refreshUnifiedProducts','syncBlockVisibility'].map(name=>editorFunction(editor,name)).join('\n')+'\n'+
    ['scalarBooleanCheckboxes','serialize'].map(name=>editorFunction(frame,name)).join('\n'));
  w.MobiShopSerializeHomeBlocks=w.serializeBlocks;
  const field=key=>card.querySelector('[name$="[settings]['+key+']"]');
  function refresh(){w.refreshUnifiedProducts(d.getElementById('builder'));}
  function choose(kind,value){const n=card.querySelector('[data-grid-'+kind+'-choice]');n.value=value;n.dispatchEvent(new w.Event('change',{bubbles:true}));refresh();}
  refresh();
  return {w,form,card,enabled,status,field,choose,refresh,clear(){choose('source','subcategory');assert.equal(field('category_id').value,'');},state(){return {entries:JSON.parse(JSON.stringify(w.serialize(form)))}}};
}
function gate(state,platform='woocommerce',file=runtime) {
  const result=cp.spawnSync(php,[path.join(__dirname,'product-category-save-gate-test.php'),file,'--command'],{input:JSON.stringify({state,platform}),encoding:'utf8'});
  assert.equal(result.status,0,result.stdout+result.stderr);return JSON.parse(result.stdout.trim());
}
function saved(state) {return JSON.parse(Buffer.from(new Map(state.entries).get('blocks_payload'),'base64').toString('utf8'))[0];}
test('current captured frame selects the exact immutable editor source under test',()=>{
  assert(frame.includes(path.basename(editorFile)), 'captured frame loads this editor');
  const hash=path.basename(editorFile).match(/-([a-f0-9]{12})\.js$/);assert(hash);assert.equal(sha(fs.readFileSync(editorFile)).slice(0,12),hash[1]);
  const repo=fs.readFileSync(path.resolve(__dirname,'../../mobishop/admin/assets/home-builder.js'),'utf8');
  assert.equal(editorFunction(editor,'refreshUnifiedProducts'),editorFunction(repo,'refreshUnifiedProducts'),'repository category control equals loaded immutable helper');
});
test('actual FormData clear then unused source reproduces baseline and saves unchanged after repair',t=>{
  for(const source of ['latest','on_sale','manual']) {
    const h=fixture(t);h.clear();assert.equal(h.form.checkValidity(),false);h.choose('source',source);assert.equal(h.form.checkValidity(),true);
    const state=h.state(),before=JSON.stringify(state);assert.equal(saved(state).settings.category_id,'');assert.equal(saved(state).settings.source,source);
    assert(!state.entries.some(([name])=>name.startsWith('blocks[')),'actual frame removes raw FormData fields and uses its current encoded block values');
    const old=gate(state,'woocommerce',baseline);assert.equal(old.ok,false);assert.match(old.error,/category_id must be a finite number/);
    for(const platform of ['woocommerce','shopify','odoo'])assert.deepEqual(gate(state,platform),{ok:true,unchanged:true},platform+'/'+source);
    assert.equal(JSON.stringify(state),before);assert.equal(h.field('category_id').value,'','validation does not modify mounted selection');
  }
});
test('actual captured visibility handler emits draft metadata only after disabling the block',t=>{
  {
    const h=fixture(t);h.clear();h.enabled.checked=false;h.w.syncBlockVisibility(h.card);h.refresh();
    assert.equal(h.form.checkValidity(),true);const state=h.state(),item=saved(state);
    assert.equal(item.settings.category_id,'');assert.equal(item.status,'draft');assert.equal(item.enabled,'');
    for(const platform of ['woocommerce','shopify','odoo'])assert.deepEqual(gate(state,platform),{ok:true,unchanged:true});
    h.enabled.checked=true;h.w.syncBlockVisibility(h.card);h.refresh();assert.equal(h.form.checkValidity(),false);
    assert.equal(gate(h.state()).ok,false,'reactivating an empty category must fail before application');
  }
});
test('real category choice still saves its exact selected ID',t=>{
  const h=fixture(t);h.clear();h.choose('category','84');assert.equal(h.form.checkValidity(),true);
  const state=h.state();assert.equal(saved(state).settings.category_id,'84');
  for(const platform of ['woocommerce','shopify','odoo'])assert.deepEqual(gate(state,platform),{ok:true,unchanged:true});
});
test('unchanged WordPress adapter returns canonical numeric zero for the exact empty sentinel',()=>{
  const fixturePath=path.resolve(__dirname,'../../mobishop/tests/catalog-product-grid-reuse-test.php').replaceAll('\\','/');
  const code=`ob_start();require '${fixturePath}';ob_end_clean();$grid=new MobiShop_Product_Grid_Block();$result=[];foreach(['latest','on_sale','manual'] as $source){$saved=$grid->sanitize_settings(['source'=>$source,'category_id'=>'','product_ids'=>'42,17']);$result[$source]=['source'=>$saved['source'],'category_id'=>$saved['category_id']];}echo json_encode($result,JSON_THROW_ON_ERROR);`;
  const result=cp.spawnSync(php,['-r',code],{encoding:'utf8'});assert.equal(result.status,0,result.stdout+result.stderr);
  assert.deepEqual(JSON.parse(result.stdout),{latest:{source:'latest',category_id:0},on_sale:{source:'on_sale',category_id:0},manual:{source:'manual',category_id:0}});
});
