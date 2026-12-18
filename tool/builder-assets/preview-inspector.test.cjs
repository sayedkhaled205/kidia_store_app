const {test}=require('node:test');
const assert=require('node:assert/strict');
const {JSDOM}=require('jsdom');
const fs=require('node:fs');
const source=fs.readFileSync(__dirname+'/preview-inspector.js','utf8');
function setup(page='home',markup='') {
  const dom=new JSDOM('<iframe id="kidia-shared-flutter"></iframe><iframe id="kidia-central-frame"></iframe>',{url:'https://builder.example/',runScripts:'outside-only'});
  const w=dom.window, editor=w.document.getElementById('kidia-central-frame'), phone=w.document.getElementById('kidia-shared-flutter');
  editor.dataset.screen=page==='splash'?'splash':page+'-builder';
  const doc=editor.contentDocument;
  doc.body.innerHTML=markup || '<div class="mobishop-builder-block is-collapsed" data-library-id="products"><input class="mobishop-block-id" value="products-42"><div class="mobishop-builder-block__header"><button class="mobishop-toggle-block-settings" aria-expanded="false"></button></div><div class="mobishop-builder-block__body"><input id="draft" value="Unsaved title"></div></div>';
  let clicks=0, changes=0, scrolls=[]; doc.addEventListener('click',()=>clicks++); doc.addEventListener('change',()=>changes++);
  editor.contentWindow.HTMLElement.prototype.scrollIntoView=function(){scrolls.push(this);};
  w.eval(source);
  const send=(value,opts={})=>w.dispatchEvent(new w.MessageEvent('message',{origin:'https://builder.example',source:phone.contentWindow,data:JSON.stringify({type:'mobishop-preview-edit',page,target:'products-42',...value}),...opts}));
  return {dom,w,editor,phone,doc,send,scrolls,counts:()=>({clicks,changes})};
}
test('exact stable block opens without changing unsaved values or forwarding center clicks',()=>{
  const s=setup(); s.send();
  const card=s.doc.querySelector('.mobishop-builder-block');
  assert.equal(card.classList.contains('is-collapsed'),false);
  assert.equal(card.querySelector('button').getAttribute('aria-expanded'),'true');
  assert.equal(s.doc.querySelector('#draft').value,'Unsaved title');
  assert.deepEqual(s.counts(),{clicks:0,changes:0});
  assert.equal(s.scrolls[0],card); s.dom.window.close();
});
test('repeated instance IDs select exact recommendation and open header subsection',()=>{
  const s=setup('wishlist','<section class="mobishop-page-card" data-element="products_recommendations" data-instance-id="first"><div class="mobishop-page-card__body" hidden></div></section><section class="mobishop-page-card" data-element="products_recommendations" data-instance-id="second"><div class="mobishop-page-card__body" hidden></div></section><section class="mobishop-page-card" data-chrome-part="header"><div class="mobishop-page-card__body" hidden><details><section data-item-section="cart">Cart controls</section></details></div></section>');
  s.send({target:'second'}); assert.equal(s.doc.querySelector('[data-instance-id="first"]>div').hidden,true);
  assert.equal(s.doc.querySelector('[data-instance-id="second"]>div').hidden,false);
  s.send({target:'header',item:'cart'});
  assert.equal(s.doc.querySelector('details').open,true);
  assert.equal(s.scrolls.at(-1).dataset.itemSection,'cart');
  assert.deepEqual(s.counts(),{clicks:0,changes:0}); s.dom.window.close();
});
test('account toolbar shortcuts open spacing and cart without changing the draft',()=>{
  const s=setup('account','<section class="mobishop-page-card" data-chrome-part="header" data-page="account"><div class="mobishop-page-card__body" hidden><div class="mobishop-chrome-composer"><input type="hidden" class="mobishop-chrome-layout-json" value="legacy"></div><section data-item-section="cart" hidden></section><div data-setting="icon_gap"></div></div></section>');
  const mount=fs.readFileSync(__dirname+'/../../tools/builder_review/account-toolbar.js','utf8');
  s.editor.contentWindow.eval(mount+'\nshowAccountToolbar(document);showAccountToolbar(document);');
  const shortcuts=s.doc.querySelectorAll('.wm-account-positions button');
  assert.equal(shortcuts.length,2);
  for (const item of ['settings','language']) {
    s.send({target:'header',item});
    assert.equal(s.scrolls.at(-1).dataset.setting,'icon_gap');
  }
  s.send({target:'header',item:'cart'});
  assert.equal(s.scrolls.at(-1).dataset.itemSection,'cart');
  assert.equal(s.scrolls.at(-1).hidden,false);
  shortcuts[0].click();
  assert.equal(s.scrolls.at(-1).dataset.setting,'icon_gap');
  shortcuts[1].click();
  assert.equal(s.scrolls.at(-1).dataset.itemSection,'cart');
  assert.equal(s.doc.querySelector('.mobishop-chrome-layout-json').value,'legacy');
  assert.equal(s.counts().changes,0);
  s.dom.window.close();
});
test('rejects wrong origins, inactive frames, invalid pages and malformed targets',()=>{
  const s=setup();
  s.send({}, {origin:'https://evil.example'}); s.send({}, {source:s.editor.contentWindow});
  s.send({page:'setup'}); s.send({target:null}); s.send({item:'cart]'});
  assert.equal(s.scrolls.length,0); s.dom.window.close();
});
test('waits for requested editor; later selection wins without reloading the phone',async()=>{
  const s=setup(); let requested=[];
  s.w.addEventListener('mobishop:preview-edit-page',e=>requested.push(e.detail.screen));
  const runtime=s.phone;
  s.send({page:'category',target:'category'});
  s.send({page:'catalog',target:'product_grid'});
  s.editor.dataset.screen='catalog-builder';
  s.doc.body.innerHTML='<section class="mobishop-page-card" data-element="product_grid"><div class="mobishop-page-card__body" hidden></div></section>';
  await new Promise(r=>setTimeout(r,150));
  assert.deepEqual(requested,['category-builder','catalog-builder']);
  assert.equal(s.doc.querySelector('.mobishop-page-card__body').hidden,false);
  assert.equal(s.w.document.getElementById('kidia-shared-flutter'),runtime);
  s.dom.window.close();
});

