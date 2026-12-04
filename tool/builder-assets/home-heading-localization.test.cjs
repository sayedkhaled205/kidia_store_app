const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {JSDOM} = require('jsdom');
const source = fs.readFileSync(path.join(__dirname, 'home-heading-localization.js'), 'utf8');
const fixture = require('./home-heading-localization.fixture.json');
const editorPath = path.resolve(__dirname,'../../mobishop/admin/assets/home-builder.js');
// The central frame is deployed separately; only its relevant public functions
// are checked in as a fixture. Exercise the repository's current Home editor.
const editorSource = fs.existsSync(editorPath) ? fs.readFileSync(editorPath,'utf8') : Object.values(fixture.editorFunctions).join('\n');

function declaration(text, ast, name) {
  const pattern = new RegExp('^([ \\t]*)(?:async )?function ' + name + '\\(', 'gm');
  const found = Array.from(text.matchAll(pattern)).at(-1);
  assert.ok(found, 'Source function exists: ' + name);
  const closing = '\n' + found[1] + '}';
  const end = text.indexOf(closing, found.index + found[0].length);
  assert.ok(end > found.index, 'Source function closes: ' + name);
  return text.slice(found.index, end + closing.length);
}
function block(index, subtitle = true) {
  const prefix = `blocks[${index}]`;
  return `<section class="mobishop-builder-block" data-type="quick_links">
    <input class="mobishop-block-id" name="${prefix}[id]" value="block${index}">
    <input class="mobishop-block-library-id" name="${prefix}[library_id]" value="block${index}">
    <input class="mobishop-block-type" name="${prefix}[type]" value="quick_links">
    <input class="mobishop-block-name-input" name="${prefix}[name]" value="Quick links">
    <input class="mobishop-block-status" name="${prefix}[status]" value="published">
    <input type="checkbox" name="${prefix}[enabled]" value="1" checked>
    <div class="mobishop-builder-field"><label>Heading<input name="${prefix}[settings][title]" value="Original heading"></label></div>
    ${subtitle ? `<div class="mobishop-builder-field"><label>Subtitle<textarea name="${prefix}[settings][subtitle]">Original subtitle</textarea></label></div>` : ''}
    <div class="mobishop-builder-field"><input name="${prefix}[settings][items][0][title]" value="Unchanged item"><input name="${prefix}[settings][show_labels]" value="0"></div>
    </section>`;
}
function setup(html = block(0)) {
  const dom = new JSDOM('<form><div id="mobishop-home-builder">' + html + '</div></form>', {url:'https://builder.example/', runScripts:'outside-only'});
  const w = dom.window, root = w.document.querySelector('form');
  // jsdom's selector engine misreads '[' inside a quoted prefix value. Browsers
  // match it literally; preserve that behavior while exercising the real reindexer.
  const query = w.Element.prototype.querySelectorAll;
  w.Element.prototype.querySelectorAll = function (selector) {
    if (selector === '[name^="blocks["]') return Array.from(query.call(this,'[name]')).filter(node => node.name.startsWith('blocks['));
    return query.call(this,selector);
  };
  w.TextEncoder = TextEncoder; w.TextDecoder = TextDecoder;
  w.eval(source);
  w.eval(fixture.actionValueRequired);
  w.eval(fixture.applicationSave);
  w.eval(fixture.homePreviewContract);
  w.KidiaProductOutline = {savedEntries: entries => entries, prepare: () => {}};
  const functions = ['toArray', 'getBlocks', 'settingPath', 'assignSetting', 'serializeBlocks', 'updateIndexes', 'reindexHeroItems', 'reindexRepeatableItems'].map(name => declaration(editorSource, null, name));
  w.eval(`window.realEditor = (() => {const builder = document.getElementById('mobishop-home-builder'); ${functions.join('\n')}; return {serializeBlocks, updateIndexes};})();`);
  w.MobiShopSerializeHomeBlocks = () => w.realEditor.serializeBlocks();
  const frameFunctions = ['serialize', 'scalarBooleanCheckboxes', 'setHydratedFieldValue', 'homePreviewLayout'].map(name => fixture.frameFunctions[name]);
  w.eval(`window.realFrame = (() => {const root = document.querySelector('form'); const screen = 'home-builder'; const lastHydration = {store:{name:'Shop'}}; ${frameFunctions.join('\n')}; return {serialize,setHydratedFieldValue,homePreviewLayout};})();`);
  w.KidiaHomeHeadings.mount(root);
  return {dom, w, root, api:w.KidiaHomeHeadings};
}
const field = (s, name, index = 0) => s.root.querySelector(`[name="blocks[${index}][settings][${name}]"]`);
const plain = value => JSON.parse(JSON.stringify(value));

