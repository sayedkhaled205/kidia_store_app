const assert = require('node:assert/strict');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { test } = require('node:test');
const { JSDOM } = require('jsdom');

const variants = ['percent', 'tag', 'ticket', 'flame'];
const root = path.resolve(__dirname, '../..');
const canonicalPath = path.join(root, 'mobishop/admin/assets/chrome-layout.js');
const canonicalJs = fs.readFileSync(canonicalPath, 'utf8');
const footer = execFileSync(
  process.env.PHP_BINARY || 'php',
  [path.join(__dirname, 'export-discounts-footer.php')],
  {cwd: root, encoding: 'utf8'},
);

test('Discounts icon shapes are visible without a font and use their own color', () => {
  const {window} = new JSDOM('<form>' + footer + '</form>', {runScripts: 'outside-only'});
  try {
    window.eval(canonicalJs);
    const doc = window.document;
    doc.dispatchEvent(new window.Event('mobishop:cms-page-ready'));
    const card = doc.querySelector('[data-chrome-part="footer"]');
    const settings = card.querySelector('[data-item-section="sale"]');
    const buttons = [...settings.querySelectorAll('button[data-icon-value]')];
    assert.deepEqual(buttons.map((button) => button.dataset.iconValue), variants);
    assert.equal(new Set(buttons.map((button) => button.querySelector('svg').innerHTML)).size, 4);
    for (const button of buttons) {
      assert.ok(button.querySelector('svg path'));
      assert.equal(button.querySelector('svg').getAttribute('width'), '26');
    }

    buttons[2].querySelector('svg').dispatchEvent(new window.MouseEvent('click', {bubbles: true}));
    assert.equal(settings.querySelector('select').value, 'ticket');
    assert.equal(buttons[2].getAttribute('aria-pressed'), 'true');
    assert.equal(buttons[0].getAttribute('aria-pressed'), 'false');
    card.querySelector('.mobishop-chrome-layout-json').value = JSON.stringify({
      rows: [{
        columns: [
          {width: 50, align: 'center', items: ['home']},
          {width: 50, align: 'center', items: ['sale']},
        ],
      }],
    });
    const toggle = settings.querySelector('input[type=checkbox]');
    const color = settings.querySelector('input[type=color]');
    color.value = '#d97706';
    const render = (page) => {
      const rendered = doc.createElement('div');
      rendered.innerHTML = window.MobiShopChromePreview.renderFooter(card, {page});
      return rendered;
    };
    const combination = (page) => {
      const result = render(page);
      const sale = result.querySelector('.mobishop-app-footer-item--sale');
      const home = result.querySelector('.mobishop-app-footer-item--home');
      assert.ok(sale.querySelector('svg path').getAttribute('d').startsWith('M3 6'));
      return [sale, sale.querySelector('.mobishop-app-icon'), home.querySelector('.mobishop-app-icon')];
    };
    const [before, inherited] = combination('home');
    assert.equal(toggle.checked, false);
    assert.equal(inherited.style.color, '');
    assert.equal(before.style.color, 'rgb(107, 114, 128)');
    toggle.checked = true;
    assert.deepEqual(new window.FormData(doc.querySelector('form')).getAll(toggle.name), ['0', '1']);
    const [inactive, amber, home] = combination('home');
    assert.equal(inactive.style.color, before.style.color);
    assert.equal(amber.style.color, 'rgb(217, 119, 6)');
    assert.equal(home.style.color, '');
    const [active, activeAmber] = combination('discounts');
    assert.equal(active.style.color, 'rgb(31, 111, 97)');
    assert.equal(activeAmber.style.color, amber.style.color);
  } finally {
    window.close();
  }
});

test('refresh preserves saved icon choice and label in a central capture', () => {
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'discount-footer-color-'));
  try {
    const old = path.join(directory, 'old.html');
    const current = path.join(directory, 'canonical.html');
    const updated = path.join(directory, 'updated.html');
    const buttons = variants.map((variant) =>
      '<button data-icon-value="' + variant + '" aria-pressed="' + (variant === 'tag') + '">' +
      '<span class="mobishop-material-icon-choice">missing</span></button>');
    fs.writeFileSync(old, '<section data-chrome-part="footer"><div data-item-section="sale">' +
      buttons.join('') + '<div class="mobishop-page-fields"><div data-setting="sale_label">' +
      '<input name="layout[footer][settings][sale_label]" value="Seasonal offers"></div></div></div>' +
      '<div data-item-section="search" data-preserve="exact"></div></section>');
    fs.writeFileSync(current, footer);
    execFileSync(process.env.PYTHON_BINARY || 'python3', [
      path.join(__dirname, 'patch-discounts-footer-color.py'), 'capture', old, current, updated,
    ]);
    const {window} = new JSDOM(fs.readFileSync(updated, 'utf8'));
    try {
      const doc = window.document;
      assert.equal(doc.querySelectorAll('[data-item-section="sale"] svg').length, 4);
      assert.equal(doc.querySelector('[aria-pressed="true"]').dataset.iconValue, 'tag');
      assert.equal(doc.querySelector('[data-setting=sale_label] input').value, 'Seasonal offers');
      assert.equal(doc.querySelector('[data-setting=sale_icon_color] input').value, '#d97706');
      assert.equal(doc.querySelector('[data-setting=sale_use_custom_icon_color] input[type=checkbox]').checked, false);
      assert.equal(doc.querySelector('[data-item-section=search]').dataset.preserve, 'exact');
    } finally {
      window.close();
    }
  } finally {
    for (const filename of ['old.html', 'canonical.html', 'updated.html']) {
      fs.rmSync(path.join(directory, filename), {force: true});
    }
    fs.rmdirSync(directory);
  }
});
