'use strict';
const assert = require('node:assert/strict');
const test = require('node:test');
const { JSDOM } = require('jsdom');
const { COUNT_PATTERN, patch } = require('./patch-product-wishlist-captured.cjs');

function card(type, body) {
  return `<section class="mobishop-page-card" data-element="${type}">${body}</section>`;
}
function fieldName(index, key) {
  return `layout[elements][${index}][settings][${key}]`;
}
function count(index, value) {
  return `<div class="mobishop-page-field"><label>Products count</label><input type="number" name="${fieldName(index, 'limit')}" min="2" max="12" step="1" value="${value}"></div>`;
}
function toggle(index, key, label) {
  const name = fieldName(index, key);
  return `<div class="mobishop-page-field"><label>${label}</label><label class="mobishop-page-toggle"><input type="hidden" name="${name}" value="0"><input type="checkbox" name="${name}" value="1" checked="checked"><span></span><b>Show</b></label></div>`;
}

test('Wishlist control retains its saved value and rejects zero without a maximum', () => {
  const base = card('sign_in_recommendations', count(1, '4')) +
    card('empty_recommendations', count(3, '6')) +
    card('products_recommendations', count(6, '12'));
  const unrelated = card('related_products', count(9, '8'));
  const source = base + unrelated;
  const updated = patch(source, 'wishlist');
  assert.equal(patch(updated, 'wishlist'), updated);
  assert.ok(updated.endsWith(unrelated));
  const doc = new JSDOM(updated).window.document;
  const inputs = [...doc.querySelectorAll('input[type="text"]')];
  assert.deepEqual(inputs.map(input => input.value), ['4', '6', '12']);
  for (const input of inputs) {
    assert.equal(input.pattern, COUNT_PATTERN);
    for (const attribute of ['min', 'max', 'step']) assert.equal(input.hasAttribute(attribute), false);
    for (const value of ['00014', '99', 'All', 'aLL']) {
      input.value = value;
      assert.equal(input.checkValidity(), true, value);
    }
    for (const value of ['0', '000', '-5', '1.2', 'everything']) {
      input.value = value;
      assert.equal(input.checkValidity(), false, value);
    }
  }
  doc.defaultView.close();
});

test('Product inserts both canonical toggle pairs beside their own controls', () => {
  const sku = toggle(7, 'show_sku', 'Show SKU');
  const stock = toggle(7, 'show_stock', 'Show stock');
  const chart = toggle(14, 'show_size_chart', 'Show size chart link');
  const purchase = card('purchase_bar', toggle(15, 'show_quantity', 'Show quantity'));
  const source = card('product_summary', sku + stock) + card('variations', chart) + purchase;
  const updated = patch(source, 'product');
  assert.equal(patch(updated, 'product'), updated);
  assert.ok(updated.endsWith(purchase));
  for (const unchanged of [sku, stock, chart]) assert.ok(updated.includes(unchanged));

  const doc = new JSDOM(updated).window.document;
  for (const [element, index, anchor, key, label] of [
    ['product_summary', 7, 'show_sku', 'show_ean', 'Show EAN'],
    ['variations', 14, 'show_size_chart', 'show_quantity', 'Show quantity below color and size'],
  ]) {
    const card = doc.querySelector(`[data-element="${element}"]`);
    const inputs = [...card.querySelectorAll('input')];
    const pair = inputs.filter(input => input.name === fieldName(index, key));
    assert.deepEqual(pair.map(input => [input.type, input.value]), [['hidden', '0'], ['checkbox', '1']]);
    assert.equal(pair[1].checked, false);
    assert.equal(pair[1].closest('.mobishop-page-toggle').className, 'mobishop-page-toggle');
    const wrapper = pair[1].closest('.mobishop-page-field');
    assert.equal(wrapper.firstElementChild.textContent, label);
    assert.equal(wrapper.previousElementSibling.querySelector('input').name, fieldName(index, anchor));
  }
  doc.defaultView.close();
});

test('unexpected capture shape fails without making edits', () => {
  assert.throws(() => patch(card('sign_in_recommendations', count(1, '4')), 'wishlist'), /empty_recommendations/);
  assert.throws(() => patch(card('product_summary', '') + card('variations', ''), 'product'), /show_sku/);
});
