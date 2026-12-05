'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),{JSDOM}=require('jsdom');
const source=fs.readFileSync(path.resolve(__dirname,'../admin/assets/home-builder.js'),'utf8');
function declaration(name){const m=new RegExp('^([ \\t]*)function '+name+'\\(','m').exec(source);assert(m,name);const end=source.indexOf('\n'+m[1]+'}',m.index);assert(end>m.index);return source.slice(m.index,end+m[1].length+2);}
function harness(t,{kind='brand',id='7',category='83',brands=[{value:'7',label:'Kidia'},{value:'9',label:'Another brand'}],platform='woocommerce',enabled=true,status='published'}={}) {
  const dom=new JSDOM('<form><div id="builder"><section class="mobishop-builder-block" data-type="product_grid"><input class="mobishop-block-type" name="blocks[0][type]" value="product_grid"><input class="mobishop-block-id" name="blocks[0][id]" value="saved_grid"><input type="checkbox" name="blocks[0][enabled]" value="1"><input class="mobishop-block-status" name="blocks[0][status]"><div class="mobishop-builder-settings-content"></div></section></div></form>',{runScripts:'outside-only'});
  t.after(()=>dom.window.close());const w=dom.window,d=w.document,card=d.querySelector('section'),form=d.querySelector('form'),content=card.querySelector('.mobishop-builder-settings-content');
  d.documentElement.dataset.mobishopPlatform=platform;card.querySelector('[type=checkbox]').checked=enabled;card.querySelector('.mobishop-block-status').value=status;
  for(const [key,value] of Object.entries({source:kind,category_id:category,brand_id:id,product_ids:'42,17',layout:'grid',item_width:'168',columns:'2',limit:'8'})) {
    const wrap=d.createElement('div');wrap.className='mobishop-builder-field';const label=d.createElement('label');label.textContent=key;wrap.append(label);const field=d.createElement(key==='source'?'select':'input');field.name='blocks[0][settings]['+key+']';
    if(key==='source')for(const name of ['latest','featured','on_sale','best_selling','top_rated','category','brand','manual','random'])field.add(new w.Option(name,name));
    else field.type=/^(category_id|brand_id)$/.test(key)?'number':'text';field.value=value;if(/^(category_id|brand_id)$/.test(key)){field.min='0';field.max='999999999';}wrap.append(field);content.append(wrap);
  }
  w.eval('var builder=document.getElementById("builder");var actionChoices='+JSON.stringify({brand:brands,category:[{value:'83',label:'Parent',parent:0},{value:'84',label:'Child',parent:83}]})+';'+['toArray','getBlocks','settingPath','assignSetting','serializeBlocks','refreshUnifiedProducts'].map(declaration).join('\n'));
  const field=(key,c=card)=>c.querySelector('[name$="[settings]['+key+']"]'),proxy=(key,c=card)=>c.querySelector('[data-grid-'+key+'-choice]');
  const refresh=()=>w.refreshUnifiedProducts(d.getElementById('builder'));
  function choose(key,value,c=card){const n=proxy(key,c);n.value=value;n.dispatchEvent(new w.Event('change',{bubbles:true}));refresh();}
  function metadata(items){w.actionChoices.brand=items;d.dispatchEvent(new w.CustomEvent('mobishop:action-choices'));}
  refresh();return {w,d,card,form,field,proxy,choose,refresh,metadata,save:()=>JSON.parse(JSON.stringify(w.serializeBlocks()))};
}
test('brand names hydrate while only canonical positive ID/source are saved',t=>{
  const h=harness(t);assert.equal(h.proxy('brand').selectedOptions[0].textContent,'Kidia');assert.equal(h.field('brand_id').type,'hidden');assert(h.form.checkValidity());
  h.choose('brand','9');const saved=h.save()[0].settings;assert.equal(saved.source,'brand');assert.equal(saved.brand_id,'9');assert.equal(saved.category_id,'83');assert.equal(h.proxy('brand').name,'');assert(!Object.values(saved).includes('Another brand'));
});
test('category switching remains unchanged and unused empty category is preserved when choosing brand',t=>{
  const h=harness(t,{kind:'category'});h.choose('source','subcategory');assert.equal(h.field('category_id').value,'');assert(!h.form.checkValidity());h.choose('source','brand');assert(h.form.checkValidity());assert.equal(h.save()[0].settings.category_id,'');assert.equal(h.save()[0].settings.brand_id,'7');
});
test('brand choice is gated by WooCommerce and actual available metadata',t=>{
  for(const platform of ['shopify','odoo']){const h=harness(t,{platform});assert(h.proxy('source').querySelector('[value=brand]').disabled);assert(!h.form.checkValidity());}
  const h=harness(t,{brands:[]});assert(h.proxy('source').querySelector('[value=brand]').disabled);assert.equal(h.field('brand_id').value,'7');assert(!h.form.checkValidity());h.metadata([{value:'7',label:'Recovered name'}]);assert(h.form.checkValidity());assert.equal(h.proxy('brand').selectedOptions[0].textContent,'Recovered name');
});
test('active brand requires valid ID; drafts retain an empty choice without publishing it',t=>{
  for(const id of ['0','-1','2.5','1e3','001','1000000000']){const h=harness(t,{id});assert(!h.form.checkValidity(),id);}
  for(const metadata of [{enabled:false},{status:'draft'}]){const h=harness(t,{id:'0',...metadata});assert(h.form.checkValidity());assert(!h.proxy('brand').required);}
});
test('switching away disables only the selector validation and keeps latent unsaved ID',t=>{
  const h=harness(t,{id:'0'});assert(!h.form.checkValidity());h.choose('source','latest');assert(h.form.checkValidity());assert.equal(h.field('brand_id').value,'0');assert.equal(h.save()[0].settings.source,'latest');
});
test('unknown names and metadata changes do not erase IDs or inject markup',t=>{
  const h=harness(t,{brands:[{value:'7',label:'<img src=x onerror=alert(1)>'}]});assert.equal(h.proxy('brand').selectedOptions[0].textContent,'<img src=x onerror=alert(1)>');assert.equal(h.card.querySelector('img'),null);h.metadata([]);assert.equal(h.field('brand_id').value,'7');assert(!h.form.checkValidity());
});
test('cloned/reindexed brand controls remain isolated and bind once',t=>{
  const h=harness(t),clone=h.card.cloneNode(true);clone.querySelectorAll('[name]').forEach(n=>n.name=n.name.replace('blocks[0]','blocks[3]'));h.card.after(clone);h.refresh();h.choose('brand','9',clone);h.refresh();assert.equal(h.field('brand_id').value,'7');assert.equal(h.field('brand_id',clone).value,'9');assert.equal(clone.querySelectorAll('[data-grid-brand-choice]').length,1);assert.deepEqual(h.save().map(b=>b.settings.brand_id),['7','9']);
});
