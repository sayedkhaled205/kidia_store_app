'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs');
const {JSDOM}=require('jsdom');
const source=fs.readFileSync(require('node:path').join(__dirname,'page-controls.js'),'utf8');
const schema=JSON.parse(fs.readFileSync(require('node:path').join(__dirname,'schema.json'),'utf8'));
const {draftKey, pageKeys, inputValue}=require('./page-controls.js');
async function fixture(store, draft, screen='account-builder', initialValues={}) {
  const dom=new JSDOM('<main class="kidia-central-stage"><iframe data-screen="'+screen+'"></iframe></main>',{url:'https://builder.example/index.html?store='+store,runScripts:'outside-only'});
  const w=dom.window, frame=w.document.querySelector('iframe'), doc=frame.contentDocument;
  const home=screen==='home-builder';
  doc.body.innerHTML=home
    ? '<form id="mobishop-home-builder-form"><section data-chrome-part="header"><div class="mobishop-page-card__body"></div></section></form>'
    : '<form class="mobishop-page-editor"><div class="mobishop-page-settings-card"></div><div class="mobishop-checkout-design-panel"></div><section data-element="logout_button"><div class="mobishop-page-card__body"></div></section></form>';
  if(draft) w.sessionStorage.setItem(draftKey(store,screen),JSON.stringify(draft));
  let values={...initialValues},writes=0,refreshes=0;
  w.fetch=async (url,options={})=>{
    if(url.includes('/context')) return {ok:true,headers:{get:()=> 'application/json'},json:async()=>({store,csrf_token:'local-fixture'})};
    if(options.body) {writes++;values=JSON.parse(options.body).controls;}
    return {ok:true,headers:{get:()=> 'application/json'},json:async()=>({schema,values,controls_digest:'fixture'})};
  };
  w.addEventListener('mobishop:page-controls-preview',()=>refreshes++);
  w.eval(source);
  for(let i=0;i<10 && !doc.querySelector('[data-wm-ui-control]');i++) await new Promise(resolve=>setImmediate(resolve));
  const input=key=>doc.querySelector('[data-wm-ui-control="'+key+'"]');
  assert.ok(input({'home-builder':'cart_pulse_enabled','checkout-builder':'cart_layout','catalog-builder':'filters_side_padding','product-builder':'quickadd_button_height'}[screen]||'auth_title_en'));
  const packet={page:'account',layouts:{home:{page:'home',settings:{existing:true}},account:{page:'account'}}};
  return {w,dom,frame,input,packet,writes:()=>writes,refreshes:()=>refreshes,values:()=>values};
}
function nonDefaultValue(key, spec) {
  switch (spec.type) {
    case 'boolean': return !spec.default;
    case 'number': return spec.min === spec.default ? spec.max : spec.min;
    case 'color': return spec.default === '#903DB7' ? '#2E7DB9' : '#903DB7';
    case 'choice': return Object.keys(spec.options).find(value => value !== spec.default);
    case 'text':
      if (key === 'support_contact_email') return 'customer@example.test';
      if (key === 'support_whatsapp') return '+201000000000';
      return key.endsWith('_ar') ? 'اختبار' : 'Control';
    default: assert.fail('No test value for ' + key);
  }
}

function edit(f, values) {
  for (const [key, value] of Object.entries(values)) {
    const input = f.input(key);
    if (input.type === 'checkbox') input.checked = value;
    else input.value = value ?? '';
    input.dispatchEvent(new f.w.Event('input', {bubbles: true}));
  }
}

