'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const {JSDOM}=require('jsdom');
const p=require('./patch-arrow-gap.cjs');
const {editorFunction}=require('./prepare-catalog-grid.cjs');
const fixtures=process.env.KIDIA_ARROW_GAP_FIXTURES;
if(!fixtures)throw Error('Set KIDIA_ARROW_GAP_FIXTURES to the verified placement-enabled captured sources.');
const files={Home:'home-arrow-placement-d005d074a584.html',Frame:'frame-arrow-placement-bc5eef945b6c.js',Editor:'editor-arrow-placement-64a3020ca877.js',Sections:'settings-arrow-placement-3eb4a7713184.js'};
const before={},after={};
for(const [kind,name] of Object.entries(files)){before[kind]=fs.readFileSync(path.join(fixtures,name),'utf8');after[kind]=p['patch'+kind](before[kind]);}
function preview(source){const marker=source.indexOf("// Mirror the original plugin's build_api_data/build_api_block boundary.");const start=source.lastIndexOf('(function (host)',marker),ending="}(typeof window === 'object' ? window : globalThis));",end=source.indexOf(ending,marker)+ending.length;assert(start>=0&&end>start);const context={module:{exports:{}},URL};vm.runInNewContext(source.slice(start,end),context);return context.module.exports;}
const oldPreview=preview(before.Frame),newPreview=preview(after.Frame),plain=x=>JSON.parse(JSON.stringify(x));
function template(type){const anchor='<script type="text/html" id="tmpl-mobishop-block-'+type+'">';const start=after.Home.indexOf(anchor)+anchor.length;assert(start>=anchor.length);const end=after.Home.indexOf('</script>',start);return after.Home.slice(start,end);}
function setup(t,type,source=after.Editor,sections=after.Sections){
 const dom=new JSDOM('<form>'+template(type)+'</form>',{runScripts:'outside-only',url:'https://builder.test/'});t.after(()=>dom.window.close());const w=dom.window,card=w.document.querySelector('.mobishop-builder-block');
 const input=key=>card.querySelector((key==='show_arrows'?'input[type="checkbox"]':'')+'[name$="[settings]['+key+']"]');
 w.eval('var actionChoices={category:[]};var builder=document.querySelector("form");'+['refreshUnifiedProducts','refreshQuickLinkNavigation','toArray','getBlocks','settingPath','assignSetting','serializeBlocks'].map(name=>editorFunction(source,name)).join('\n'));
 w.eval(sections);w.document.dispatchEvent(new w.Event('DOMContentLoaded'));
 const refresh=()=>w.refreshQuickLinkNavigation(card); const set=(key,value)=>{const field=input(key);if(field.type==='checkbox')field.checked=value;else field.value=String(value);refresh();};
 set('layout','carousel');set('arrow_placement','outside');set('show_arrows',true);
 return {w,card,input,refresh,set,visible:()=>!input('arrow_gap').closest('.mobishop-builder-field').hidden,saved:()=>w.serializeBlocks()[0].settings};
}
test('pure captured patches reject second application and changed boundaries, preserving unrelated source',()=>{
 for(const kind of Object.keys(files)){assert.throws(()=>p['patch'+kind](after[kind]));assert.equal(p['patch'+kind](before[kind]+'\n/* concurrent untouched */'),after[kind]+'\n/* concurrent untouched */');}
 assert.throws(()=>p.patchHome(before.Home.replace(/Arrow placement/g,'Changed')));
 assert.throws(()=>p.patchFrame(before.Frame.replace('applySetting(window.KidiaArrowPlacementSettings(savedBlock), []);','changed')));
 assert.throws(()=>p.patchEditor(before.Editor.replace("show(element, field('show_arrows').checked || sharedDotsColor);",'changed')));
});
for(const type of ['quick_links','product_grid']) {
 test(type+': actual captured controls share Show arrows row; optional decimals and off/inside values survive serialization',t=>{
  const h=setup(t,type),gap=h.input('arrow_gap'),row=gap.closest('.mobishop-carousel-arrow-row');
  assert(row&&row.contains(h.input('show_arrows')));assert.equal(gap.placeholder,'Auto');assert.equal(gap.required,false);assert.equal(gap.step,'any');
  for(const value of ['0','4.5','24','']) {
   h.set('arrow_gap',value);assert(gap.validity.valid);assert(h.visible());assert.equal(h.saved().arrow_gap,value);
   h.set('arrow_placement','inside');assert(!h.visible());assert.equal(h.saved().arrow_gap,value);
   h.set('arrow_placement','outside');h.set('show_arrows',false);assert(!h.visible());assert.equal(h.saved().arrow_gap,value);
   h.set('show_arrows',true);assert(h.visible());
  }
  const snapshot=JSON.stringify(h.saved());for(let i=0;i<4;i++)h.refresh();assert.equal(JSON.stringify(h.saved()),snapshot);assert.equal(h.card.querySelectorAll('[name$="[arrow_gap]"]').length,1);
 });
 test(type+': invalid spacing remains visible and focusable when arrows/layout are off',t=>{
  const h=setup(t,type);h.set('layout','grid');h.set('show_arrows',false);h.set('arrow_placement','inside');
  for(const value of ['-1','24.5']) {h.set('arrow_gap',value);assert(!h.input('arrow_gap').validity.valid);assert(h.visible());assert(!h.input('arrow_gap').disabled);let parent=h.input('arrow_gap');while(parent){assert(!parent.hidden,parent.className);parent=parent.parentElement;}h.input('arrow_gap').focus();assert.equal(h.w.document.activeElement,h.input('arrow_gap'));}
  h.set('arrow_gap','4.5');assert(!h.visible());assert.equal(h.saved().arrow_gap,'4.5');
 });
 test(type+': preview forwards only finite numeric spacing and keeps omitted/Auto legacy geometry',()=>{
  const settings={arrow_placement:'outside',title:'Untouched',items:[]};
  for(const value of [0,4.5,24,'0','4.5','24'])assert.equal(newPreview.data(type,{...settings,arrow_gap:value},{}).arrow_gap,Number(value));
  for(const value of [undefined,null,'',false,true,[],{},NaN,Infinity,-1,24.5,'4px','1e1']){const data=plain(newPreview.data(type,{...settings,arrow_gap:value},{}));assert(!Object.hasOwn(data,'arrow_gap'));assert.deepEqual(data,plain(oldPreview.data(type,settings,{})));}
  assert.deepEqual(plain(newPreview.data(type,settings,{})),plain(oldPreview.data(type,settings,{})));
 });
 test(type+': captured initial hydration reopens numeric values and explicitly clears Auto',t=>{
  const h=setup(t,type);
  h.w.eval(after.Frame.slice(0,after.Frame.indexOf('(function (scope)')));
  h.w.eval('var rendered=document.querySelector(".mobishop-builder-block"),homeHeadingFields=new Set();'+editorFunction(after.Frame,'setHydratedFieldValue')+'\n'+editorFunction(after.Frame,'applySetting'));
  for(const value of [0,4.5,24,null,undefined,'']) {
   h.input('arrow_gap').value='23';const settings={title:'Same title'};if(value!==undefined)settings.arrow_gap=value;
   const block={type,settings},snapshot=JSON.stringify(block);
   h.w.applySetting(h.w.KidiaArrowGapSettings(block),[]);
   assert.equal(h.input('arrow_gap').value,value==null?'':String(value));assert.equal(JSON.stringify(block),snapshot);
   const serialized=h.saved();assert.equal(serialized.arrow_gap,value==null?'':String(value));
   const data=newPreview.data(type,serialized,{});if(value==null||value==='')assert(!Object.hasOwn(data,'arrow_gap'));else assert.equal(data.arrow_gap,value);
  }
 });
 test(type+': repository editor uses the same captured visibility/grouping behavior',t=>{
  const h=setup(t,type,fs.readFileSync(path.resolve(__dirname,'../../mobishop/admin/assets/home-builder.js'),'utf8'),fs.readFileSync(path.resolve(__dirname,'../../mobishop/admin/assets/settings-sections.js'),'utf8'));
  h.set('arrow_gap','4.5');assert(h.visible());h.set('arrow_placement','inside');assert(!h.visible());h.set('arrow_gap','25');assert(h.visible());
 });
 test(type+': actual save receipt clears a previous explicit gap when server omits Auto',t=>{
  const h=setup(t,type);h.w.TextEncoder=TextEncoder;h.w.TextDecoder=TextDecoder;
  h.w.eval(after.Frame.slice(0,after.Frame.indexOf('(function (scope)')));
  const marker=after.Frame.indexOf('scope.KidiaApplicationSave = '),start=after.Frame.lastIndexOf('(function (scope)',marker),ending="})(typeof window !== 'undefined' ? window : globalThis);",end=after.Frame.indexOf(ending,marker)+ending.length;
  h.w.eval(after.Frame.slice(start,end));
  h.w.eval(editorFunction(after.Frame,'scalarBooleanCheckboxes')+'\n'+editorFunction(after.Frame,'setHydratedFieldValue'));
  for(const value of [0,4.5,24,undefined]) {
   h.input('arrow_gap').value='21';const settings={title:'Preserved title',items:[]};if(value!==undefined)settings.arrow_gap=value;
   const blocks=[{id:'saved_row',library_id:'saved_library',type,name:'Same row',settings,enabled:true,status:'published',order:1}];
   const saved={entries:[['blocks_payload_encoding','base64'],['blocks_payload',Buffer.from(JSON.stringify(blocks)).toString('base64')]]};
   h.w.KidiaApplicationSave.applyHome(h.w.document.querySelector('form'),saved,h.w.setHydratedFieldValue);
   assert.equal(h.input('arrow_gap').value,value===undefined?'':String(value));assert.equal(h.saved().arrow_gap,value===undefined?'':String(value));assert.equal(h.saved().title,'Preserved title');
  }
 });
}