test('controls install once only for existing direct headings; nested item titles and other pages stay unchanged', () => {
  const s = setup(block(0, false) + '<input name="layout[elements][1][settings][title]" value="Other page">');
  s.api.prepare(s.root); s.api.refresh(s.root);
  assert.equal(s.root.querySelectorAll('.kidia-home-heading-translation').length, 2);
  assert.equal(field(s, 'subtitle_ar'), null);
  assert.equal(field(s, 'title_ar').dir, 'rtl');
  assert.equal(field(s, 'title_en').dir, 'ltr');
  assert.equal(field(s, 'title_en').maxLength, 2000);
  assert.equal(s.root.querySelector('[name$="[items][0][title_ar]"]'), null);
  assert.equal(s.root.querySelector('[name="layout[elements][1][settings][title_ar]"]'), null);
  assert.equal(field(s, 'title').value, 'Original heading');
  assert.equal(field(s, 'title').type, 'hidden');
  assert.equal(field(s, 'title').closest('.mobishop-builder-field').hidden, true);
  assert.equal(field(s, 'title_ar').value, '');
  assert.equal(field(s, 'title_en').value, 'Original heading');
  assert.deepEqual(Array.from(s.root.querySelectorAll('.kidia-home-heading-translation label'), label => label.textContent.trim()), ['Title — Arabic', 'Title — English']);
  assert.equal(field(s, 'show_labels').value, '0');
  s.dom.window.close();
});

test('existing server-rendered translation values are retained without duplicate controls', () => {
  const html = block(0).replace('</section>', '<div class="mobishop-builder-field"><input name="blocks[0][settings][title_en]" value="Saved English"></div></section>');
  const s = setup(html);
  s.api.refresh(s.root);
  assert.equal(field(s, 'title_en').value, 'Saved English');
  assert.equal(s.root.querySelectorAll('[name="blocks[0][settings][title_en]"]').length, 1);
  s.dom.window.close();
});

test('added blocks and native reorder retain correctly indexed translation inputs', async () => {
  const s = setup();
  const list = s.root.querySelector('#mobishop-home-builder');
  list.insertAdjacentHTML('beforeend', block(1));
  await new Promise(resolve => s.w.setTimeout(resolve, 0));
  assert.ok(field(s, 'title_en', 1));
  field(s, 'title_en', 0).value = 'First';
  field(s, 'title_en', 1).value = 'Second';
  list.prepend(list.lastElementChild);
  s.w.realEditor.updateIndexes();
  s.api.refresh(s.root);
  assert.equal(field(s, 'title_en', 0).value, 'Second');
  assert.equal(field(s, 'title_en', 1).value, 'First');
  assert.equal(s.root.querySelectorAll('.kidia-home-heading-translation').length, 8);
  s.dom.window.close();
});

test('real Home serializer, encoded central save and save-receipt hydration round-trip both languages', () => {
  const s = setup();
  const translations = {title_ar:'تسوق حسب القسم', title_en:'Shop by category', subtitle_ar:'اكتشف الجديد', subtitle_en:'Discover new arrivals'};
  for (const [key,value] of Object.entries(translations)) field(s,key).value = value;
  const saved = {entries:s.w.realFrame.serialize(s.root)};
  assert.deepEqual(Array.from(saved.entries, pair => pair[0]), ['blocks_payload_encoding', 'blocks_payload']);
  const blocks = s.w.KidiaApplicationSave.homeBlocks(saved);
  for (const [key,value] of Object.entries(translations)) assert.equal(blocks[0].settings[key], value);
  assert.equal(blocks[0].settings.title, 'Original heading');
  assert.equal(blocks[0].settings.show_labels, '0');
  assert.equal(blocks[0].settings.items[0].title, 'Unchanged item');
  for (const key of Object.keys(translations)) field(s,key).value = '';
  s.w.KidiaApplicationSave.applyHome(s.root, saved, s.w.realFrame.setHydratedFieldValue);
  for (const [key,value] of Object.entries(translations)) assert.equal(field(s,key).value, value);
  assert.deepEqual(plain(s.w.realFrame.serialize(s.root)), plain(saved.entries));
  const native = s.w.realFrame.homePreviewLayout({}, [], [], blocks);
  assert.equal(native.blocks[0].data.title_en, translations.title_en);
  assert.equal(native.blocks[0].data.title_ar, translations.title_ar);
  s.dom.window.close();
});