async function pendingEdit(screen, submitted, newer, duringWrite) {
  const f = await fixture('editing', null, screen);
  try {
    const api = f.w.MobiShopPageControls, fetch = f.w.fetch;
    let edited = false;
    f.w.fetch = async (url, options) => {
      if (!!options.body === duringWrite) {
        edited = true;
        edit(f, newer);
      }
      return fetch(url, options);
    };
    edit(f, submitted);
    await api.save(f.frame);
    f.w.fetch = fetch;
    assert.ok(edited);
    assert.deepEqual(f.values(), submitted);
    assert.equal((await api.inspect(f.frame)).dirty, true, 'Publish must notice newer edits');
    const storageKey = draftKey('editing', screen);
    const draft = JSON.parse(f.w.sessionStorage.getItem(storageKey));
    const preview = api.decoratePreview(f.packet).layouts.home.settings.ui_controls_v1;
    for (const [key, value] of Object.entries(newer)) {
      assert.equal(inputValue(f.input(key), schema[key]), value, key + ' retained');
      assert.equal(preview[key], value, key + ' retained in preview');
      assert.equal(draft.changed[key], value, key + ' retained in draft');
      assert.equal(draft.baseline[key], submitted[key] ?? schema[key].default, key + ' updated baseline');
    }
    await api.save(f.frame);
    assert.deepEqual(f.values(), {...submitted, ...newer});
    assert.equal(f.writes(), 2);
    assert.equal(f.w.sessionStorage.getItem(storageKey), null);
    assert.equal((await api.inspect(f.frame)).dirty, false);
  } finally {
    f.dom.window.close();
  }
}

async function conflictsAndRetry() {
  const key = 'auth_title_en', screen = 'account-builder', storageKey = draftKey('retry', screen);
  const stale = await fixture('retry', {baseline: {[key]: 'old'}, changed: {[key]: 'draft'}},
                              screen, {[key]: 'saved in another tab'});
  try {
    const api = stale.w.MobiShopPageControls;
    await assert.rejects(api.save(stale.frame), /جلسة أخرى/);
    assert.equal(stale.writes(), 0);
    assert.equal(stale.input(key).value, 'draft');
    assert.ok(stale.w.sessionStorage.getItem(storageKey));
    stale.input(key).form.reset();
    await new Promise(resolve => stale.w.setTimeout(resolve, 0));
    assert.equal(stale.input(key).value, 'saved in another tab');
    assert.equal(stale.w.sessionStorage.getItem(storageKey), null);
    assert.equal((await api.inspect(stale.frame)).dirty, false);
  } finally {
    stale.dom.window.close();
  }
  const retry = await fixture('retry');
  try {
    const api = retry.w.MobiShopPageControls, fetch = retry.w.fetch;
    edit(retry, {[key]: 'retained'});
    retry.w.fetch = async (url, options) => {
      if (options.body) throw new Error('simulated disconnect');
      return fetch(url, options);
    };
    await assert.rejects(api.save(retry.frame), /simulated disconnect/);
    assert.equal(retry.writes(), 0);
    assert.equal(JSON.parse(retry.w.sessionStorage.getItem(storageKey)).changed[key], 'retained');
    assert.equal((await api.inspect(retry.frame)).dirty, true);
    retry.w.fetch = fetch;
    await api.save(retry.frame);
    assert.equal(retry.values()[key], 'retained');
    assert.equal(retry.writes(), 1);
    assert.equal(retry.w.sessionStorage.getItem(storageKey), null);
  } finally {
    retry.dom.window.close();
  }
}

