const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {JSDOM} = require('jsdom');
const source = fs.readFileSync(path.join(__dirname, 'category-designer.js'), 'utf8');
function setup() {
  const dom = new JSDOM(`<form><section class="mobishop-category-general"><select name="category_general[category_layout]"><option value="default">Default</option><option value="visual_grid" selected>Old grid</option></select><label>Open categories<select name="category_general[navigation_mode]"><option value="separate_page">Separate</option><option value="expand_inline">Inline</option></select></label><label class="mobishop-category-toggle-field"><b>Show arrow</b><span class="mobishop-page-master-toggle"><input type="hidden" name="category_general[show_arrow]" value="0"><input type="checkbox" name="category_general[show_arrow]" value="1" checked><span class="mobishop-toggle-state"></span></span></label><input name="category_general[grid_columns]" value="3"><input name="category_general[card_height]" value="0"><input name="category_general[image_fit]" value="cover"></section><section class="mobishop-category-items"><ul class="mobishop-category-list"><li class="mobishop-category-row" data-term-id="999">Old QA category<input name="categories[999][hidden]" value="0"></li></ul></section></form>`, {url:'https://builder.example/',runScripts:'outside-only'});
  dom.window.eval(source);
  return {dom, w:dom.window, root:dom.window.document.querySelector('form'), api:dom.window.KidiaCategoryDesigner};
}
const catalog = [
  {id:41,name:'Clothing',parent:0,image:'https://shop.example/clothes.jpg'},
  {id:42,name:'Children',parent:41},
  {id:43,name:'Newborn',parent:42},
  {id:44,name:'Home',parent:0},
];
test('saved root and child images resolve by restored media ID, including unchanged catalogs', () => {
  const s=setup(), store={public_id:'a',category_items:catalog};
  const images={100:{image_url:'https://shop.example/new-root.webp'},101:{image_url:'https://shop.example/new-child.webp'}};
  s.api.hydrate(s.root,store,{},null,images);
  for(const [category,id] of [[41,100],[42,101]])s.root.querySelector(`[name="categories[${category}][image_id]"]`).value=String(id);
  s.api.syncArtwork(s.root);
  assert.equal(s.root.querySelector('[data-term-id="41"] .mobishop-category-image img').src,images[100].image_url);
  assert.equal(s.root.querySelector('[data-term-id="42"] .mobishop-category-image img').src,images[101].image_url);
  s.root.querySelector('[name="categories[41][image_id]"]').value='101';
  assert.equal(s.api.hydrate(s.root,store,{},null,images),false);
  assert.equal(s.root.querySelector('[data-term-id="41"] .mobishop-category-image img').src,images[101].image_url);
  s.dom.window.close();
});
test('draft selections survive refresh, clearing restores website image, unresolved IDs do not fake custom art', () => {
  const s=setup(),store={public_id:'a',category_items:catalog};s.api.hydrate(s.root,store);
  s.api.rememberArtwork(s.root,200,'https://shop.example/draft.webp');
  s.root.querySelector('[name="categories[41][image_id]"]').value='200';
  s.api.refresh(s.root,{...store,category_items:[...catalog,{id:50,name:'Extra'}]});
  assert.equal(s.root.querySelector('[data-term-id="41"] .mobishop-category-image img').src,'https://shop.example/draft.webp');
  s.root.querySelector('[name="categories[41][image_id]"]').value='0';s.api.syncArtwork(s.root);
  assert.equal(s.root.querySelector('[data-term-id="41"] .mobishop-category-image img').src,catalog[0].image);
  s.root.querySelector('[name="categories[41][image_id]"]').value='999';s.api.syncArtwork(s.root);
  assert.equal(s.root.querySelector('[data-term-id="41"] .mobishop-category-image img'),null);
  s.dom.window.close();
});
test('artwork and unsaved category drafts never cross connected stores', () => {
  const s=setup();s.api.hydrate(s.root,{public_id:'a',category_items:catalog},{},null,{200:'https://shop.example/a.webp'});
  s.root.querySelector('[name="categories[41][image_id]"]').value='200';
  s.root.querySelector('[name="categories[41][name]"]').value='Private draft';
  s.api.refresh(s.root,{public_id:'b',category_items:catalog});
  assert.equal(s.root.querySelector('[name="categories[41][image_id]"]').value,'0');
  assert.equal(s.root.querySelector('[name="categories[41][name]"]').value,'');
  s.root.querySelector('[name="categories[41][image_id]"]').value='200';s.api.syncArtwork(s.root);
  assert.equal(s.root.querySelector('[data-term-id="41"] .mobishop-category-image img'),null);
  s.dom.window.close();
});
test('a temporarily empty new store cannot revive previous-store saved entries', () => {
  const s=setup();s.api.hydrate(s.root,{public_id:'a',category_items:catalog},{entries:[['categories[41][name]','Store A alias'],['categories[41][image_id]','111']]});
  s.api.refresh(s.root,{public_id:'b',category_items:[]});
  s.api.refresh(s.root,{public_id:'b',category_items:catalog});
  assert.equal(s.root.querySelector('[name="categories[41][name]"]').value,'');
  assert.equal(s.root.querySelector('[name="categories[41][image_id]"]').value,'0');
  s.dom.window.close();
});
test('new category highlights use each merchant brand without replacing saved colors', () => {
  const s=setup();s.api.prepare(s.root);
  const key='category_general[name_highlight_color]';
  for(const brand of ['#4da99b','#cc7722']){
    const settings={entries:[['category_general[font_size]','18']]};
    s.api.hydrate(s.root,{category_items:catalog},settings,{primary_color:brand});
    assert.equal(new Map(settings.entries).get(key),brand);
    assert.equal(new Map(settings.entries).get('category_general[font_size]'),'18');
  }
  for(const custom of ['#abcdef','#eff8f5']){
    const settings={entries:[[key,custom]]};
    s.api.hydrate(s.root,{category_items:catalog},settings,{primary_color:'#4da99b'});
    assert.equal(new Map(settings.entries).get(key),custom);
  }
  const settings={entries:[]};
  s.api.hydrate(s.root,{category_items:catalog},settings,{primary_color:'invalid'});
  assert.equal(settings.entries.length,0);
  s.dom.window.close();
});
test('name highlight controls install once and preserve choice across designs', () => {
  const s=setup(); s.api.prepare(s.root); s.api.prepare(s.root);
  const check=s.root.querySelector('[name="category_general[name_highlight_enabled]"][type="checkbox"]');
  const color=s.root.querySelector('[name="category_general[name_highlight_color]"]');
  assert.equal(s.root.querySelectorAll('[name="category_general[name_highlight_color]"]').length,1);
  assert.equal(check.checked,false);
  assert.equal(color.value,'#eff8f5');
  assert.deepEqual(Array.from(new s.w.FormData(s.root).getAll(check.name)),['0']);
  check.click(); color.value='#e0f2ed';
  for(const button of s.root.querySelectorAll('.kidia-category-design')) {
    button.click(); assert.equal(check.checked,true); assert.equal(color.value,'#e0f2ed');
  }
  assert.deepEqual(Array.from(new s.w.FormData(s.root).getAll(check.name)),['0','1']);
  check.click();
  assert.deepEqual(Array.from(new s.w.FormData(s.root).getAll(check.name)),['0']);
  assert.equal(color.value,'#e0f2ed');
  s.dom.window.close();
});
test('view all settings survive design choices and use ordinary form persistence', () => {
  const s=setup(); s.api.prepare(s.root); s.api.prepare(s.root);
  const root=s.root.querySelector('[name="category_general[root_view_all_mode]"]');
  const style=s.root.querySelector('[name="category_general[view_all_style]"]');
  const navigation=s.root.querySelector('[name="category_general[navigation_mode]"]');
  navigation.value='products_with_children';
  assert.equal(s.root.querySelectorAll('[name="category_general[root_view_all_mode]"]').length,1);
  const viewAll=s.root.querySelector('.kidia-category-view-all');
  assert.equal(s.root.querySelectorAll('.kidia-category-view-all').length,1);
  assert.equal(viewAll.querySelector('h4').textContent,'View all button');
  assert.ok(viewAll.contains(root)&&viewAll.contains(style));
  assert.deepEqual(Array.from(root.options,n=>[n.value,n.textContent]),[['hidden','Hide heading and button'],['visible','Show heading and button']]);
  assert.deepEqual(Array.from(style.options,n=>n.value),['outline','soft']);
  assert.match(s.root.querySelector('#'+root.getAttribute('aria-describedby')).textContent,/still appears inside a category/);
  assert.equal(root.value,'hidden'); assert.equal(style.value,'outline');
  root.value='visible'; style.value='soft';
  for(const button of s.root.querySelectorAll('.kidia-category-design'))button.click();
  const form=new s.w.FormData(s.root);
  assert.equal(form.get(root.name),'visible'); assert.equal(form.get(style.name),'soft');
  assert.equal(form.get(navigation.name),'products_with_children');
  s.dom.window.close();
});
test('arrow switch stays independent of View all and category navigation settings', () => {
  const s=setup();s.api.prepare(s.root);s.api.prepare(s.root);
  const arrow=s.root.querySelector('[name="category_general[show_arrow]"][type="checkbox"]');
  const navigation=s.root.querySelector('[name="category_general[navigation_mode]"]');
  const mode=s.root.querySelector('[name="category_general[root_view_all_mode]"]');
  const style=s.root.querySelector('[name="category_general[view_all_style]"]');
  assert.equal(arrow.getAttribute('aria-label'),'Show arrows on category cards');
  assert.equal(arrow.getAttribute('aria-describedby'),'kidia-category-arrow-help');
  assert.match(s.root.querySelector('#kidia-category-arrow-help').textContent,/still opens when tapped/);
  assert.equal(navigation.options[1].textContent,'Expand subcategories here');
  assert.equal(s.root.querySelectorAll('#kidia-category-arrow-help').length,1);
  assert.equal(s.root.querySelectorAll('#kidia-category-navigation-help').length,1);
  mode.value='visible';style.value='soft';navigation.value='products_with_children';
  arrow.click();
  let values=new s.w.FormData(s.root);
  assert.deepEqual(values.getAll(arrow.name),['0']);
  assert.equal(values.get(mode.name),'visible');
  assert.equal(values.get(style.name),'soft');
  assert.equal(values.get(navigation.name),'products_with_children');
  arrow.click();mode.value='hidden';
  values=new s.w.FormData(s.root);
  assert.deepEqual(values.getAll(arrow.name),['0','1']);
  assert.equal(values.get(mode.name),'hidden');
  assert.equal(values.get(style.name),'soft');
  assert.equal(values.get(navigation.name),'products_with_children');
  s.dom.window.close();
});
test('captured QA categories cannot leak into another connected merchant', () => {
  const s=setup();s.api.prepare(s.root);
  assert.equal(s.root.querySelectorAll('.mobishop-category-row').length,0);
  s.api.hydrate(s.root,{public_id:'merchant-a',url:'https://shop.example',category_items:catalog});
  assert.deepEqual(Array.from(s.root.querySelectorAll('.mobishop-category-row'),n=>n.dataset.termId),['41','42','43','44']);
  assert.equal(s.root.querySelector('[data-term-id="43"]').parentElement.dataset.parentId,'42');
  assert.equal(s.root.querySelector('[name="categories[999][hidden]"]'),null);
  s.api.hydrate(s.root,{public_id:'merchant-b',category_items:[{id:7,name:'Different shop'}]});
  assert.deepEqual(Array.from(s.root.querySelectorAll('.mobishop-category-row'),n=>n.dataset.termId),['7']);
  s.api.hydrate(s.root,{public_id:'merchant-empty',category_items:[]});
  assert.equal(s.root.querySelectorAll('.mobishop-category-row').length,0);
  s.dom.window.close();
});
test('ten curated designs preserve merchant records and navigation preference', () => {
  const s=setup();s.api.prepare(s.root);s.api.hydrate(s.root,{category_items:catalog});
  const buttons=Array.from(s.root.querySelectorAll('.kidia-category-design'));
  assert.equal(buttons.length,10);
  assert.equal(s.root.querySelector('[name="category_general[category_layout]"]').hidden,true);
  assert.equal(s.root.querySelector('[name="category_general[category_layout]"]').tabIndex,-1);
  assert.equal(s.root.querySelector('[data-design="visual_grid"]').getAttribute('aria-pressed'),'true');
  const records=()=>Array.from(new s.w.FormData(s.root)).filter(([key])=>key.startsWith('categories['));
  const before=records();
  for(const button of buttons){button.click();assert.equal(s.root.querySelector('[name="category_general[category_layout]"]').value,button.dataset.design);assert.equal(button.getAttribute('aria-pressed'),'true');assert.equal(s.root.querySelector('[name="category_general[navigation_mode]"]').value,'separate_page');assert.deepEqual(records(),before);}
  s.root.querySelector('[data-design="visual_grid"]').click();
  assert.equal(s.root.querySelector('[name="category_general[grid_columns]"]').value,'2');
  assert.equal(s.root.querySelector('[name="category_general[card_height]"]').value,'0');
  assert.equal(s.root.querySelector('[name="category_general[image_fit]"]').value,'contain');
  // A saved state hydration can update the layout before dispatching a change on another field.
  s.root.querySelector('[name="category_general[category_layout]"]').value='sidebar';
  s.root.querySelector('[name="category_general[grid_columns]"]').dispatchEvent(new s.w.Event('change',{bubbles:true}));
  assert.equal(s.root.querySelector('[data-design="sidebar"]').getAttribute('aria-pressed'),'true');
  s.dom.window.close();
});
test('invalid or circular parents and untrusted image URLs stay safe', () => {
  const s=setup();const result=s.api.normalize([{id:1,name:'A',parent:2,image:'javascript:alert(1)'},{id:2,name:'B',parent:1},{id:3,name:'Orphan',parent:999},{id:'bad'}]);
  assert.equal(result.length,3);assert.equal(result[0].parent,0);assert.equal(result[0].image,'');assert.equal(result[2].parent,0);
  s.dom.window.close();
});
test('catalog refresh recovers a failed first load and keeps saved names', () => {
  const s=setup();s.api.prepare(s.root);
  s.api.hydrate(s.root,{items_error:'Temporary outage'},{entries:[['categories[41][name]','Saved clothing']]});
  s.api.refresh(s.root,{url:'https://shop.example',category_items:catalog});
  assert.equal(s.root.querySelectorAll('.mobishop-category-row').length,4);
  assert.equal(s.root.querySelector('[name="categories[41][name]"]').value,'Saved clothing');
  assert.match(s.root.querySelector('.kidia-category-source').textContent,/4 categories from shop.example/);
  s.dom.window.close();
});
test('updated catalog preserves unsaved names and never restores removed IDs', () => {
  const s=setup();s.api.prepare(s.root);s.api.hydrate(s.root,{category_items:catalog});
  s.root.querySelector('[name="categories[41][name]"]').value='Unsaved draft';
  s.api.refresh(s.root,{category_items:[...catalog.slice(0,3),{id:50,name:'New category'}]});
  assert.equal(s.root.querySelector('[name="categories[41][name]"]').value,'Unsaved draft');
  assert.equal(s.root.querySelector('[data-term-id="44"]'),null);
  assert.ok(s.root.querySelector('[data-term-id="50"]'));
  // Keep the hidden fallback at 1 so a later uncheck really hides the category.
  s.root.querySelector('[name="categories[41][hidden]"][type="checkbox"]').checked=false;
  assert.deepEqual(Array.from(new s.w.FormData(s.root).getAll('categories[41][hidden]')),['1']);
  s.api.refresh(s.root,{items_error:'Temporary failure',category_items:[]});
  assert.equal(s.root.querySelectorAll('.mobishop-category-row').length,4);
  s.dom.window.close();
});

test('name strip spacing installs once beside existing highlight controls and persists on design changes', () => {
  const s=setup(); s.api.prepare(s.root);
  const input=s.root.querySelector('[name="category_general[name_vertical_padding]"]');
  assert.equal(input.value,'7'); input.value='4';
  s.api.prepare(s.root);
  assert.equal(s.root.querySelectorAll('[name="category_general[name_vertical_padding]"]').length,1);
  for(const button of s.root.querySelectorAll('.kidia-category-design'))button.click();
  assert.equal(new s.w.FormData(s.root).get(input.name),'4');
  s.dom.window.close();
});
