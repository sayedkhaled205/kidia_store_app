'use strict';
// node tools/builder_review/customize-audit.cjs <trusted local builder snapshot> [report.json] [--with-fixes] [--home-blocks]
// Use the installed jsdom and jquery packages. Only relative files inside the snapshot are loaded.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { JSDOM } = require('jsdom');
const jquery = require('jquery');
const base = path.resolve(process.argv[2] || '.');
const read = url => {
  const name = String(url).split('?')[0];
  assert.match(name, /^[\w.-]+(?:\/[\w.-]+)*$/);
  const file = path.resolve(base, name);
  assert.ok(file.startsWith(base + path.sep));
  return fs.readFileSync(file, 'utf8');
};
const entry = read('index.html');
const tabs = JSDOM.fragment(entry).querySelectorAll('nav.mobishop-cms-tabs a[data-screen]');
const screens = Array.from(tabs, a => a.dataset.screen);
assert.ok(screens.length && new Set(screens).size === screens.length);
const central = entry.match(/assets\/central-[\w-]+\.js/)[0];
const frame = read(central).match(/screen-frame-(?!store-data)[\w-]+\.html/)[0];
const runtime = read(frame).match(/assets\/screen-frame-runtime[\w-]+\.js/)[0];
const localFixes = process.argv.includes('--with-fixes');
let source = read(runtime);
if (localFixes) {
  const helper = file => fs.readFileSync(path.join(__dirname,file),'utf8');
  const insert = (anchor, text) => {
    assert.equal(source.split(anchor).length,2,'Review insertion point: '+anchor);
    source = source.replace(anchor,()=>text);
  };
  source = helper('../store_connect/overview.js')+'\n'+source;
  insert("if (page === 'category') {","if (page === 'category') { WooConnect.category(layout, values);");
  insert('async function hydrate(payload) {', helper('product-hydration.js')+'\nasync function hydrate(payload) {');
  insert('if (window.KidiaCategoryMenu) window.KidiaCategoryMenu.restore();',
    "if (screen === 'product-builder') restoreProductControls(root, hydratedFields);\n"+
    'if (window.KidiaCategoryMenu) window.KidiaCategoryMenu.restore();');
}
const origin = 'https://builder.example.test';
const store = {url:'https://store.example.test', name:'Fixture',
  category_items: [{id: 1, name: 'First'}, {id: 2, name: 'Second'}]};
function page(screen, html) {
  const dom = new JSDOM(html, {url: origin + '/?connected=1&screen=' + screen, runScripts:'outside-only', pretendToBeVisual:true});
  const w = dom.window;
  w.fetch = () => { throw Error('Unexpected request'); };
  w.XMLHttpRequest = class { constructor() { throw Error('Unexpected request'); } };
  const observers = [];
  w.MutationObserver = class extends w.MutationObserver {
    constructor(fn) {super(fn); observers.push(this);}
  };
  w.dispose = () => { observers.forEach(o => o.disconnect()); w.close(); };
  w.jQuery = w.$ = jquery(w);
  return w;
}