test('generated initial hydration installs fields before restoring saved blocks from their templates', async () => {
  const s = setup(`<script type="text/html" id="tmpl-mobishop-block-quick_links">${block(987654321)}</script>`);
  const savedBlocks = [{id:'saved_block',library_id:'saved_block',type:'quick_links',enabled:true,status:'published',name:'Heading',settings:{title:'Original',title_ar:'عنوان محفوظ',title_en:'Saved heading',subtitle_ar:'وصف',subtitle_en:'Description'}}];
  const encoded = Buffer.from(JSON.stringify(savedBlocks)).toString('base64');
  const hydrate = fixture.frameFunctions.hydrate;
  const values = fixture.frameFunctions.valuesByName;
  s.w.eval(`window.initialHydrate = (() => {const root=document.querySelector('form'),screen='home-builder';const setHydratedFieldValue=realFrame.setHydratedFieldValue;function updateDestinationWarnings(){} ${values}\n${hydrate};return hydrate;})();`);
  await s.w.initialHydrate({store:{},settings:{entries:[['blocks_payload_encoding','base64'],['blocks_payload',encoded]]}});
  assert.equal(field(s,'title_ar').value,'عنوان محفوظ');
  assert.equal(field(s,'title_en').value,'Saved heading');
  assert.equal(field(s,'subtitle_en').value,'Description');
  assert.equal(field(s,'title').value,'Original');
  const saved=s.w.KidiaApplicationSave.homeBlocks({entries:s.w.realFrame.serialize(s.root)});
  assert.equal(saved[0].settings.title_ar,'عنوان محفوظ');
  s.dom.window.close();
});

test('preview switches Arabic and English from actual runtime reports without mutating persisted fallback', () => {
  const s = setup();
  field(s,'title_ar').value = 'تسوق حسب القسم'; field(s,'title_en').value = 'Shop by category';
  field(s,'subtitle_ar').value = '   '; field(s,'subtitle_en').value = 'New arrivals';
  const home = s.w.realFrame.homePreviewLayout({}, [], [], s.w.realEditor.serializeBlocks());
  const packet = {identity:{language:'en'}, home, category:{image_url:'https://shop/new.webp'}};
  const original = JSON.stringify(packet), state = s.api.previewState();
  let shown = state.project(packet);
  assert.equal(shown.home.locale, 'en'); assert.equal(shown.home.blocks[0].data.title, 'Shop by category');
  assert.equal(shown.home.blocks[0].data.subtitle, 'New arrivals');
  assert.equal(state.receive({type:'mobishop-preview-locale',locale:'ar'}), true);
  shown = state.project(packet);
  assert.equal(shown.home.locale, 'ar'); assert.equal(shown.home.blocks[0].data.title, 'تسوق حسب القسم');
  assert.equal(shown.home.blocks[0].data.subtitle, 'Original subtitle');
  assert.equal(shown.category, packet.category);
  assert.equal(state.receive({type:'mobishop-preview-locale',locale:'ar'}), false);
  assert.equal(state.receive({type:'mobishop-preview-locale',locale:'garbage'}), false);
  assert.equal(state.receive({type:'untrusted-type',locale:'en'}), false);
  assert.equal(state.receive({type:'mobishop-preview-locale',locale:'en'}), true);
  assert.equal(state.project(packet).home.blocks[0].data.title, 'Shop by category');
  assert.equal(JSON.stringify(packet), original);
  assert.equal(field(s,'title').value, 'Original heading');
  s.dom.window.close();
});

