/* Patch only the reviewed captured Product or Wishlist editor fields. */
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');
const { JSDOM } = require('jsdom');

const COUNT_PATTERN = '0*[1-9][0-9]*|[aA][lL][lL]';
const WISHLIST_SECTIONS = [
  'sign_in_recommendations',
  'empty_recommendations',
  'products_recommendations',
];

function expect(condition, message) {
  if (!condition) throw new Error(message);
}

function cards(doc, element) {
  return Array.from(doc.querySelectorAll(`.mobishop-page-card[data-element="${element}"]`));
}

function fields(card, key, type) {
  const selector = type ? `input[type="${type}"]` : 'input';
  return Array.from(card.querySelectorAll(selector))
    .filter(input => input.name.endsWith(`[settings][${key}]`));
}

function oneField(card, key, type) {
  const matches = fields(card, key, type);
  expect(matches.length === 1, `Expected one ${key} field in ${card.dataset.element}`);
  const input = matches[0];
  expect(/^layout\[elements\]\[\d+\]\[settings\]\[[a-z_]+\]$/.test(input.name),
    `Unexpected field name in ${card.dataset.element}: ${input.name}`);
  return input;
}

function wrapperOf(input) {
  const wrapper = input.closest('.mobishop-page-field');
  expect(wrapper, `Missing field wrapper for ${input.name}`);
  return wrapper;
}

function edit(dom, node, replacement, insert = false) {
  const location = dom.nodeLocation(node);
  expect(location, 'Captured field has no source location');
  return {
    start: insert ? location.endOffset : location.startOffset,
    end: location.endOffset,
    replacement,
  };
}

function countEdits(dom, card) {
  const input = oneField(card, 'limit');
  const wrapper = wrapperOf(input);
  if (input.type === 'text') {
    expect(input.pattern === COUNT_PATTERN, 'Captured text count uses a different pattern');
    return [];
  }

  expect(input.type === 'number', 'Captured Wishlist count must be a number');
  const updated = input.cloneNode();
  updated.type = 'text';
  for (const attr of ['min', 'max', 'step']) updated.removeAttribute(attr);
  updated.pattern = COUNT_PATTERN;
  updated.placeholder = 'Number or All';
  updated.setAttribute('aria-label', wrapper.querySelector('label')?.textContent.trim() || 'Products count');
  const help = dom.window.document.createElement('small');
  help.textContent = 'Enter a number or All to load more products as customers browse.';
  return [edit(dom, input, updated.outerHTML + help.outerHTML)];
}

function checkboxEdits(dom, card, anchorKey, key, title) {
  const anchor = oneField(card, anchorKey, 'checkbox');
  const prefix = anchor.name.slice(0, -`[${anchorKey}]`.length);
  const name = `${prefix}[${key}]`;
  const existing = fields(card, key);
  if (existing.length) {
    expect(existing.length === 2 && existing.every(input => input.name === name) &&
      existing.some(input => input.type === 'hidden' && input.value === '0') &&
      existing.some(input => input.type === 'checkbox' && input.value === '1'),
    `Malformed existing ${key} checkbox`);
    return [];
  }

  const wrapper = wrapperOf(anchor);
  const clone = wrapper.cloneNode(true);
  expect(!clone.querySelector('[id], [for]') && !clone.id, `Unexpected checkbox label IDs in ${anchorKey}`);
  const label = clone.querySelector(':scope > label');
  const hidden = clone.querySelector('input[type="hidden"]');
  const checkbox = clone.querySelector('input[type="checkbox"]');
  expect(label && hidden && checkbox && hidden.name === anchor.name &&
    hidden.value === '0' && checkbox.name === anchor.name && checkbox.value === '1',
  `Unexpected toggle markup for ${anchorKey}`);

  label.textContent = title;
  hidden.name = checkbox.name = name;
  checkbox.removeAttribute('checked');
  checkbox.checked = false;
  if (checkbox.hasAttribute('aria-label')) checkbox.setAttribute('aria-label', title);
  return [edit(dom, wrapper, '\n' + clone.outerHTML, true)];
}

function patch(html, page) {
  expect(page === 'product' || page === 'wishlist', 'Expected product or wishlist');
  const dom = new JSDOM(html, { includeNodeLocations: true });
  try {
    const doc = dom.window.document;
    const edits = [];
    if (page === 'wishlist') {
      for (const type of WISHLIST_SECTIONS) {
        const recommendations = cards(doc, type);
        expect(recommendations.length > 0, `Captured Wishlist is missing ${type}`);
        for (const card of recommendations) edits.push(...countEdits(dom, card));
      }
    } else {
      const controls = [
        ['product_summary', 'show_sku', 'show_ean', 'Show EAN'],
        ['variations', 'show_size_chart', 'show_quantity', 'Show quantity below color and size'],
      ];
      for (const [element, ...control] of controls) {
        const matches = cards(doc, element);
        expect(matches.length === 1, `Expected one captured Product ${element} card`);
        edits.push(...checkboxEdits(dom, matches[0], ...control));
      }
    }
    return edits.sort((first, second) => second.start - first.start)
      .reduce((source, change) =>
        source.slice(0, change.start) + change.replacement + source.slice(change.end), html);
  } finally {
    dom.window.close();
  }
}

function sha(bytes) {
  return createHash('sha256').update(bytes).digest('hex');
}

function prepare(page, input, output, expectedHash) {
  expect(/^[a-f0-9]{64}$/.test(expectedHash), 'A reviewed source SHA-256 is required');
  expect(path.resolve(input).toLowerCase() !== path.resolve(output).toLowerCase(), 'Use a separate output');
  const raw = fs.readFileSync(input);
  expect(sha(raw) === expectedHash, 'Reviewed capture changed');
  const source = raw.toString('utf8');
  expect(Buffer.from(source, 'utf8').equals(raw), 'Expected a UTF-8 capture');
  const updated = patch(source, page);
  if (fs.existsSync(output)) {
    expect(fs.readFileSync(output, 'utf8') === updated, 'Existing output differs');
  } else {
    fs.mkdirSync(path.dirname(path.resolve(output)), { recursive: true });
    fs.writeFileSync(output, updated, { flag: 'wx' });
  }
  return { page, source_sha256: expectedHash, output_sha256: sha(updated) };
}

module.exports = { COUNT_PATTERN, patch, prepare };
if (require.main === module) {
  try {
    expect(process.argv.length === 6,
      'Usage: node patch-product-wishlist-captured.cjs <product|wishlist> <input.html> <output.html> <source-sha256>');
    console.log(JSON.stringify(prepare(...process.argv.slice(2))));
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
