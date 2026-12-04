/* Incremental editor-only update; keeps the deployed Catalog/native renderer. */
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const {sha, once, editorFunction} = require('./prepare-catalog-grid.cjs');

function prepare(baselinePackage, settingsReference, outputDirectory) {
  const before = JSON.parse(fs.readFileSync(path.join(baselinePackage, 'manifest.json'), 'utf8'));
  const reviewedIndexes = new Set([
    '6d2ea4b2e2fea7413772fa24a8e7c648e772448200e0ac9bc777cd9c79b7b8ec',
    'c23e2e8a65b9423ceb18a270a02e45ae03983f8987e06697785dbd979b0d04a2',
  ]);
  if (!reviewedIndexes.has(before.after_index_sha256)) throw new Error('Reconcile the active builder before changing its editor');
  const files = {}, pins = {};
  const select = pattern => {
    const names = Object.keys(before.outputs).filter(name => pattern.test(name));
    if (names.length !== 1) throw new Error('Ambiguous active asset: ' + pattern);
    return names[0];
  };
  const read = name => {
    if (path.isAbsolute(name) || name.split(/[\\/]/).includes('..')) throw new Error('Unsafe baseline asset name');
    const bytes = fs.readFileSync(path.join(baselinePackage, 'staged', name));
    if (sha(bytes) !== before.outputs[name]) throw new Error('Baseline changed: ' + name);
    pins[name === before.review ? 'index.html' : name] = sha(bytes);
    return bytes.toString('utf8');
  };
  const emit = (prefix, extension, value) => {
    const name = prefix + sha(value).slice(0, 12) + extension;
    files[name] = Buffer.from(value); return name;
  };
  const current = {
    editor: select(/\/home-catalog-grid-[^/]+\.js$/),
    frame: select(/\/screen-frame-catalog-grid-[^/]+\.js$/),
    frameHtml: select(/^screen-frame-(?:catalog-grid|integrations)-[^/]+\.html$/),
    central: select(/\/original-central-(?:catalog-grid|integrations)-[^/]+\.js$/),
  };
  const root = path.resolve(__dirname, '../..');
  const intendedEditor = fs.readFileSync(path.join(root, 'mobishop/admin/assets/home-builder.js'), 'utf8');
  let editor = read(current.editor);
  editor = once(editor, editorFunction(editor, 'refreshUnifiedProducts'), editorFunction(intendedEditor, 'refreshUnifiedProducts'));
  const nextEditor = emit('assets/home-grid-editor-', '.js', editor);

  let sections = fs.readFileSync(settingsReference, 'utf8');
  const sectionsPath = 'assets/customize-settings-sections-20261023.js';
  if (sha(sections) !== '98255be3d4c4450960c169d1a1e5a060c1fbf6c29119ac725552a070d74ba636') throw new Error('Settings source differs from the verified live hash');
  pins[sectionsPath] = sha(sections);
  const intendedSections = fs.readFileSync(path.join(root, 'mobishop/admin/assets/settings-sections.js'), 'utf8');
  for (const name of ['addHeadings', 'buildProductIconPanel']) sections = once(sections, editorFunction(sections, name), editorFunction(intendedSections, name));
  const nextSections = emit('assets/settings-grid-editor-', '.js', sections);

  let frame = read(current.frame);
  frame = once(frame, current.editor, nextEditor);
  frame = once(frame, sectionsPath, nextSections);
  frame = once(frame, 'value:String(item.id),label:categoryLabel(item)', 'value:String(item.id),label:categoryLabel(item),parent:item.parent');
  const nextFrame = emit('assets/screen-frame-grid-editor-', '.js', frame);
  let html = read(current.frameHtml);
  html = once(html, current.frame, nextFrame);
  const css = fs.readFileSync(path.join(root, 'mobishop/admin/assets/home-builder.css'), 'utf8');
  const cssStart = css.indexOf('.mobishop-product-icon-panel > .mobishop-settings-section-title .mobishop-product-icon-field {');
  const cssEnd = css.indexOf('\n.mobishop-product-icon-panel__body {', cssStart);
  if (cssStart < 0 || cssEnd < cssStart) throw new Error('Missing shared header rules');
  const pageCss = fs.readFileSync(path.join(root, 'mobishop/admin/assets/admin-theme.css'), 'utf8');
  const pageStart = pageCss.indexOf('.mobishop-page-builder :is([data-element="product_grid"], [data-element="wishlist_grid"]) .mobishop-product-icon-panel > .mobishop-settings-section-title .mobishop-product-icon-field {');
  const pageEnd = pageCss.indexOf('\n.mobishop-page-builder :is([data-element="product_grid"], [data-element="wishlist_grid"]) .mobishop-product-icon-panel__body {', pageStart);
  if (pageStart < 0 || pageEnd < pageStart) throw new Error('Missing Catalog header rules');
  html = once(html, '</head>', '<style data-grid-editor-compact>\n' + css.slice(cssStart, cssEnd) + '\n' + pageCss.slice(pageStart, pageEnd) + '\n</style>\n</head>');
  const nextHtml = emit('screen-frame-grid-editor-', '.html', html);
  let central = read(current.central);
  if (central.split(current.frameHtml).length !== 3) throw new Error('Both editor frame references must match');
  central = central.replaceAll(current.frameHtml, nextHtml);
  const nextCentral = emit('assets/original-central-grid-editor-', '.js', central);
  const index = once(read(before.review), current.central, nextCentral);
  const review = emit('index-grid-editor-', '-review.html', index);
  if (fs.existsSync(outputDirectory)) throw new Error('Use a new immutable package directory');
  for (const [name, bytes] of Object.entries(files)) {
    const target = path.join(outputDirectory, 'staged', name);
    fs.mkdirSync(path.dirname(target), {recursive:true}); fs.writeFileSync(target, bytes);
  }
  const manifest = {protocol:1, review, after_index_sha256:sha(index), baseline:pins,
    outputs:Object.fromEntries(Object.entries(files).map(([name, bytes]) => [name, sha(bytes)])),
    index_last:true, merchant_state_changed:false, native_renderer_changed:false,
    editor:nextEditor, frame:nextFrame, sections:nextSections,
    preview_runtime_prefix:before.preview_runtime_prefix, source_publication:131};
  fs.writeFileSync(path.join(outputDirectory, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n');
  return manifest;
}
module.exports = {prepare};
if (require.main === module) {
  if (process.argv.length !== 5) throw new Error('Usage: node prepare-grid-editor-followup.cjs verified-v2-package verified-settings-source new-output');
  const manifest = prepare(...process.argv.slice(2));
  console.log(JSON.stringify({review:manifest.review, files:Object.keys(manifest.outputs).length, index_sha256:manifest.after_index_sha256}));
}
