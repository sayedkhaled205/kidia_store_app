'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { JSDOM } = require('jsdom');

const assets = path.resolve(__dirname, '../admin/assets');
const source = process.argv[2] || path.join(assets, 'settings-sections.js');
const script = fs.readFileSync(source, 'utf8');
const css = fs.readFileSync(path.join(assets, 'page-builder.css'), 'utf8');
const relatedName = (key) => 'layout[elements][6][settings][' + key + ']';

function checkbox(key, label, checked, wrapped = false) {
  const name = relatedName(key);
  const elements = '<input type="hidden" name="' + name + '" value="0">' +
    '<input type="checkbox" name="' + name + '" value="1"' + (checked ? ' checked' : '') + '>';
  return '<div class="mobishop-page-field"><label>' + label + '</label>' +
    (wrapped ? '<label class="mobishop-page-toggle">' + elements + '</label>' : elements) +
    '</div>';
}

for (const captured of [false, true]) {
  const dom = new JSDOM('<!doctype html><html><head><style>' + css +
    '</style></head><body><form class="mobishop-page-builder">' +
    '<section class="mobishop-page-card" data-element="related_products"><div class="mobishop-page-fields"' +
    (captured ? ' data-mobishop-sectioned="1"' : '') +
    '><div class="mobishop-settings-section-title mobishop-settings-section-title--related_products">Related Products</div>' +
    checkbox('quick_add_enabled', 'Quick add to cart', true, !captured) +
    checkbox('show_name', 'Show product name', true, !captured) +
    checkbox('quick_add_show_background', 'White background behind icon', true, !captured) +
    checkbox('show_wishlist', 'Product wishlist icon', false, !captured) +
    checkbox('product_wishlist_show_background', 'Product wishlist background', false, !captured) +
    '<div class="mobishop-page-field"><label>Quick add position</label><select name="' + relatedName('quick_add_position') +
    '"><option value="top_start">Top start</option><option value="bottom_end" selected>Bottom end</option></select></div>' +
    '<div class="mobishop-page-field"><label>Section title</label><input name="' + relatedName('title') + '" value="Similar items"></div>' +
    checkbox('show_quick_add', 'Show quick add', false, !captured) +
    '<div class="mobishop-page-field mobishop-section-layout-field"><label>Space up</label><input name="' +
    relatedName('space_up') + '" value="9"></div></div></section>' +
    '<section class="mobishop-page-card" data-element="other"><div class="mobishop-page-fields"><div class="mobishop-page-field">' +
    '<label>Other option</label><input type="checkbox" name="other"></div></div></section></form></body></html>',
  { runScripts: 'outside-only' });
  const { window } = dom;
  const { document } = window;
  const form = document.querySelector('form');
  const card = form.querySelector('[data-element="related_products"]');
  const field = (key) => card.querySelector('input[type="checkbox"][name="' + relatedName(key) + '"]');
  const quick = field('quick_add_enabled');
  const show = field('show_quick_add');
  const name = field('show_name');
  const title = card.querySelector('input[name="' + relatedName('title') + '"]');
  const settings = card.querySelector('.mobishop-page-fields');
  window.eval(script);
  document.dispatchEvent(new window.Event('mobishop:cms-page-ready'));

  assert.equal(field('show_name'), name, 'The existing input remains bound after grouping');
  assert.equal(name.checked, true);
  assert.ok(name.closest('.mobishop-unified-boolean__control'));
  assert.ok(field('product_wishlist_show_background').closest('.mobishop-unified-boolean__control'));
  assert.equal(document.querySelector('input[name="other"]').closest('label'), null);
  assert.equal(settings.querySelector('.mobishop-settings-section-title--carousel_wishlist').nextElementSibling
    .querySelector('input[type="checkbox"]').name, relatedName('show_wishlist'));
  assert.equal(title.value, 'Similar items');
  assert.equal(card.querySelector('select[name="' + relatedName('quick_add_position') + '"]').value, 'bottom_end');
  const position = card.querySelector('.mobishop-product-position');
  assert.equal(window.getComputedStyle(position).height, '92px');
  assert.equal(quick.closest('.mobishop-page-field').hidden, true);
  assert.equal(show.closest('.mobishop-page-field').hidden, true);
  assert.equal(window.getComputedStyle(quick.closest('.mobishop-page-field')).display, 'none');

  const proxy = card.querySelector('input[type="checkbox"]:not([name])');
  assert.equal(proxy.checked, false, 'A legacy off flag still disables quick add');
  const values = (key) => new window.FormData(form).getAll(relatedName(key));
  assert.deepEqual(values('quick_add_enabled'), ['0', '1']);
  assert.deepEqual(values('show_quick_add'), ['0']);
  proxy.click();
  assert.equal(proxy.checked, true);
  assert.deepEqual(values('quick_add_enabled'), ['0', '1']);
  assert.deepEqual(values('show_quick_add'), ['0', '1']);
  proxy.click();
  assert.deepEqual(values('quick_add_enabled'), ['0']);
  assert.deepEqual(values('show_quick_add'), ['0']);

  quick.checked = true;
  quick.dispatchEvent(new window.Event('change', { bubbles: true }));
  assert.equal(proxy.checked, false);
  show.checked = true;
  show.dispatchEvent(new window.Event('input', { bubbles: true }));
  assert.equal(proxy.checked, true, 'Both draft hydration events refresh the single switch');
  document.dispatchEvent(new window.Event('mobishop:cms-page-ready'));
  assert.equal(card.querySelectorAll('input[type="checkbox"]:not([name])').length, 1);
  assert.equal(card.querySelectorAll('.mobishop-settings-section-title--visibility').length, 1);
  dom.window.close();
}

console.log('Related Products switches, grouping, legacy Quick Add and form values pass.');
