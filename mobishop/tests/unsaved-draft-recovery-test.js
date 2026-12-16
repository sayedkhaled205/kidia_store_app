'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const source = fs.readFileSync(require('node:path').join(__dirname, '../admin/assets/unsaved-changes.js'), 'utf8');
// Run the real restore routine against the same form element shape.
const routine = source.slice(source.indexOf('\tfunction restoreDraft('), source.indexOf('\n\tfunction closeModal('));
function restore(elements, saved) {
  const context = {form: {elements}, saved};
  vm.runInNewContext(routine + '\nrestoreDraft(saved);', context);
}
for (const name of ['wishlist_access_mode', 'checkout_design']) {
  const elements = [{name, type: 'radio', value: 'first', checked: false},
    {name, type: 'radio', value: 'last', checked: true}];
  restore(elements, elements.map((e, i) => ({...e, checked: i === 0})));
  assert.equal(elements[0].checked, true);
  assert.equal(elements[1].checked, false);
}
for (const [fallback, on] of [['0', '1'], ['1', '0']]) {
  const elements = [{name: 'enabled', type: 'hidden', value: fallback},
    {name: 'enabled', type: 'checkbox', value: on, checked: true}];
  restore(elements, elements.map(e => ({...e})));
  elements[1].checked = false;
  assert.equal(elements[0].value, fallback, 'Restoring must not corrupt the off fallback');
}
console.log('PASS unsaved draft radios, normal and inverted toggle recovery');

const {test} = require('node:test');
const {JSDOM} = require('jsdom');
const draftKey = 'mobishop-unsaved-draft:/editor';

async function editor(t, recover = false) {
  const {window} = new JSDOM('<form class="mobishop-page-editor"><input name="title" value="initial"></form>', {
    runScripts: 'outside-only', url: 'https://builder.test/editor',
  });
  t.after(() => window.close());
  const {document, sessionStorage} = window;
  const form = document.forms[0];
  const title = form.elements[0];
  const tick = () => new Promise(resolve => window.setTimeout(resolve, 0));
  const fire = (type, target = form) => target.dispatchEvent(new window.Event(type, {bubbles: true, cancelable: true}));
  function edit(value) {
    title.value = value;
    fire('input', title);
  }
  function expectDraft(value) {
    const current = JSON.parse(sessionStorage.getItem(draftKey));
    assert.equal(current?.[0].value, value);
    assert.equal(form.dataset.mobishopDirty, String(value !== undefined));
  }
  if (recover) {
    sessionStorage.setItem(draftKey, JSON.stringify([{name: 'title', type: 'text', value: 'recovered'}]));
  }
  window.eval(source);
  await tick();
  return {window, document, fire, edit, tick, expectDraft};
}

test('discarding a recovered draft leaves later edits protected', async t => {
  const {document, window, fire, edit, expectDraft} = await editor(t, true);
  expectDraft('recovered');
  document.querySelector('[data-mobishop-unsaved-discard]').click();
  expectDraft(undefined);
  assert.equal(fire('beforeunload', window), true);
  edit('fresh');
  expectDraft('fresh');
  assert.equal(fire('beforeunload', window), false);
});

for (const action of ['submit', 'reset']) {
  test(`cancelled ${action} preserves edits and a successful retry clears them`, async t => {
    const {document, fire, edit, expectDraft, tick} = await editor(t);
    edit('first');
    document.addEventListener(action, event => event.preventDefault(), {once: true});
    assert.equal(fire(action), false);
    await tick();
    expectDraft('first');
    edit('second');
    expectDraft('second');
    assert.equal(fire(action), true);
    await tick();
    expectDraft(undefined);
  });

  test(`editing immediately after ${action} preserves the newest draft`, async t => {
    const {fire, edit, expectDraft, tick} = await editor(t);
    edit('first');
    fire(action);
    edit('newer');
    await tick();
    expectDraft('newer');
  });
}

test('native submit navigating before the timer completes does not trigger a warning', async t => {
  const {window, fire, edit, expectDraft} = await editor(t);
  edit('first');
  assert.equal(fire('submit'), true);
  assert.equal(fire('beforeunload', window), true);
  expectDraft(undefined);
});