async function roundTripPage(page) {
  const screen = page + '-builder';
  const store = 'roundtrip';
  const keys = pageKeys(screen, schema);
  const opened = [];
  async function open(draft, saved) {
    const f = await fixture(store, draft, screen, saved);
    opened.push(f);
    return f;
  }
  try {
    const first = await open();
    const fields = first.frame.contentDocument.querySelectorAll('[data-wm-ui-control]');
    assert.deepEqual(Array.from(fields, field => field.dataset.wmUiControl).sort(), [...keys].sort(), screen);
    const expected = {};
    for (const key of keys) {
      const input = first.input(key), spec = schema[key];
      assert.equal(inputValue(input, spec), spec.default, key + ' default');
      const value = nonDefaultValue(key, spec);
      assert.notEqual(value, spec.default, key + ' must exercise a change');
      const before = first.refreshes();
      edit(first, {[key]: value});
      assert.ok(input.checkValidity(), key + ' valid input');
      assert.ok(first.refreshes() > before, key + ' refresh');
      const packet = first.w.MobiShopPageControls.decoratePreview({...first.packet, page});
      assert.equal(packet.layouts.home.settings.ui_controls_v1[key], value, key + ' preview');
      assert.equal(first.writes(), 0, key + ' must not autosave');
      expected[key] = value;
    }
    const storageKey = draftKey(store, screen);
    const draft = JSON.parse(first.w.sessionStorage.getItem(storageKey));
    assert.deepEqual(draft.changed, expected, screen + ' stored draft');
    const restored = await open(draft);
    await restored.w.MobiShopPageControls.save(restored.frame);
    assert.equal(restored.writes(), 1, screen + ' save count');
    assert.deepEqual(restored.values(), expected, screen + ' saved values');
    assert.equal(restored.w.sessionStorage.getItem(storageKey), null);
    const reloaded = await open(null, restored.values());
    for (const key of keys) {
      assert.equal(inputValue(reloaded.input(key), schema[key]), expected[key], key + ' reloaded');
    }
    await reloaded.w.MobiShopPageControls.save(reloaded.frame);
    assert.equal(reloaded.writes(), 0, screen + ' no changes');
    return keys;
  } finally {
    for (const f of opened) f.dom.window.close();
  }
}