test('opens the selected header or footer section even on a cold hidden card',()=>{
  const s=setup('product', ['header','footer'].map(part =>
    '<section class="mobishop-fixed-chrome-card mobishop-page-card" data-chrome-part="'+part+'"><div class="mobishop-page-card__body" hidden><section data-item-section="cart" hidden></section><section data-item-section="search_bar" hidden></section><div data-footer-item-setting="share" hidden></div></div></section>'
  ).join(''));
  for (const [target,item] of [['header','search_bar'],['footer','cart'],['footer','share']]) {
    s.send({target,item});
    const selected=s.scrolls.at(-1);
    assert.equal(selected.closest('[data-chrome-part]').dataset.chromePart,target);
    assert.equal(selected.dataset.itemSection||selected.dataset.footerItemSetting,item);
    assert.equal(selected.closest('[hidden]'),null);
  }
  assert.deepEqual(s.counts(),{clicks:0,changes:0}); s.dom.window.close();
});
test('connected category disclosure opens the right child and retains draft names',()=>{
  const s=setup('category','<section class="mobishop-page-card" data-element="category"><div class="mobishop-page-card__body" hidden><details class="kidia-category-appearance"><section class="mobishop-category-general"><div class="kidia-category-view-all"></div></section></details><div class="mobishop-category-items" data-menu-ready="1"><ul><li class="mobishop-category-row" data-term-id="18" data-menu-depth="0"><button class="kidia-branch-toggle" aria-expanded="false" type="button"></button></li><li class="mobishop-category-row kidia-branch-hidden" data-term-id="67" data-menu-depth="1"><div class="mobishop-category-card"><button type="button" class="kidia-menu-toggle" aria-expanded="false"></button><div class="kidia-menu-details" hidden><input value="My pending title"></div></div></li></ul></div></div></section>');
  const branch=s.doc.querySelector('.kidia-branch-toggle');
  branch.onclick=()=>{branch.setAttribute('aria-expanded','true');s.doc.querySelector('[data-term-id="67"]').classList.remove('kidia-branch-hidden');};
  s.send({target:'category',item:'67'});
  assert.equal(s.scrolls.at(-1).parentElement.dataset.termId,'67');
  assert.equal(s.doc.querySelector('.kidia-menu-toggle').getAttribute('aria-expanded'),'true');
  assert.equal(s.doc.querySelector('.kidia-menu-details').hidden,false);
  assert.equal(s.doc.querySelector('.kidia-branch-hidden'),null);
  assert.equal(s.doc.querySelector('input').value,'My pending title');
  s.send({target:'category',item:'view_all'});
  assert.equal(s.doc.querySelector('details').open,true);
  assert.equal(s.scrolls.at(-1).classList.contains('kidia-category-view-all'),true);
  s.send({target:'category'});
  assert.equal(s.scrolls.at(-1).classList.contains('mobishop-category-general'),true);
  assert.equal(s.counts().changes,0); s.dom.window.close();
});
test('legacy nested category lists reveal their own ancestors, malformed items are ignored',()=>{
  const s=setup('category','<section class="mobishop-page-card" data-element="category"><div class="mobishop-page-card__body" hidden><div class="mobishop-category-row" data-term-id="1"><div class="mobishop-category-card"><button class="mobishop-category-expand" aria-expanded="false"></button></div><div class="mobishop-category-children" hidden><div class="mobishop-category-row" data-term-id="2"><div class="mobishop-category-card"></div></div></div></div></div></section>');
  for (const item of ['0','123]','12345678901234567',24]) s.send({target:'category',item});
  assert.equal(s.scrolls.length,0);
  s.send({target:'category',item:'2'});
  assert.equal(s.scrolls.at(-1).parentElement.dataset.termId,'2');
  assert.equal(s.doc.querySelector('button').getAttribute('aria-expanded'),'true');
  assert.equal(s.doc.querySelector('.mobishop-category-children').hidden,false);
  assert.deepEqual(s.counts(),{clicks:0,changes:0}); s.dom.window.close();
});
test('repeated home rows and account menu items reveal their corresponding controls',()=>{
  const s=setup('home','<div class="mobishop-builder-block is-collapsed"><input class="mobishop-block-id" value="links-24"><div class="mobishop-builder-block__body" hidden><section class="mobishop-repeatable-item">One</section><section class="mobishop-repeatable-item">Two</section></div></div>');
  s.send({target:'links-24',item:'row_1'});
  assert.equal(s.scrolls.at(-1).textContent,'Two');
  s.editor.dataset.screen='account-builder';
  s.doc.body.innerHTML='<div class="mobishop-page-card" data-element="account_menu"><div class="mobishop-page-card__body" hidden><div class="mobishop-page-field"><input type="checkbox" name="layout[elements][1][settings][show_orders]"></div></div></div>';
  s.send({page:'account',target:'account_menu',item:'orders'});
  assert.equal(s.scrolls.at(-1).classList.contains('mobishop-page-field'),true);
  assert.equal(s.doc.querySelector('input').checked,false);
  assert.deepEqual(s.counts(),{clicks:0,changes:0}); s.dom.window.close();
});
test('nested appearance panels expand on their owner page without changing controls',()=>{
  const s=setup('checkout','<details data-wm-controls-group="cart"><label><input data-wm-ui-control="cart_layout" value="compact"></label></details>');
  s.send({target:'controls:auth'}); s.send({target:'controls:cart',item:'23'});
  assert.equal(s.scrolls.length,0);
  s.send({target:'controls:cart',item:'cart_layout'});
  assert.equal(s.doc.querySelector('details').open,true);
  assert.equal(s.scrolls.at(-1).tagName,'LABEL');
  assert.equal(s.doc.querySelector('input').value,'compact');
  assert.deepEqual(s.counts(),{clicks:0,changes:0}); s.dom.window.close();
});