// Execute the same template preparation, editor scripts, hydration and serializers.
// Stop before the save transport is installed. jsdom never auto-loads resources.
async function editor(screen) {
  const w = page(screen, '<main id="kidia-central-screen"></main>');
  w.KidiaCatalogRefresh = {createEditorHandler: () => null};
  w.eval(read(read(frame).match(/assets\/home-preview-contract-[\w-]+\.js/)[0]));
  w.eval(read(read(frame).match(/assets\/shared-card-controls-[\w-]+\.js/)[0]));
  const start = source.indexOf('  let publishSavedState =');
  const template = source.match(/const template = fetch\((.*?), \{ credentials:/);
  const prepare = source.indexOf('root.innerHTML = normalizeReferenceHtml(html);');
  const end = source.indexOf('for (const script of editorScripts)', prepare);
  assert.ok(start > 0 && template && prepare > start && end > prepare, 'Review new runtime initialization');
  w.eval(source.slice(0, start) + '\nwindow.review = {root, serialize, buildFlutterPayload, ' +
    'template:' + template[1] + ', scripts:scripts[screen].map(scriptUrl), scriptUrl, ' +
    'load:html=>{' + source.slice(prepare, end) + '}, ' +
    'init:payload=>{lastHydration=payload;return hydrate(payload)}, ' +
    'restore:(node,grouped)=>{const values=KidiaApplicationSave.hydrationValues(node.name, grouped); if(values)setHydratedFieldValue(node,values);}, valuesByName};})();');
  const api = w.review;
  api.load(read(api.template));
  await new Promise(resolve => w.setTimeout(resolve, 0));
  for (const url of api.scripts) w.eval(read(url));
  w.document.dispatchEvent(new w.CustomEvent('mobishop:cms-page-ready'));
  if (screen === 'home-builder') w.eval(read(api.scriptUrl('home-builder.js')));
  await api.init({store, platform:'woocommerce', settings:{entries:[]}});
  await new Promise(resolve => w.setTimeout(resolve, 20));
  const form = api.root.querySelector('form');
  assert.ok(form, screen + ': missing form');
  return {w, api, form};
}

function appIcon() {
  const iconPath = read(central).match(/app-icon-[\w-]+\.html/)[0];
  const w = page('app-icon', read(iconPath));
  const messages = [];
  w.postMessage = data => messages.push(data);
  w.Image = class {
    set src(url) { this.naturalWidth = this.naturalHeight = url.includes('tiny') ? 40 : 256; this.onload(); }
  };
  const deliver = data => w.dispatchEvent(new w.MessageEvent('message', {origin, source:w, data}));
  w.eval(read(w.document.querySelector('script[src]').getAttribute('src')));
  deliver({type:'kidia:hydrate', payload:{store}});
  const save = w.document.getElementById('save');
  if (iconPath !== 'app-icon-v288.html') {
    const editButtons = w.document.querySelectorAll('.edit-image');
    assert.equal(editButtons.length, 3);
    for (const edit of editButtons) {
      const count = messages.length;
      edit.click();
      assert.equal(messages.length, count + 1);
      assert.equal(messages.at(-1).type, 'kidia:media-request');
      assert.equal(messages.at(-1).target.name, 'app_icon_url');
    }
  }
  w.document.getElementById('choose').click();
  assert.equal(messages.at(-1).type, 'kidia:media-request');
  for (const url of ['https://foreign.test/icon.png', store.url+'/tiny.png']) {
    deliver({type:'kidia:media-selected', url});
    assert.equal(save.disabled, true);
  }
  const url = store.url+'/icon.png';
  deliver({type:'kidia:media-selected', url});
  const images = w.document.querySelectorAll('.artwork img, .icon img');
  assert.equal(images.length, 3);
  assert.ok(Array.from(images).every(img => img.src === url && !img.hidden));
  save.click();
  const packet = messages.at(-1);
  assert.equal(packet.type, 'kidia:save');
  assert.equal(new Map(packet.state.entries).get('app_icon_url'), url);
  deliver({type:'kidia:save-result', request_id:packet.request_id, screen:'app-icon',
    result:{ok:true, saved:true, screen:'app-icon', state:packet.state}});
  assert.equal(messages.at(-1).type, 'kidia:save-receipt-applied');
  w.dispose();
  return {controls:[{name:'app_icon_url', type:'media', save:true, preview:true, receipt:true}]};
}

const nodes = (root, selector) => Array.from(root.querySelectorAll(selector));
const emit = (el, type) => el.dispatchEvent(new el.ownerDocument.defaultView.Event(type,{bubbles:true}));
const at = (obj, name) => name.replaceAll(']', '').split('[').reduce((value, key) => value?.[key], obj);
const toggled = n => n.type === 'checkbox' ? n.checked ? n.value : n.value === '0' ? '1' : '0' : n.value;
function change(n, index) {
  const before = toggled(n);
  if (n.type === 'checkbox') n.checked = !n.checked;
  else if (n.type === 'select-one') {
    const option = Array.from(n.options).find(o => !o.disabled && o.value && o.value !== before);
    if (!option) return false;
    n.value = option.value;
  } else if (n.type === 'number' || n.type === 'range') {
    const min = n.min === '' ? 0 : Number(n.min), step = Number(n.step) || 1;
    for(const candidate of [min+step, min, min+step*2, Number(n.max)]) {
      n.value = String(Number(candidate.toFixed(4)));
      if(n.value !== before && n.validity.valid) break;
    }
  } else if (n.name.endsWith('[limit]') && n.pattern) n.value = before === '7' ? '9' : '7';
  else if (n.type === 'url') n.value = store.url+'/media/'+index+'.png';
  else if (n.type === 'color') n.value = before === '#236a57' ? '#7a3542' : '#236a57';
  else if (n.type === 'text' || n.type === 'textarea') n.value = ('field'+index).slice(0,n.maxLength > 0 ? n.maxLength : 30);
  else return false;
  return before !== toggled(n) && n.validity.valid;
}
function inPreview(packet, name, expected) {
  // Some fields are projected to a different path or used as filters by the real runtime.
  if (name === 'category_element_enabled') return packet.layout.settings?.category_element_enabled === (expected === '1');
  if (name === 'checkout[enabled]') return !!packet.layout.checkout_fields.length === (expected === '1');
  const category = name.match(/^categories\[(\d+)\]\[(name|hidden)\]$/);
  if (category) {
    const item = packet.category_catalog.find(c => String(c.id) === category[1]);
    return category[2] === 'hidden' ? !item === (expected === '1') : item?.name === expected;
  }
  const key = name.replace(/^checkout_design$/, 'layout[checkout_design]')
    .replace(/^checkout\[fields\]/,'layout[checkout_fields]').replace(/^category_general\[/,'category[');
  const value = at(packet,key);
  return typeof value === 'boolean' ? expected === (value ? '1' : '0') : String(value) === expected;
}
function snapshot({api,form}) {
  return {saved:api.valuesByName(api.serialize(form)), preview:api.buildFlutterPayload()};
}
function checkFields(ctx, fields, records) {
  const groups = new Map();
  for (const field of fields) {
    if (!groups.has(field.name)) groups.set(field.name, []);
    groups.get(field.name).push(field);
  }
  const edits = [];
  for (const [name, inputs] of groups) {
    const n = inputs[0];
    const row = {name, type:n.type};
    if (inputs.length > 1) row.options = inputs.length;
    records.push(row);
    if (n.form !== ctx.form || n.matches(':disabled') || n.readOnly) {row.skipped = 'Not an editable form control';continue;}
    if (n.type === 'radio') {
      const next = inputs.find(x => !x.checked && !x.disabled);
      if (next) {next.checked = true; edits.push({row,n:next,inputs, expected:next.value});continue;}
    } else if (change(n,records.length)) {
      edits.push({row,n,inputs,expected:toggled(n)});continue;
    }
    row.skipped = 'No valid alternative in fixture';
  }
  if (!edits.length) return;
  // Batch independent field names. Reuse actual save, preview and hydration logic.
  const {saved, preview} = snapshot(ctx);
  for (const {row,n,inputs,expected} of edits) {
    row.save = saved.get(n.name)?.at(-1) === expected;
    row.preview = inPreview(preview,n.name,expected);
    if (n.type === 'checkbox') n.checked = !n.checked;
    else if (n.type === 'radio') n.checked = false;
    else n.value = n.type === 'color' ? '#ffffff' : '';
    inputs.forEach(input => ctx.api.restore(input,saved));
    row.restore = row.save && (n.type === 'radio' ? n.checked : toggled(n) === expected);
  }
}

// Controls with no direct form name use listeners to update a persisted sibling.
function checkWidgets(ctx, fields, records) {
  const tests = [];
  for(const radio of fields.filter(n => n.name.endsWith('_visual') && !n.checked)) {
    const select = radio.closest('.mobishop-product-position').previousElementSibling;
    const index = nodes(radio.closest('.mobishop-product-position'),'input').indexOf(radio);
    radio.checked = true;
    emit(radio,'change');
    const {saved,preview} = snapshot(ctx);
    const expected = select.options[index].value;
    records.push({name:select.name,type:'visual-radio',index,save:saved.get(select.name)?.at(-1)===expected,preview:inPreview(preview, select.name, expected)});
  }
  for (const editor of nodes(ctx.form,'.mobishop-product-tabs-editor')) {
    const json = editor.querySelector('.mobishop-product-tabs-json');
    nodes(editor,'.mobishop-product-tab-row').forEach((row,index) => {
      for (const [key,selector] of [['label','.mobishop-product-tab-label'],['target','.mobishop-product-tab-target'],['enabled','input[type=checkbox]']]) {
        const input = row.querySelector(selector);
        assert.ok(change(input,index));
        emit(input,'input');
        const expected = key === 'enabled' ? input.checked : input.value;
        tests.push({name:json.name,type:'tab-'+key,index,matches:v=>JSON.parse(v)[index]?.[key] === expected});
      }
    });
  }
  for (const composer of nodes(ctx.form,'.mobishop-chrome-composer')) {
    const json = composer.querySelector('.mobishop-chrome-layout-json');
    const counts = nodes(composer,'.mobishop-row-column-count');
    for (let i=0; i<counts.length; i++) {
      const count = nodes(composer,'.mobishop-row-column-count')[i];
      const desired = count.value === '2' ? 3 : 2;
      count.value = String(desired);
      emit(count,'change');
      const widths = nodes(composer,'.mobishop-column-width[data-row="'+i+'"]');
      const settings = desired === 3 ? [17,32,51] : [42,58];
      widths.forEach((width,j)=>{width.value=String(settings[j]);emit(width,'input');});
      tests.push({name:json.name,type:'column-layout',index:i,matches:value=>{
        const cols=JSON.parse(value).rows[i].columns;
        return cols.length===desired && cols.every((col,j)=>Number(col.width)===settings[j]);
      }});
    }
  }
  if (!tests.length) return;
  const {saved,preview} = snapshot(ctx);
  for (const {matches,...item} of tests) {
    const value = saved.get(item.name)?.at(-1);
    const packetValue = at(preview,item.name);
    records.push({...item,save:!!value&&matches(value),preview:!!packetValue&&matches(packetValue)});
  }
}

async function checkProductHydration(ctx) {
  const {form,api} = ctx;
  const tabs = form.querySelector('.mobishop-product-tabs-json');
  const expected = [
    {label:'تفاصيل <b>fixture</b>',target:'description',enabled:false},
    {label:'Fixture reviews',target:'reviews',enabled:true}
  ];
  const entries = [[tabs.name,JSON.stringify(expected)]];
  const pairs = nodes(form,'select[data-mobishop-position-enhanced="1"]').map(select=>{
    const radios = nodes(select.nextElementSibling,'input[type=radio]');
    const index = (radios.findIndex(r=>r.checked)+1) % select.options.length;
    entries.push([select.name,select.options[index].value]);
    return {select,index,radios};
  });
  assert.equal(pairs.length,2);
  const load = entries => api.init({store,platform:'woocommerce',settings:{entries}});
  const rows = () => nodes(form,'.mobishop-product-tab-row').map(row => ({
    label:row.querySelector('.mobishop-product-tab-label').value,
    target:row.querySelector('.mobishop-product-tab-target').value,
    enabled:row.querySelector('.mobishop-product-tab-enabled input').checked
  }));
  await load(entries);
  const results = [{name:tabs.name,type:'tab-editor',restore:JSON.stringify(rows())===JSON.stringify(expected)},
    ...pairs.map(({select,index,radios})=>({name:select.name,type:'visual-radio-editor',
      restore:select.selectedIndex===index && radios[index].checked && radios.filter(r=>r.checked).length===1}))];
  if (results.every(r=>r.restore)) {
    assert.equal(tabs.value, entries[0][1]);
    assert.equal(form.querySelector('.mobishop-product-tab-row b'),null);
    await load([[tabs.name,'not json']]);
    assert.deepEqual(rows(),expected);
    await load([[tabs.name,'[]']]);
    assert.deepEqual(rows(),[]);
    await load([[tabs.name,JSON.stringify(Array(11).fill(expected[0]))]]);
    assert.equal(rows().length,10);
    await load(entries);
    const label = form.querySelector('.mobishop-product-tab-label');
    label.value = 'Updated title';
    emit(label,'input');
    expected[0].label = label.value;
    const {saved,preview} = snapshot(ctx);
    assert.deepEqual(JSON.parse(saved.get(tabs.name).at(-1)),expected);
    assert.deepEqual(JSON.parse(at(preview,tabs.name)),expected);
  }
  return results;
}
async function audit(screen) {
  const ctx = await editor(screen);
  try {
    const fields = nodes(ctx.api.root,'input,select,textarea').filter(n=>!['submit','button','hidden','reset'].includes(n.type));
    const controls = [], widgets = [];
    const named = fields.filter(n=>n.name && !n.name.endsWith('_visual'));
    const gate = n => n.name === 'checkout[enabled]' || /^categories\[\d+\]\[hidden\]$/.test(n.name);
    checkWidgets(ctx,fields,widgets);
    checkFields(ctx,named.filter(n=>!gate(n)),controls);
    checkFields(ctx,named.filter(gate),controls);
    const other = fields.filter(n=>!n.name && !n.matches('.mobishop-row-column-count,.mobishop-column-width') && !n.closest('.mobishop-product-tab-row'));
    const loaded = screen === 'product-builder' ? await checkProductHydration(ctx) : [];
    return {template:ctx.api.template.split('?')[0],nativeElements:fields.length, controls, widgets,loaded,
      other:other.map(n=>({type:n.type,class:n.className}))};
  } finally {ctx.w.dispose();}
}
function counts(rows) {
  return {total:rows.length, skipped:rows.filter(r=>r.skipped).length,save:rows.filter(r=>r.save).length,
    preview:rows.filter(r=>r.preview).length,restore:rows.filter(r=>r.restore).length};
}

async function auditHomeBlocks() {
  const ctx = await editor('home-builder');
  const {w,api,form} = ctx;
  try {
    const types = [...new Set(nodes(api.root,'[data-block-type]').map(n=>n.dataset.blockType))];
    const blocks = types.map((type,i)=>({type,id:'fixture_'+i,enabled:'1',name:'Section '+i,
      settings:type==='product_grid'?{products_per_page:12}:type==='section_header'?{title:'Section title'}:{}}));
    await api.init({store,platform:'woocommerce',settings:{entries:[['blocks_payload',JSON.stringify(blocks)]]}});
    const wait = () => new Promise(resolve=>w.requestAnimationFrame(resolve));
    await wait();
    const cards = nodes(form,'.mobishop-builder-block');
    assert.deepEqual(cards.map(card=>card.dataset.type),types);
    const edits = [];
    const controls = [];
    const anonymous = {};
    for (const [i,card] of cards.entries()) {
      const destination = card.querySelector('select[name$="[settings][action_type]"]');
      if (destination?.querySelector('option[value="external"]')) {
        destination.value = 'external';
        emit(destination,'change');
      }
      const groups = new Map();
      for (const field of nodes(card,'input,select,textarea')) {
        if (field.type === 'hidden') continue;
        if (!field.name) {
          const key=field.type+' '+field.className;
          anonymous[key]=(anonymous[key]||0)+1;
          continue;
        }
        if (field.name.endsWith('_visual')) continue;
        if (!groups.has(field.name)) groups.set(field.name,[]);
        groups.get(field.name).push(field);
      }
      for (const [name,inputs] of groups) {
        const n=inputs[0];
        const row={section:types[i],name,type:n.type};
        controls.push(row);
        if (n.matches(':disabled') || n.readOnly) {row.skipped='Unavailable in fixture';continue;}
        if (name === 'blocks['+i+'][enabled]') continue;
        let expected;
        if (n === destination && n.value === 'external') expected = 'external';
        else if (name.endsWith('[action_value]') && destination?.value==='external') {
          n.value=store.url+'/target/'+i;
          expected=n.value;
        } else if (n.type==='radio') {
          const next=inputs.find(x=>!x.checked&&!x.disabled);
          if(next){next.checked=true;expected=next.value;}
        } else if(n.type==='datetime-local') {
          n.value='2030-12-12T11:30';
          expected=n.value;
        } else if (change(n,controls.length)) expected=n.type==='checkbox'&&!n.checked?'':n.value;
        if(expected===undefined) {row.skipped='No valid alternative in fixture';continue;}
        edits.push({row,expected});
      }
    }
    const getPackets = async target => {
      emit(target,'input');
      await wait();
      const {saved,preview} = snapshot(ctx);
      return [JSON.parse(Buffer.from(saved.get('blocks_payload')[0],'base64').toString()),preview.home.blocks];
    };
    const [saved,preview] = await getPackets(form.querySelector('.mobishop-block-name-input'));
    for (const {row,expected} of edits) {
      const matches=value=>typeof value==='boolean'?value===Boolean(expected):String(value)===expected;
      row.save=String(at({blocks:saved},row.name))===expected;
      row.preview=matches(at({blocks:preview},row.name.replace('[settings]','[data]')));
    }
    const switches=cards.map((card,index)=>card.querySelector('input[name="blocks['+index+'][enabled]"]'));
    for (const card of cards) {
      const status=card.querySelector('.mobishop-block-status-select');
      status.value='draft';
      emit(status,'change');
    }
    const [off,hidden]=await getPackets(switches[0]);
    switches.forEach((field,i)=>{
      const row=controls.find(item=>item.name===field.name);
      row.save=!field.checked&&off[i].enabled===''&&off[i].status==='draft';
      row.preview=!hidden.some(block=>block.id===off[i].id);
    });
    return {controls,anonymous,types,bySection:Object.fromEntries(types.map(type=>[type, counts(controls.filter(c=>c.section===type))]))};
  } finally {w.dispose();}
}
(async()=>{
  const homeBlocks = process.argv.includes('--home-blocks');
  const report = {central,frame,runtime,localFixes,scope:homeBlocks
    ? 'Synthetic Home blocks instantiated from each available template. Checks grouped named fields, base64 save data and preview payloads. Does not cover separate item pickers, added repeatable rows, stored catalog content, server persistence or rendering.'
    : 'Local static editors with synthetic WooCommerce store and two categories. One alternative per editable named field or radio group, batched by independent names. Composite event checks and a separate product reload simulation. App icon messages and image dimensions simulated. No server save, native rendering, live store, drag/drop, uploads or post-publish checks.',
    screens:{}};
  const failures = [];
  for (const screen of homeBlocks ? ['home-blocks'] : screens) {
    const result = homeBlocks ? await auditHomeBlocks() : screen === 'app-icon' ? appIcon() : await audit(screen);
    result.totals = counts(result.controls);
    if(result.widgets) result.widgetTotals = counts(result.widgets);
    report.screens[screen] = result;
    console.log(screen, result.totals, result.widgetTotals || '');
    for (const item of [...result.controls,...(result.widgets||[]),...(result.loaded||[])]) {
      if(item.skipped || item.save===false || item.preview===false || item.restore===false) failures.push({screen,...item});
    }
  }
  report.totals = counts(Object.values(report.screens).flatMap(result=>result.controls));
  report.widgetTotals = counts(Object.values(report.screens).flatMap(result=>result.widgets||[]));
  report.failures = failures;
  console.log('Controls',report.totals,'Composite controls',report.widgetTotals, 'Items needing review',failures.length);
  if(failures.length) console.log(failures.slice(0,8));
  if(process.argv[3] && !process.argv[3].startsWith('--')) fs.writeFileSync(process.argv[3],JSON.stringify(report,null,2)+'\n');
  if(failures.length) process.exitCode = 1;
})().catch(e=>{console.error(e);process.exitCode=1;});