(async()=>{
  const exercised = [];
  for (const page of ['account', 'home', 'catalog', 'checkout', 'product']) {
    exercised.push(...await roundTripPage(page));
  }
  assert.deepEqual(exercised.sort(), Object.keys(schema).filter(key => key !== 'privacy_policy_url').sort());
  console.log('PASS ' + exercised.length + ' controls from input through preview, draft, save and reload');
  await pendingEdit('account-builder', {auth_title_en: 'submitted', support_whatsapp_enabled: false},
    {auth_title_en: 'newer', support_whatsapp_enabled: true, auth_background: '#256B73'}, true);
  await pendingEdit('checkout-builder', {cart_layout: 'classic', cart_item_image_radius: 6},
    {cart_layout: 'compact', cart_item_image_radius: null}, false);
  await conflictsAndRetry();
  console.log('PASS edits during save, stale draft reset, failed save and retry');
  const f=await fixture('alpha');
  assert.ok(f.refreshes()>0,'Async initial load refreshes preview');
  await f.w.MobiShopPageControls.save(f.frame);
  assert.equal(f.writes(),0,'Untouched colors must not count as edits');
  f.input('auth_title_en').value='Draft title';
  f.input('auth_title_en').dispatchEvent(new f.w.Event('input',{bubbles:true}));
  const key=draftKey('alpha','account-builder');
  const draft=JSON.parse(f.w.sessionStorage.getItem(key));
  assert.deepEqual(draft.changed,{auth_title_en:'Draft title'});
  const packet=f.w.MobiShopPageControls.decoratePreview(f.packet);
  assert.equal(packet.layouts.home.settings.ui_controls_v1.auth_title_en,'Draft title');
  assert.equal(packet.layouts.home.settings.existing,true);
  assert.equal(f.writes(),0,'Preview must not save merchant settings');
  const restored=await fixture('alpha',draft);
  assert.equal(restored.input('auth_title_en').value,'Draft title');
  await restored.w.MobiShopPageControls.save(restored.frame);
  assert.equal(restored.writes(),1);
  assert.equal(restored.values().auth_title_en,'Draft title');
  assert.equal(restored.w.sessionStorage.getItem(key),null);
  const other=await fixture('beta');
  assert.equal(other.input('auth_title_en').value,'');
  const cart=await fixture('alpha',null,'checkout-builder');
  const mobile=cart.w.document.createElement('iframe'); mobile.id='kidia-shared-flutter'; cart.w.document.body.append(mobile);
  const navigations=[]; mobile.contentWindow.postMessage=(message,origin)=>navigations.push([JSON.parse(message),origin]);
  for(const page of ['cart','checkout']) cart.frame.contentDocument.querySelector('[data-wm-preview-page="'+page+'"]').click();
  assert.deepEqual(navigations, [
    [{type:'mobishop-preview-navigate',page:'cart'},'https://builder.example'],
    [{type:'mobishop-preview-navigate',page:'checkout'},'https://builder.example'],
  ]);
  assert.equal(cart.writes(),0,'Selecting cart preview must not save or publish');
  assert.equal(cart.input('cart_layout').tagName,'SELECT');
  assert.equal(cart.input('cart_layout').value,'theme');
  assert.equal(cart.input('cart_item_image_radius').value,'');
  assert.equal(cart.input('checkout_address_radius').value,'');
  assert.equal(f.input('orders_detail_image_size').value,'');
  assert.equal(f.input('auth_identifier_hint_en').value,'');
  await cart.w.MobiShopPageControls.save(cart.frame);
  assert.equal(cart.writes(),0,'Inherited sizes must not become edits');
  cart.input('cart_item_image_radius').value='0';
  cart.input('checkout_address_radius').value='0';
  cart.input('checkout_button_height').value='60';
  cart.input('cart_layout').value='compact';
  cart.input('cart_layout').dispatchEvent(new cart.w.Event('change',{bubbles:true}));
  const cartDraft=JSON.parse(cart.w.sessionStorage.getItem(draftKey('alpha','checkout-builder')));
  const cartRestored=await fixture('alpha',cartDraft,'checkout-builder');
  assert.equal(cartRestored.input('cart_item_image_radius').value,'0');
  assert.equal(cartRestored.input('cart_layout').value,'compact');
  await cartRestored.w.MobiShopPageControls.save(cartRestored.frame);
  assert.equal(cartRestored.values().cart_item_image_radius,0);
  assert.equal(cartRestored.values().cart_layout,'compact');
  assert.equal(cartRestored.values().checkout_address_radius,0);
  assert.equal(cartRestored.values().checkout_button_height,60);
  cartRestored.input('cart_layout').value='classic';
  cartRestored.frame.contentDocument.querySelector('form').reset();
  assert.equal(cartRestored.input('cart_layout').value,'compact','Reset restores the saved choice');
  cartRestored.input('cart_item_image_radius').value='';
  await cartRestored.w.MobiShopPageControls.save(cartRestored.frame);
  assert.equal(cartRestored.values().cart_item_image_radius,null,'Clear restores inheritance, not zero');
  assert.equal(cartRestored.input('cart_item_image_radius').value,'');
  for(const [screen,key,value] of [['catalog-builder','filters_side_padding','24'],['product-builder','quickadd_button_height','60'],['checkout-builder','receipt_section_radius','0']]) {
    const extra=await fixture('alpha',null,screen);
    await extra.w.MobiShopPageControls.save(extra.frame);assert.equal(extra.writes(),0);
    extra.input(key).value=value;extra.input(key).dispatchEvent(new extra.w.Event('input',{bubbles:true}));
    assert.equal(extra.w.MobiShopPageControls.decoratePreview(extra.packet).layouts.home.settings.ui_controls_v1[key],Number(value));
    assert.equal(extra.writes(),0,'New control preview must not publish/save');
    await extra.w.MobiShopPageControls.save(extra.frame);assert.equal(extra.values()[key],Number(value));
    extra.input(key).value='';await extra.w.MobiShopPageControls.save(extra.frame);assert.equal(extra.values()[key],null);
    extra.dom.window.close();
  }
  const pulse=await fixture('alpha',null,'home-builder');
  const keys=['cart_pulse_enabled','cart_pulse_scale','cart_pulse_duration'];
  const [enabled, scale, duration]=keys.map(pulse.input);
  const pulseDoc=pulse.frame.contentDocument;
  const card=pulseDoc.querySelector('[data-wm-controls-group="pulse"]');
  const heading=card.querySelector(':scope > summary');
  const chevron=heading.querySelector(':scope > .wm-page-controls-chevron');
  assert.ok(chevron?.matches('span[aria-hidden="true"]'));
  assert.equal(heading.textContent,'حركة عدّاد السلة');
  assert.equal(heading.querySelector('button, .mobishop-page-expand, [tabindex]'),null);
  assert.equal(card.open,false);
  heading.click();
  assert.equal(card.open,true,'The native summary opens the card');
  chevron.click();
  assert.equal(card.open,false,'Clicking the ornament still uses the native summary');
  assert.equal(pulse.writes(),0,'Expanding the card does not save preferences');
  const row=card.querySelector(':scope > .wm-page-controls-grid');
  assert.deepEqual(Array.from(row.querySelectorAll('[data-wm-ui-control]'),input=>input.dataset.wmUiControl),keys);
  assert.equal(row.children.length,3);
  assert.equal(enabled.type,'checkbox');
  assert.equal(enabled.getAttribute('role'),'switch');
  assert.ok(enabled.parentElement.matches('.mobishop-page-master-toggle'));
  assert.ok(enabled.nextElementSibling.matches('.mobishop-toggle-state[aria-hidden="true"]'));
  assert.equal(enabled.labels[0].textContent,schema.cart_pulse_enabled.label);
  for(const [input,key] of [[scale,keys[1]],[duration,keys[2]]]) {
    assert.equal(input.type,'number');
    assert.deepEqual([input.min,input.max,input.step,input.valueAsNumber,input.required],
      [String(schema[key].min),String(schema[key].max),String(schema[key].step),schema[key].default,true]);
  }
  const style=pulseDoc.getElementById('wm-page-controls-style').textContent;
  assert.match(style,/repeat\(auto-fit,minmax\(min\(100%,160px\),1fr\)\)/);
  assert.match(style,/\[data-wm-controls-group="pulse"\]\{direction:inherit\}/);
  assert.equal(enabled.checked,schema.cart_pulse_enabled.default);
  await pulse.w.MobiShopPageControls.save(pulse.frame);
  assert.equal(pulse.writes(),0,'Rearranging the controls must not save defaults');
  enabled.click();
  scale.value='1.50';
  duration.value='600';
  duration.dispatchEvent(new pulse.w.Event('input',{bubbles:true}));
  const edited={cart_pulse_enabled:false,cart_pulse_scale:1.5,cart_pulse_duration:600};
  const pulseKey=draftKey('alpha','home-builder');
  const pulseDraft=JSON.parse(pulse.w.sessionStorage.getItem(pulseKey));
  assert.deepEqual(pulseDraft.changed,edited);
  const preview=pulse.w.MobiShopPageControls.decoratePreview(pulse.packet).layouts.home.settings.ui_controls_v1;
  for(const key of keys) assert.equal(preview[key],edited[key]);
  assert.equal(pulse.writes(),0,'Cart pulse preview changes do not save');
  const pulseRestored=await fixture('alpha',pulseDraft,'home-builder');
  await pulseRestored.w.MobiShopPageControls.save(pulseRestored.frame);
  assert.equal(pulseRestored.writes(),1);
  assert.deepEqual(pulseRestored.values(),edited);
  const pulseReloaded=await fixture('alpha',null,'home-builder',pulseRestored.values());
  assert.equal(pulseReloaded.input(keys[0]).checked,false);
  assert.equal(pulseReloaded.input(keys[1]).valueAsNumber,1.5);
  assert.equal(pulseReloaded.input(keys[2]).valueAsNumber,600);
  await pulseReloaded.w.MobiShopPageControls.save(pulseReloaded.frame);
  assert.equal(pulseReloaded.writes(),0,'Reloaded settings stay unchanged');
  for(const x of [f,restored,other,cart,cartRestored,pulse,pulseRestored,pulseReloaded]) x.dom.window.close();
  console.log('PASS live controls load, preview without writes, draft recovery, save cleanup, color normalization and merchant isolation');
})().catch(error=>{console.error(error);process.exitCode=1;});