test('identity and device locale projection follows native supported-language fallback', () => {
  const s = setup();
  assert.equal(s.api.resolveLocale({identity:{language:'ar_EG'}},'', 'en-US'), 'ar');
  assert.equal(s.api.resolveLocale({identity:{language:'en-GB'}},'', 'ar-EG'), 'en');
  assert.equal(s.api.resolveLocale({identity:{language:'fr'}},'', 'ar-EG'), 'en');
  assert.equal(s.api.resolveLocale({identity:{language:''}},'', 'ar-EG'), 'ar');
  assert.equal(s.api.resolveLocale({},'', 'de-DE'), 'en');
  assert.equal(s.api.resolveLocale({identity:{language:'ar'}},'en', 'ar'), 'en');
  s.dom.window.close();
});

test('captured central and standalone send functions project only outgoing Home snapshots', () => {
  const s = setup();
  field(s,'title_ar').value='عنوان'; field(s,'title_en').value='Heading';
  const raw = {page:'home',layout:{page:'home'},home:s.w.realFrame.homePreviewLayout({},[],[],s.w.realEditor.serializeBlocks())};
  const initial=JSON.stringify(raw);
  const send = fixture.centralFunctions.sendMobilePreview;
  const handle = fixture.centralFunctions.handleMobileMessage;
  s.w.__raw=raw;
  s.w.eval(`window.integration = (() => {
    const frame={dataset:{screen:'home-builder'}},pages=['home-builder'],previewPages={home:window.__raw},applicationPreviewIdentity={language:'en'};
    const sent=[],mobileFrame={dataset:{},contentWindow:{postMessage:message=>sent.push(JSON.parse(message))}},mobileReady=true;
    let inspectorNavigation=null,mobileEditor='home-builder';const homeHeadingPreview=KidiaHomeHeadings.previewState();
    function positionMobile(){}
    ${send}\n${handle}
    return {sendMobilePreview,handleMobileMessage,sent};
  })();`);
  s.w.integration.sendMobilePreview();
  assert.equal(s.w.integration.sent.at(-1).home.blocks[0].data.title,'Heading');
  s.w.integration.handleMobileMessage({type:'mobishop-preview-locale',locale:'ar'});
  assert.equal(s.w.integration.sent.at(-1).home.blocks[0].data.title,'عنوان');
  assert.equal(JSON.stringify(raw),initial);
  const standaloneSend = fixture.frameFunctions.sendFlutterPreview;
  s.w.eval(`window.standalone = (() => {const sent=[],flutterReady=true,flutterFrame={dataset:{},contentWindow:{postMessage:message=>sent.push(JSON.parse(message))}},lastHydration={identity:{language:'ar'}};const homeHeadingPreview=KidiaHomeHeadings.previewState();function completeFlutterPayload(current){return {...current,layouts:{home:current.layout}};} ${standaloneSend}; return {sendFlutterPreview,sent,homeHeadingPreview};})();`);
  s.w.standalone.sendFlutterPreview(raw);
  assert.equal(s.w.standalone.sent.at(-1).home.blocks[0].data.title,'عنوان');
  s.w.standalone.homeHeadingPreview.receive({type:'mobishop-preview-locale',locale:'en'});
  s.w.standalone.sendFlutterPreview(raw);
  assert.equal(s.w.standalone.sent.at(-1).home.blocks[0].data.title,'Heading');
  assert.equal(JSON.stringify(raw),initial);
  s.dom.window.close();
});

function edit(s, key, value) {
  field(s,key).value=value;
  field(s,key).dispatchEvent(new s.w.Event('input',{bubbles:true}));
}
function installHydrate(s) {
  s.w.eval(`window.initialHydrate = (() => {const root=document.querySelector('form'),screen='home-builder';const setHydratedFieldValue=realFrame.setHydratedFieldValue;function updateDestinationWarnings(){} ${fixture.frameFunctions.valuesByName}\n${fixture.frameFunctions.hydrate};return hydrate;})();`);
  return saved => s.w.initialHydrate({store:{},settings:saved});
}
function templateSetup(type='quick_links') {
  const html=block(987654321).replaceAll('quick_links',type);
  return setup(`<script type="text/html" id="tmpl-mobishop-block-${type}">${html}</script>`);
}
function savedBlock(type, settings) {
  const blocks=[{id:'saved_block',library_id:'saved_block',type,enabled:true,status:'published',name:'Heading',settings}];
  return {entries:[['blocks_payload_encoding','base64'],['blocks_payload',Buffer.from(JSON.stringify(blocks)).toString('base64')]]};
}

