'use strict';

const fs = require('node:fs');
const path = require('node:path');

function only(source, pattern, context) {
  const matches = [...source.matchAll(pattern)];
  if (matches.length !== 1) {
    throw new Error(context + ': expected one match, found ' + matches.length);
  }
  return matches[0];
}

function footer(source) {
  const opening = only(
    source,
    /<section\b[^>]*\bdata-chrome-part="footer"[^>]*>/g,
    'Fixed Footer card',
  );
  const tags = /<\/?section\b[^>]*>/g;
  tags.lastIndex = opening.index + opening[0].length;
  let depth = 1;
  for (let tag = tags.exec(source); tag; tag = tags.exec(source)) {
    depth += tag[0].startsWith('</') ? -1 : 1;
    if (depth === 0) {
      return { start: opening.index, end: tags.lastIndex };
    }
  }
  throw new Error('Fixed Footer card was not closed');
}

function insertAt(source, index, addition) {
  return source.slice(0, index) + addition + source.slice(index);
}

function patchCapture(capture, canonical) {
  const canonicalFooter = footer(canonical);
  const markup = canonical.slice(canonicalFooter.start, canonicalFooter.end);
  const saleButton = only(
    markup,
    /<button\b[^>]*\bdata-item="sale"[^>]*>[\s\S]*?<\/button>/g,
    'Canonical Discounts palette item',
  )[0];
  const saleSettings = only(
    markup,
    /<div\b[^>]*\bdata-item-section="sale"[^>]*>[\s\S]*?(?=<div\b[^>]*\bdata-item-section="search"[^>]*>)/g,
    'Canonical Discounts settings',
  )[0];

  const bounds = footer(capture);
  let card = capture.slice(bounds.start, bounds.end);
  if (/\bdata-(?:item|item-section)="sale"|\[sale_(?:label|icon_variant)\]/.test(card)) {
    throw new Error('Capture already contains Discounts footer data');
  }
  const search = only(
    card,
    /<div\b[^>]*\bdata-item-section="search"[^>]*>/g,
    'Captured Footer Search settings',
  );
  card = insertAt(card, search.index, saleSettings);
  const palette = only(
    card,
    /<div class="mobishop-chrome-palette__items">[\s\S]*?<button\b[^>]*\bdata-item="categories"[^>]*>[\s\S]*?<\/button>/g,
    'Captured Footer Categories palette item',
  );
  card = insertAt(card, palette.index + palette[0].length, saleButton);
  return capture.slice(0, bounds.start) + card + capture.slice(bounds.end);
}

function patchChrome(source, canonical) {
  if (/\b(?:sale|discounts):|item === "sale"/.test(source)) {
    throw new Error('Central chrome already contains Discounts handling');
  }
  const additions = [
    [/^        sale: "percent",\r?$/gm, /^        categories: "grid",\r?$/gm],
    [/^    if \(item === "sale"\) \{\r?\n[\s\S]*?^    \}\r?$/gm, /^    if \(item === "share"\)/gm, true],
    [/^      sale: "التخفيضات",\r?$/gm, /^      categories: "الأقسام",\r?$/gm],
    [/^          discounts: "sale",\r?$/gm, /^          catalog: "categories",\r?$/gm],
    [/^        "sale",\r?$/gm, /^      supported = \[\r?\n        "home",\r?\n        "categories",\r?$/gm],
  ];
  const newline = source.includes('\r\n') ? '\r\n' : '\n';
  for (const [fragment, anchor, before] of additions) {
    const addition = only(canonical, fragment, 'Canonical chrome').at(0)
      .trimEnd().replace(/\r?\n/g, newline);
    const match = only(source, anchor, 'Central chrome');
    const position = before ? match.index : match.index + match[0].trimEnd().length;
    source = insertAt(source, position, before ? addition + newline : newline + addition);
  }
  return source;
}

if (require.main === module) {
  const [mode, before, canonical, after] = process.argv.slice(2);
  if (!['capture', 'chrome'].includes(mode) || !before || !after || (mode === 'capture' && !canonical)) {
    throw new Error('Usage: node patch-discounts-footer.cjs capture|chrome BEFORE CANONICAL AFTER');
  }
  const fallback = path.join(__dirname, '../../mobishop/admin/assets/chrome-layout.js');
  const source = fs.readFileSync(before, 'utf8');
  const template = fs.readFileSync(canonical === '-' ? fallback : canonical, 'utf8');
  const output = (mode === 'capture' ? patchCapture : patchChrome)(source, template);
  fs.writeFileSync(after, output, { flag: 'wx' });
}

module.exports = { patchCapture, patchChrome };
