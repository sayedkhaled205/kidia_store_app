'use strict';
const {JSDOM} = require('jsdom');
const {readFileSync} = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const file = name => readFileSync(path.join(__dirname,name),'utf8');
const api = vm.runInNewContext(file('overview.js') + '\nWooConnect;');
for (const raw of [null, '—', '', '€â‚¬â¢Í', 'â€”', 'undefined']) {
  assert.equal(api.plan(raw, false), 'No plan selected');
  assert.equal(api.plan(raw, true), 'لم يتم اختيار باقة');
}
assert.equal(api.plan('annual_pro', false), 'Annual pro');
assert.equal(api.plan('الباقة السنوية', true), 'الباقة السنوية');
const markup = readFileSync(path.join(process.argv[2], 'screens-navigation-banners-77c0db96dbfa/overview.html'), 'utf8');
const doc = new JSDOM(markup, {url:'https://builder.test/'}).window.document;
const id = '12345678-4321-1234-1234-123456789abc';
const button = Array.from(doc.querySelectorAll('a')).find(link=>link.textContent.trim() === 'Connect website');
api.bind(doc, '../account/setup');
assert.equal(button.hasAttribute('href'), false);
api.bind(doc, id);
assert.equal(button.href, 'https://builder.test/account/stores/'+id+'/connect');
assert.equal(button.target, '_blank');
assert.equal(button.rel, 'noopener noreferrer');
assert.equal(button.textContent, 'Connect store');
for (const [input,expected] of [[['0','1'],true],['0',false],[true,true],['on',true],[false,false]]) {
  const layout = {settings:{padding:12}};
  api.category(layout, {category_element_enabled:input});
  assert.equal(layout.settings.category_element_enabled, expected);
  assert.equal(layout.settings.padding,12);
}
const tpl=file('portal/resources/views/portal/wordpress-install.blade.php');
const script=tpl.match(/<script>([\s\S]*?)<\/script>/)[1];
function handoff(action) {
  let downloads=0, assigned=0, scheduled=null, clicked=null, hide=null;
  const history={state:{},replaceState(value){this.state=value;}};
  const upload = {href:'https://example.test/wp-admin/plugin-install.php?tab=upload'};
  const context = {
    history, location:{href:'https://builder.test/',assign(url){assert.equal(url,upload.href);assigned++;}},
    document:{
      getElementById(id){return {'connector-upload':upload,'connector-download':{click(){downloads++;}},'handoff-status':{}}[id];},
      addEventListener(event,callback){if(event==='click')clicked=callback;}
    },
    window:{addEventListener(event,callback){if(event==='pagehide')hide=callback;}},
    performance:{getEntriesByType:()=>[{type:action}]},
    setTimeout(cb,ms){assert.equal(ms,2200);scheduled=cb;},clearTimeout(){scheduled=null;}
  };
  vm.runInNewContext(script,context);
  if(action==='click')clicked();
  if(action==='pagehide')hide();
  scheduled?.();
  vm.runInNewContext(script,context);
  assert.equal(downloads,action==='back_forward'?0:1);
  assert.equal(assigned,action==='navigate'?1:0);
}
for (const action of ['navigate','click','pagehide','back_forward']) handoff(action);
console.log('OK · plan labels, store-scoped Connect, category toggle, ZIP handoff & cancel/back');
