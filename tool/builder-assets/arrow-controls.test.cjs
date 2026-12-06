'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const {execFileSync}=require('node:child_process');
const {JSDOM}=require('jsdom');
const {editorFunction}=require('./prepare-catalog-grid.cjs');
const root=path.resolve(__dirname,'../..');
const editor=fs.readFileSync(path.join(root,'mobishop/admin/assets/home-builder.js'),'utf8');
const sections=fs.readFileSync(path.join(root,'mobishop/admin/assets/settings-sections.js'),'utf8');
const scratch=fs.mkdtempSync(path.join(os.tmpdir(),'arrow-controls-'));
const markup={};
for(const [type,script] of [['quick_links','quick-links-navigation-test.php'],['product_grid','unified-products-test.php']]){
 const file=path.join(scratch,type+'.html');
 execFileSync(process.env.MOBISHOP_TEST_PHP||'php',[path.join(root,'mobishop/tests',script),file]);
 markup[type]=fs.readFileSync(file,'utf8');
}
test.after(()=>fs.rmSync(scratch,{recursive:true,force:true}));
function setup(t,type){
 const dom=new JSDOM('<form><section class="mobishop-builder-block" data-type="'+type+'"><div class="mobishop-builder-settings-content">'+markup[type]+'</div></section></form>',{runScripts:'outside-only'});
 t.after(()=>dom.window.close());const w=dom.window,card=w.document.querySelector('section');
 w.eval('var actionChoices={category:[]};'+editorFunction(editor,'refreshUnifiedProducts')+'\n'+editorFunction(editor,'refreshQuickLinkNavigation')+';window.refresh=refreshQuickLinkNavigation;');
 const input=key=>card.querySelector((key.startsWith('show_')?'input[type="checkbox"]':'')+'[name$="[settings]['+key+']"]');
 input('layout').value='carousel';
 w.refresh(card);w.eval(sections);w.document.dispatchEvent(new w.Event('DOMContentLoaded'));w.refresh(card);
 const change=(key,value)=>{const c=input(key);if(c.type==='checkbox')c.checked=value;else c.value=value;c.dispatchEvent(new w.Event('change',{bubbles:true}));};
 const saved=()=>Object.fromEntries(new w.FormData(w.document.querySelector('form')));
 return {w,card,input,change,saved};
}
for(const type of ['quick_links','product_grid']){
 test(type+': one shared row preserves original controls, shapes and position options',t=>{
  const s=setup(t,type),row=s.card.querySelector('.mobishop-carousel-arrow-row');assert(row);
  const keys=['show_arrows','arrow_position','arrow_placement','arrow_style','arrow_size','arrow_color','arrow_background'];
  for(const key of keys)assert.equal(s.input(key).closest('.mobishop-builder-field').parentElement,row,key);
  assert.deepEqual(Array.from(s.input('arrow_position').options,o=>o.value),['sides','top','bottom']);
  assert.deepEqual(Array.from(s.input('arrow_style').options,o=>o.value),['circle','rounded','plain']);
  assert.deepEqual(Array.from(s.input('arrow_placement').options,o=>o.value),['inside','outside']);
  s.change('arrow_placement','outside');
  assert(row.textContent.includes('Show arrows'));
  s.change('show_arrows',true);for(const key of keys)assert(!s.input(key).closest('.mobishop-builder-field').hidden,key);
  s.change('arrow_position','top');s.change('arrow_style','rounded');s.change('arrow_size','27.5');
  const originalNodes=keys.map(s.input),before=s.saved();
  for(let i=0;i<4;i++){s.w.refresh(s.card);s.w.document.dispatchEvent(new s.w.Event('mobishop:cms-page-ready'));}
  assert.deepEqual(s.saved(),before);assert.equal(s.card.querySelectorAll('.mobishop-carousel-arrow-row').length,1);
  keys.forEach((key,i)=>assert.equal(s.input(key),originalNodes[i]));
 });
 test(type+': off hides details while retaining values; invalid settings remain reachable',t=>{
  const s=setup(t,type);s.change('show_arrows',true);s.change('arrow_position','bottom');s.change('arrow_style','plain');s.change('show_arrows',false);
  assert(!s.input('show_arrows').closest('.mobishop-builder-field').hidden);
  for(const key of ['arrow_position','arrow_placement','arrow_style','arrow_size','arrow_color','arrow_background'])assert(s.input(key).closest('.mobishop-builder-field').hidden,key);
  assert.equal(s.input('arrow_position').value,'bottom');assert.equal(s.input('arrow_style').value,'plain');
  s.change('arrow_size','999');assert(!s.input('arrow_size').closest('.mobishop-builder-field').hidden);
  s.change('layout','grid');assert(!s.input('arrow_size').closest('.mobishop-builder-field').hidden);
 });
}
test('Quick Links dots keep their shared color editable when arrows are off',t=>{
 const s=setup(t,'quick_links');s.change('show_dots',true);s.change('show_arrows',false);
 assert(!s.input('arrow_color').closest('.mobishop-builder-field').hidden);
 assert(s.input('arrow_position').closest('.mobishop-builder-field').hidden);
 s.change('arrow_color','#123456');assert.equal(s.saved()[s.input('arrow_color').name],'#123456');
});
