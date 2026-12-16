// Offline DOM tests. A sanitized Woo form from the store may be supplied via KIDIA_FORM.
const assert = require('node:assert/strict');
const test = require('node:test');
const { JSDOM } = require('jsdom');
const jquery = require('jquery');
const fs = require('node:fs');
const path = require('node:path');
const plugin = path.resolve(__dirname, '../../../integrations/woocommerce/kidia-size-guide');
const read = name => fs.readFileSync(name === 'real-form.html' ? process.env.KIDIA_FORM : path.join(plugin, name), 'utf8');
const size = 'attribute_pa_المقاس';
const color = 'attribute_pa_color';
const chart = '<details class="kidia-guide" data-id="507345" data-close="إغلاق"><summary>جدول المقاسات</summary>' +
    '<div class="kidia-guide-panel"><h2>جدول المقاسات</h2><table><tr><td>27</td></tr></table></div></details>';
function oneRow(label, name, values) {
    return '<tr><th class="label"><label>' + label + '</label></th><td class="value"><select name="' + name +
        '"><option value="">Choose</option>' + values.map(value => '<option>' + value + '</option>').join('') +
        '</select><ul class="variable-items-wrapper"></ul></td></tr>';
}
const mockForm = '<form class="variations_form" data-product_id="507345" data-product_variations="false">' +
    '<table class="variations"><tbody>' + oneRow('المقاس', encodeURIComponent(size), ['4Y', '5Y', '6Y']) +
    oneRow('Color', color, ['Red', 'Navy', 'Gray']) + '</tbody></table></form>';

async function load(html, meta = {}, useDialog = true) {
    const dom = new JSDOM('<html dir="rtl" lang="ar"><head><style>' + read('storefront.css') + '</style></head>' +
        '<body class="single-product"><div class="product-summary summary">' + html + '</div></body></html>',
        { runScripts: 'outside-only' });
    const { window } = dom;
    const { document } = window;
    const $ = jquery(window);
    window.jQuery = $;
    const form = document.querySelector('form');
    const images = [], changes = [];
    $.fn.wc_variations_image_update = function (v) { images.push(v.image.src); };
    if (useDialog) {
        window.HTMLDialogElement.prototype.showModal = function () { this.open = true; };
        window.HTMLDialogElement.prototype.close = function () {
            this.open = false;
            this.dispatchEvent(new window.Event('close'));
        };
    }
    if (form) {
        const marker = document.createElement('span');
        marker.className = 'kidia-variants';
        marker.dataset.index = JSON.stringify({ kinds: { [size]: 'size', [color]: 'color' }, parentImage: 0, ...meta });
        form.prepend(marker);
        $(form).on('change', 'select', event => changes.push(event.target.value));
        $(form).on('click', '.reset_variations', event => {
            event.preventDefault();
            $(form).find('select').val('').trigger('change');
        });
    }
    window.eval(read('storefront.js'));
    await new Promise(resolve => $(resolve));
    return { $, window, images, changes, form, document, get: sel => document.querySelector(sel) };
}

const fixture = !!process.env.KIDIA_FORM && fs.existsSync(process.env.KIDIA_FORM);
test('store 507345 has four distinct image swatches, three sizes and a working reset and dialog', { skip: !fixture }, async () => {
    const { $, window, get, images, changes, form } = await load(chart + read('real-form.html'));
    assert.equal($('.kidia-color .kidia-choice img').length, 4);
    assert.deepEqual($('.kidia-color .kidia-color-name').map((_, label) => label.textContent).get(),
        $('.kidia-color select option').filter((_, option) => !!option.value).map((_, option) => option.text.trim()).get());
    assert.equal($('.kidia-size .kidia-color-name').length, 0);
    assert.equal($('.kidia-color label').text(), 'اللون');
    assert.equal(new Set($('.kidia-color .kidia-choice img').map((_, img) => img.src).get()).size, 4);
    assert.equal($('.kidia-size .kidia-choice').length, 3);
    assert.equal($('.kidia-options .kidia-choice[type=button]').length, 7);
    assert.equal($('.kidia-size .label .kidia-guide-link').text(), 'جدول المقاسات');
    assert.equal($('.variable-items-wrapper').css('display'), 'none');
    assert.equal($('.product-short-description').css('display'), 'none');
    assert.equal($('.reset_variations').length, 1);
    get('.kidia-color .kidia-color-name').click();
    assert.equal(images.length, 1);
    assert.equal($('.kidia-color select').val(), 'dark-orange');
    get('.kidia-size .kidia-choice').click();
    assert.deepEqual(changes, ['dark-orange', '18-19']);
    assert.equal($('.kidia-choice[aria-pressed=true]').length, 2);
    assert.equal(new window.FormData(form).get(color), 'dark-orange');
    get('.reset_variations').click();
    assert.equal($('.kidia-choice[aria-pressed=true]').length, 0);
    get('.kidia-guide-link').click();
    assert.ok(get('dialog').open);
    get('.kidia-guide-close').click();
    assert.equal(get('dialog').open, false);
    assert.equal(window.document.activeElement, get('.kidia-guide-link'));
    window.close();
});

test('AJAX data, wildcard sizes, unavailable combos and changing colors with stale size', async () => {
    const row = (c, s, available) => ({ attributes: { [color]: c, [size]: s }, available, image_id: 1 });
    const { $, get, changes, window } = await load(mockForm, {
        rows: [row('Red', '4Y', true), row('Red', '5Y', false), row('Navy', '5Y', true), row('Gray', '', false)],
        images: { 1: { src: '/main.jpg', thumb_src: '/thumb.jpg' } }
    });
    assert.equal($('.kidia-guide-link, .kidia-guide-modal').length, 0);
    assert.ok(get('.variations tr').classList.contains('kidia-color'));
    assert.equal($('.kidia-color img').first().attr('src'), '/thumb.jpg');
    assert.equal($('.kidia-color .kidia-color-name').first().text(), 'Red');
    get('.kidia-choice[title="Gray"] img').dispatchEvent(new window.Event('error'));
    assert.equal(get('.kidia-choice[title="Gray"]').textContent, 'Gray');
    assert.equal($('.kidia-choice[title="Gray"] .kidia-color-name').length, 0);
    assert.ok(get('.kidia-choice[title="Gray"]').disabled);
    get('.kidia-choice[title="Red"]').click();
    assert.ok(get('.kidia-choice[title="5Y"]').disabled);
    get('.kidia-choice[title="4Y"]').click();
    get('.kidia-choice[title="Navy"]').click();
    assert.deepEqual(changes, ['Red', '4Y', '', 'Navy']);
    assert.equal($('.kidia-size select').val(), '');
    assert.ok(get('.kidia-choice[title="4Y"]').disabled);
    assert.ok(!get('.kidia-choice[title="5Y"]').disabled);
    window.close();
});

test('simple product and browsers with no native dialog', async () => {
    const simple = await load(chart);
    simple.get('.kidia-guide-link').click();
    assert.ok(simple.get('dialog').open);
    simple.window.close();
    const fallback = await load(chart, {}, false);
    assert.ok(fallback.get('details.kidia-guide summary'));
    assert.ok(!fallback.get('dialog'));
    fallback.window.close();
});
