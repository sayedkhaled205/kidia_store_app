const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const os=require('node:os');
const path=require('node:path');
const {execFileSync}=require('node:child_process');
const {JSDOM}=require('jsdom');
const fixture=require('./home-heading-localization.fixture.json');
const temp=fs.mkdtempSync(path.join(os.tmpdir(),'unified-products-'));
const output=path.join(temp,'form.html');
execFileSync(process.env.MOBISHOP_TEST_PHP||'php',[path.resolve(__dirname,'../../mobishop/tests/unified-products-test.php'),output]);
const html=fs.readFileSync(output,'utf8');fs.rmSync(temp,{recursive:true});
function setup(legacy=false){
  let rendered=html;
  if(legacy){
    const real=new JSDOM(fixture.productTemplates.product_carousel.replaceAll('blocks[987654321]','blocks[17]'));
    rendered=real.window.document.querySelector('.mobishop-builder-settings-content').innerHTML;real.window.close();
  }
  const dom=new JSDOM('<form><div id="mobishop-home-builder"><section class="mobishop-builder-block" data-type="'+(legacy?'product_carousel':'product_grid')+'">'+
    '<input class="mobishop-block-id" name="blocks[17][id]" value="sale_17"><input class="mobishop-block-type" name="blocks[17][type]" value="'+(legacy?'product_carousel':'product_grid')+'">'+
    '<input class="mobishop-block-library-id" name="blocks[17][library_id]" value="existing_grid_id"><input class="mobishop-block-source-library-id" value="old_source"><input class="mobishop-block-create-intent" value="0">'+
    '<input name="blocks[17][name]" value="Flash Sale"><input name="blocks[17][status]" value="published"><input name="blocks[17][enabled]" type="checkbox" checked><input name="blocks[17][order]" value="7">'+
    '<div class="mobishop-builder-settings-content">'+rendered+'</div></section></div></form><script type="text/html" id="tmpl-mobishop-block-product_grid">'+html+'</script>',{runScripts:'outside-only'});
  const w=dom.window,card=w.document.querySelector('section');
  const field=key=>card.querySelector('[name="blocks[17][settings]['+key+']"]');
  w.eval(fixture.editorFunctions.refreshUnifiedProducts+'\nwindow.refresh=refreshUnifiedProducts;');
  w.eval(fixture.homePreviewContract);
  return {w,card,field,refresh:()=>w.refresh(card)};
}
test('grid retains its original fields and switches width/columns without a new panel',()=>{
 const s=setup();const before=Array.from(s.card.querySelectorAll('.mobishop-builder-field'));const parents=before.map(e=>e.parentElement);s.refresh();s.refresh();
 assert.deepEqual(Array.from(s.card.querySelectorAll('.mobishop-builder-field')),before);before.forEach((e,i)=>assert.equal(e.parentElement,parents[i]));
 assert.equal(s.card.querySelectorAll('.mobishop-unified-products').length,0);
 assert.equal(s.field('item_width').closest('.mobishop-builder-field').hidden,true);
 s.field('layout').value='carousel';s.field('layout').dispatchEvent(new s.w.Event('change',{bubbles:true}));
 assert.equal(s.field('columns').closest('.mobishop-builder-field').hidden,true);
 assert.equal(s.field('item_width').closest('.mobishop-builder-field').hidden,false);
 assert.equal(s.field('columns').value,'2');s.w.close();
});
test('invalid inactive width remains reachable for correction',()=>{
 const s=setup();s.field('item_width').value='109';s.refresh();
 assert.equal(s.field('item_width').validity.rangeUnderflow,true);
 assert.equal(s.field('item_width').closest('.mobishop-builder-field').hidden,false);s.w.close();
});
test('explicit legacy conversion preserves all original values and isolates library identity',()=>{
 const s=setup(true);s.field('item_width').value='115';s.field('source').value='on_sale';s.field('limit').value='8';s.field('product_ids').value='9,3,9';
 const before=Array.from(s.card.querySelectorAll('[name]')).map(e=>({name:e.name,value:e.value,checked:e.type==='checkbox'?e.checked:undefined}));
 s.refresh();assert.equal(s.card.dataset.type,'product_carousel');
 s.card.querySelector('[data-convert-product-grid]').click();
 assert.equal(s.card.dataset.type,'product_grid');assert.equal(s.field('layout').value,'grid');assert.equal(s.field('columns').value,'2');
 assert.equal(s.field('item_width').value,'115');assert.equal(s.field('item_width').validity.valid,true);
 const library=s.card.querySelector('.mobishop-block-library-id').value;
 assert.match(library,/^grid_[a-z0-9]+$/);assert.notEqual(library,'existing_grid_id');
 assert.equal(s.card.querySelector('.mobishop-block-source-library-id').value,'');assert.equal(s.card.querySelector('.mobishop-block-create-intent').value,'1');
 for(const old of before){
  if(/\[(type|library_id)\]$/.test(old.name))continue;
  const control=Array.from(s.card.querySelectorAll('[name]')).find(e=>e.name===old.name);
  assert.equal(control.value,old.value,old.name);if(old.checked!==undefined)assert.equal(control.checked,old.checked,old.name);
 }
 s.refresh();assert.equal(s.card.querySelectorAll('[data-convert-product-grid]').length,0);assert.equal(s.card.querySelectorAll('.mobishop-unified-products').length,0);s.w.close();
});
test('preview keeps layout and All, and manual source has no invented View All destination',()=>{
 const s=setup();const api=s.w.KidiaHomePreviewContract;
 const data=api.data('product_grid',{layout:'carousel',item_width:115,limit:'all',source:'manual',show_view_all:true},{});
 assert.equal(data.layout,'carousel');assert.equal(data.item_width,115);assert.equal(data.limit,'all');
 assert.equal(data.view_all_action,null);s.w.close();
});
test('duplicated legacy and unified cards bind their own controls once',()=>{
 const s=setup(true);s.field('item_width').removeAttribute('step');s.refresh();
 const copy=s.card.cloneNode(true);s.card.after(copy);s.w.refresh(copy);
 copy.querySelector('[data-convert-product-grid]').click();assert.equal(copy.dataset.type,'product_grid');
 const width=copy.querySelector('[name$="[item_width]"]');width.value='164.5';assert.equal(width.validity.valid,true);
 assert.equal(copy.querySelectorAll('.mobishop-unified-products').length,0);
 const gridCopy=copy.cloneNode(true);copy.after(gridCopy);s.w.refresh(gridCopy);s.w.refresh(gridCopy);
 assert.equal(gridCopy.querySelectorAll('.mobishop-unified-products').length,0);
 assert.equal(gridCopy.querySelectorAll('[name$="[layout]"]').length,1);s.w.close();
});
test('conversion retains an invalid legacy count visibly until corrected',()=>{
 for(const value of ['0','51','']){
  const s=setup(true);s.field('limit').value=value;s.refresh();s.card.querySelector('[data-convert-product-grid]').click();
  assert.equal(s.field('limit').value,value);assert.equal(s.field('limit').validity.valid,false);
  s.field('limit').value='all';s.field('limit').dispatchEvent(new s.w.Event('change',{bubbles:true}));
  assert.equal(s.field('limit').validity.valid,true);s.w.close();
 }
});
