const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const {execFileSync} = require('node:child_process');
const {JSDOM} = require('jsdom');
const fixture = require('./home-heading-localization.fixture.json');
const temp = fs.mkdtempSync(path.join(os.tmpdir(),'quick-navigation-'));
const rendered = path.join(temp,'controls.html');
execFileSync(process.env.MOBISHOP_TEST_PHP || 'php',[path.resolve(__dirname,'../../mobishop/tests/quick-links-navigation-test.php'),rendered]);
const html = fs.readFileSync(rendered,'utf8');
fs.rmSync(temp,{recursive:true});
const helper=fixture.editorFunctions.refreshQuickLinkNavigation;

function setup() {
  const dom = new JSDOM('<form id="mobishop-home-builder-form"><div id="mobishop-home-builder"><section class="mobishop-builder-block" data-type="quick_links"><input class="mobishop-block-type" value="quick_links"><input class="mobishop-block-id" value="links">'+html+'</section></div></form>',{runScripts:'outside-only'});
  const w=dom.window;
  const query=w.Element.prototype.querySelectorAll;
  w.Element.prototype.querySelectorAll=function(selector){
    if(selector==='[name^="blocks["]') return Array.from(query.call(this,'[name]')).filter(e=>e.name.startsWith('blocks['));
    return query.call(this,selector);
  };
  const funcs=['toArray','getBlocks','settingPath','assignSetting','serializeBlocks'].map(n=>fixture.editorFunctions[n]).join('\n');
  w.eval(`${helper}\nwindow.nav=refreshQuickLinkNavigation;window.serialize=(()=>{const builder=document.getElementById('mobishop-home-builder');${funcs};return serializeBlocks})();`);
  w.eval(fixture.homePreviewContract);
  w.eval(`window.restore=(()=>{const root=document.querySelector('form');${fixture.frameFunctions.scalarBooleanCheckboxes}\n${fixture.frameFunctions.setHydratedFieldValue};return setHydratedFieldValue})();`);
  const card=w.document.querySelector('section');
  return {w,card,field:key=>card.querySelector(`[name="blocks[17][settings][${key}]"]`),refresh:()=>w.nav(card)};
}

test('PHP emits a single set of navigation fields with safe default switches',()=>{
  const s=setup();s.refresh();
  for(const key of ['show_arrows','show_dots','auto_play']) assert.equal(s.field(key).checked,false,key);
  assert.equal(s.field('loop').checked,true);
  assert.equal(s.card.querySelectorAll('[data-quick-carousel-controls]').length,1);
  assert.equal(s.field('arrow_style').closest('[data-quick-arrow-field]').hidden,true);
  assert.equal(s.field('interval_ms').closest('[data-quick-autoplay-field]').hidden,true);
  s.w.close();
});

test('layout and switches reveal only relevant fields without clearing their values',()=>{
  const s=setup();s.refresh();s.field('show_arrows').checked=true;s.field('auto_play').checked=true;s.field('arrow_size').value='29.5';s.field('auto_play').dispatchEvent(new s.w.Event('change',{bubbles:true}));
  assert.equal(s.field('arrow_size').closest('[data-quick-arrow-field]').hidden,false);
  assert.equal(s.field('interval_ms').closest('[data-quick-autoplay-field]').hidden,false);
  s.field('layout').value='grid';s.field('layout').dispatchEvent(new s.w.Event('change',{bubbles:true}));
  assert.equal(s.card.querySelector('[data-quick-carousel-controls]').hidden,true);
  assert.equal(s.field('arrow_size').value,'29.5');assert.equal(s.field('arrow_size').disabled,false);
  s.field('layout').value='carousel';s.field('layout').dispatchEvent(new s.w.Event('change',{bubbles:true}));
  assert.equal(s.card.querySelector('[data-quick-carousel-controls]').hidden,false);
  s.w.close();
});

test('invalid optional fields remain reachable instead of blocking save invisibly',()=>{
  const s=setup();s.field('layout').value='grid';s.field('interval_ms').value='1';s.refresh();
  assert.equal(s.card.querySelector('[data-quick-carousel-controls]').hidden,false);
  assert.equal(s.field('interval_ms').closest('[data-quick-autoplay-field]').hidden,false);
  s.field('interval_ms').value='';s.field('arrow_size').value='';s.refresh();
  assert.equal(s.field('interval_ms').validity.valueMissing,true);
  assert.equal(s.field('arrow_size').validity.valueMissing,true);
  assert.equal(s.field('arrow_size').closest('[data-quick-arrow-field]').hidden,false);
  s.w.close();
});

test('actual serializer, hydration and preview retain all controls and explicit off',()=>{
  const s=setup();
  const values={show_arrows:true,show_dots:true,auto_play:true,loop:false,arrow_style:'rounded',arrow_size:'27.5',arrow_color:'#123456',arrow_background:'#abcdef',interval_ms:'7200'};
  for(const [key,value] of Object.entries(values)) s.w.restore(s.field(key),[value]);
  let saved=s.w.serialize()[0].settings;
  let preview=s.w.KidiaHomePreviewContract.data('quick_links',saved,{});
  assert.equal(preview.show_arrows,true);assert.equal(preview.auto_play,true);assert.equal(preview.loop,false);
  assert.equal(preview.arrow_style,'rounded');assert.equal(preview.arrow_size,27.5);
  assert.equal(preview.arrow_color,'#123456');assert.equal(preview.arrow_background,'#abcdef');assert.equal(preview.interval_ms,7200);
  for(const key of ['show_arrows','show_dots','auto_play','loop']) {s.w.restore(s.field(key),[false]);assert.equal(s.field(key).checked,false);}
  saved=s.w.serialize()[0].settings;preview=s.w.KidiaHomePreviewContract.data('quick_links',saved,{});
  for(const key of ['show_arrows','show_dots','auto_play','loop']) assert.equal(preview[key],false,key);
  s.w.close();
});