test('legacy Arabic migration seeds only Arabic after authoritative hydration, never template English', async () => {
  const s=setup(`<script type="text/html" id="tmpl-mobishop-block-quick_links">${block(987654321)}</script>`);
  const hydrate=installHydrate(s);
  await hydrate(savedBlock('quick_links',{title:'تسوق حسب القسم',subtitle:'اكتشف المزيد'}));
  assert.equal(field(s,'title_ar').value,'تسوق حسب القسم');
  assert.equal(field(s,'title_en').value,'');
  assert.equal(field(s,'subtitle_ar').value,'اكتشف المزيد');
  assert.equal(field(s,'subtitle_en').value,'');
  assert.equal(field(s,'title').value,'تسوق حسب القسم');
  const count=s.root.querySelectorAll('.kidia-home-heading-translation').length;
  s.api.refresh(s.root);
  assert.equal(s.root.querySelectorAll('.kidia-home-heading-translation').length,count);
  s.dom.window.close();
});

test('existing saved empty translations retain the legacy fallback after hydration and save', async () => {
  const s=templateSetup();
  const hydrate=installHydrate(s);
  await hydrate(savedBlock('quick_links',{title:'عنوان قديم',title_ar:'',title_en:'',subtitle:'Legacy description',subtitle_ar:'',subtitle_en:''}));
  assert.equal(field(s,'title_ar').value,'');
  assert.equal(field(s,'title_en').value,'');
  assert.equal(field(s,'title').value,'عنوان قديم');
  assert.equal(field(s,'subtitle_en').value,'');
  s.api.refresh(s.root);
  const saved={entries:s.w.realFrame.serialize(s.root)};
  const restored=templateSetup();
  await installHydrate(restored)(saved);
  assert.equal(field(restored,'title').value,'عنوان قديم');
  assert.equal(field(restored,'title_ar').value,'');
  assert.equal(field(restored,'title_en').value,'');
  const packet={home:restored.w.realFrame.homePreviewLayout({},[],[],restored.w.realEditor.serializeBlocks())};
  assert.equal(restored.api.project(packet,'ar').home.blocks[0].data.title,'عنوان قديم');
  s.dom.window.close();restored.dom.window.close();
});

test('explicit user edits sync the preferred scalar and clearing both languages really erases it', async () => {
  const s=setup(block(0).replace('Original heading','عنوان قديم'));
  assert.equal(field(s,'title_ar').value,'عنوان قديم');
  edit(s,'title_en','English title');
  assert.equal(field(s,'title').value,'عنوان قديم');
  edit(s,'title_ar','عنوان جديد');
  assert.equal(field(s,'title').value,'عنوان جديد');
  edit(s,'title_ar','');
  assert.equal(field(s,'title').value,'English title');
  edit(s,'title_en','');
  assert.equal(field(s,'title').value,'');
  s.api.refresh(s.root);
  assert.equal(field(s,'title_ar').value,'');
  const saved={entries:s.w.realFrame.serialize(s.root)};
  const restored=templateSetup();
  await installHydrate(restored)(saved);
  assert.equal(field(restored,'title').value,'');
  assert.equal(field(restored,'title_ar').value,'');
  assert.equal(field(restored,'title_en').value,'');
  assert.equal(field(restored,'items][0][title').value,'Unchanged item');
  s.dom.window.close();restored.dom.window.close();
});

