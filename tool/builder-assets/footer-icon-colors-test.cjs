// node footer-icon-colors-test.cjs patched-child.js patched-chrome.js captured-page.html [...]
const assert = require('node:assert/strict');
const fs = require('node:fs');
const {JSDOM} = require('jsdom');
const [child, chrome, ...captures] = process.argv.slice(2);
const read = file => fs.readFileSync(file, 'utf8');
const script = read(child);
const editor = script.match(/function prepareFooterIconColors\(root\) \{[\s\S]*?\n  \}/)[0];
assert.ok(script.includes('root.innerHTML = normalizeReferenceHtml(html);\n      prepareFooterIconColors(root);'));
const tabs = ['home','categories','sale','wishlist','account','search','cart','orders'];
assert.ok(captures.length);
for (const capture of captures) {
  const {window} = new JSDOM(read(capture), {runScripts: 'outside-only'});
  const observers = [];
  window.MutationObserver = class extends window.MutationObserver {
    constructor(callback) { super(callback); observers.push(this); }
  };
  try {
    const doc = window.document;
    const prepare = window.eval('(' + editor + ')');
    prepare(doc);
    const panel = doc.querySelector('.mobishop-footer-icons-setting');
    const input = key => panel.querySelector('[name="layout[footer][settings][' + key + ']"]:not([type=hidden])');
    assert.equal(input('sale_icon_fill_color').value, '#ffc21a');
    input('sale_icon_color').value = '#116655';
    input('sale_use_custom_icon_color').checked = true;
    prepare(doc);
    assert.equal(input('sale_icon_color').value, '#116655');
    assert.equal(input('sale_use_custom_icon_color').checked, true);
    for (const id of tabs) {
      for (const field of ['icon_color', 'icon_fill_color']) {
        const toggle = id + '_use_custom_' + field;
        const color = id + '_' + field;
        for (const key of [toggle, color]) {
          assert.equal(panel.querySelectorAll('[data-setting="' + key + '"]').length, 1, key);
          assert.ok(input(key).closest('[data-item-section="' + id + '"]'));
        }
        assert.ok(input(toggle).closest('label.mobishop-builder-switch'));
        assert.equal(input(color).type, 'color');
        input(toggle).checked = true;
        const form = input(toggle).form;
        assert.deepEqual(Array.from(new window.FormData(form).getAll(input(toggle).name)), ['0','1']);
        input(toggle).checked = false;
        assert.deepEqual(Array.from(new window.FormData(form).getAll(input(toggle).name)), ['0']);
      }
    }
    // The live frame strips boot flags from the captured reference markup.
    doc.querySelectorAll('[data-mobishop-chrome-booted]').forEach(node =>
      node.removeAttribute('data-mobishop-chrome-booted'));
    window.eval(read(chrome));
    const card = panel.closest('[data-chrome-part="footer"]');
    card.querySelector('.mobishop-chrome-layout-json').value = JSON.stringify({
      rows: [{columns: ['home','sale'].map(item => ({width: 50, align: 'center', items:[item]}))}],
    });
    const select = input('sale_icon_variant');
    const choice = select.closest('.mobishop-chrome-icon-choice,.mobishop-chrome-footer-icon-row');
    const assertSelected = value => {
      assert.equal(select.value, value);
      assert.deepEqual(Array.from(choice.querySelectorAll('.is-selected'), b => b.dataset.iconValue), [value]);
      assert.deepEqual(Array.from(choice.querySelectorAll('[aria-pressed="true"]'), b => b.dataset.iconValue), [value]);
    };
    const ready = () => doc.dispatchEvent(new window.Event('mobishop:cms-page-ready'));
    const signal = (field, type) => field.dispatchEvent(new window.Event(type, {bubbles: true}));
    select.value = 'flame';
    ready();
    assertSelected('flame');
    select.value = 'tag';
    ready();
    assertSelected('tag');
    select.value = 'ticket';
    signal(select, 'input');
    assertSelected('ticket');
    choice.querySelector('[data-icon-value="percent"]').click();
    assertSelected('percent');
    select.value = 'flame';
    signal(card.dataset.page === 'category' ? input('sale_icon_color') : select, 'change');
    assertSelected('flame');
    const rendered = doc.createElement('div');
    function render() {
      rendered.innerHTML = window.MobiShopChromePreview.renderFooter(card, {page: 'home'});
    }
    render();
    assert.equal(rendered.querySelector('[data-discounts-icon]').getAttribute('fill'), 'none');
    input('sale_use_custom_icon_fill_color').checked = true;
    input('sale_use_custom_icon_color').checked = true;
    input('home_use_custom_icon_color').checked = true;
    input('home_icon_color').value = '#339966';
    input('home_use_custom_icon_fill_color').checked = true;
    input('home_icon_fill_color').value = '#99ffcc';
    render();
    assert.equal(rendered.querySelector('[data-discounts-icon]').getAttribute('fill'), '#ffc21a');
    assert.equal(rendered.querySelector('.mobishop-app-icon--sale').style.color, 'rgb(17, 102, 85)');
    const glyph = rendered.querySelector('.mobishop-app-icon--home');
    assert.equal(glyph.style.color, 'rgb(153, 255, 204)');
    assert.match(glyph.getAttribute('style'), /-webkit-text-stroke:1px #339966/);
  } finally {
    for (const observer of observers) observer.disconnect();
    window.close();
  }
}
console.log('Footer icon fields, persistence and rendering passed on ' + captures.length + ' captured pages.');