test('brand-new section header produces a valid scalar for either language and refuses a cleared required title', async () => {
  const header=block(0).replaceAll('quick_links','section_header').replace('Original heading','').replace('Original subtitle','');
  for(const first of ['ar','en']) {
    const s=setup(header);
    assert.equal(s.api.validate(s.root),false);
    const value=first==='ar'?'عنوان القسم':'Section heading';
    edit(s,'title_'+first,value);
    assert.equal(field(s,'title').value,value);
    assert.equal(s.api.validate(s.root),true);
    edit(s,'subtitle_'+first,first==='ar'?'وصف القسم':'Section description');
    const saved={entries:s.w.realFrame.serialize(s.root)};
    const blocks=s.w.KidiaApplicationSave.homeBlocks(saved);
    assert.equal(blocks[0].settings.title,value);
    const native=s.w.realFrame.homePreviewLayout({},[],[],blocks);
    assert.equal(native.blocks[0].type,'section_header');
    assert.equal(native.blocks[0].data.title,value);
    const restored=templateSetup('section_header');
    await installHydrate(restored)(saved);
    assert.equal(field(restored,'title').value,value);
    assert.equal(field(restored,'title_'+first).value,value);
    assert.equal(restored.api.project({home:native},first).home.blocks[0].data.title,value);
    edit(s,'title_ar','');edit(s,'title_en','');
    assert.equal(field(s,'title').value,'');
    assert.equal(s.api.validate(s.root),false);
    assert.equal(field(s,'title_ar').validationMessage,'Enter a title in Arabic or English.');
    s.dom.window.close();restored.dom.window.close();
  }
});

test('WordPress explicit presence metadata distinguishes saved clears from legacy missing translations', () => {
  const html=block(0).replace('</section>', '<div class="mobishop-builder-field"><label>Heading — English<input data-kidia-heading-saved="1" name="blocks[0][settings][title_en]" value=""></label></div></section>');
  const s=setup(html);
  assert.equal(field(s,'title').value,'Original heading');
  assert.equal(field(s,'title_en').value,'');
  assert.equal(field(s,'title_en').closest('label').textContent.trim(),'Title — English');
  assert.equal(s.root.querySelectorAll('[name="blocks[0][settings][title_en]"]').length,1);
  s.dom.window.close();
});


test('actual save receipt applies translations without converting programmatic events into fallback edits', async () => {
  const s=setup();
  const state=savedBlock('quick_links',{title:'Legacy fallback',title_ar:'عنوان',title_en:'Translated English',subtitle:'Legacy subtitle',subtitle_ar:'',subtitle_en:''});
  // A receipt must use the existing block identity for the production graph checks.
  const blocks=s.w.KidiaApplicationSave.homeBlocks(state);blocks[0].id='block0';blocks[0].library_id='block0';
  state.entries[1][1]=Buffer.from(JSON.stringify(blocks)).toString('base64');
  s.w.eval(`window.receiptApply = (() => {const root=document.querySelector('form'),screen='home-builder';let publishSavedState,latestHomeBlocks;const setHydratedFieldValue=realFrame.setHydratedFieldValue;function scheduleFlutterPreview(){};function hydrateWebsitePromotion(){};let lastHydration={};return ${fixture.saveReceiptApply};})();`);
  await s.w.receiptApply(state);
  assert.equal(field(s,'title').value,'Legacy fallback');
  assert.equal(field(s,'title_ar').value,'عنوان');
  assert.equal(field(s,'title_en').value,'Translated English');
  assert.equal(field(s,'subtitle').value,'Legacy subtitle');
  assert.equal(field(s,'subtitle_en').value,'');
  edit(s,'title_en','User edit');
  assert.equal(field(s,'title').value,'User edit');
  s.dom.window.close();
});


test('central save refuses a blank enabled section header before sending and accepts a completed one', () => {
  const s=setup(block(0).replaceAll('quick_links','section_header').replace('Original heading',''));
  const packets=[];
  const saver=s.w.KidiaApplicationSave.create({screen:'home-builder',serialize:s.w.realFrame.serialize,uuid:()=> 'request-test',lock:()=>{},post:packet=>packets.push(packet)});
  assert.equal(saver.begin(s.root),false);
  assert.equal(packets.length,0);
  const enabled=s.root.querySelector('input[name$="[enabled]"]');
  enabled.checked=false;enabled.dispatchEvent(new s.w.Event('change',{bubbles:true}));
  assert.equal(s.api.validate(s.root),true);
  enabled.checked=true;enabled.dispatchEvent(new s.w.Event('change',{bubbles:true}));
  assert.equal(s.api.validate(s.root),false);
  edit(s,'title_en','New section');
  assert.equal(saver.begin(s.root),true);
  assert.equal(packets.length,1);
  const blocks=s.w.KidiaApplicationSave.homeBlocks(packets[0].state);
  assert.equal(blocks[0].settings.title,'New section');
  s.dom.window.close();
});
