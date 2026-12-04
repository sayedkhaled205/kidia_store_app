/* Incremental immutable Arrow controls package. Generates files; never deploys. */
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const {JSDOM} = require('jsdom');
const sha = value => crypto.createHash('sha256').update(value).digest('hex');
const INDEX_SHA256 = 'c0efc807dc7eb27c37b0b8b2a3bdae76740fda09c602f3ae090a60810eb65103';
const PINS = Object.freeze({
  editor: 'a850eea2151690f526eb84a0772e386aaaa9a00950f9c77e74815346b6c90102',
  sections: 'd52d4f17915754f2defbda43b065621bbe6681221f166ffcb766f6fa98ece373',
  frame: 'a111a39eda0839ca2764e6b95eec9d33ef5e75f06b21e8c6b730c1b35bfb47a8',
  home: '46dcc8d8f0e35eed7cd0ea2a2c9eb4cfbbd64c7b326359c1ba621d375d4d64e2',
  html: '2ff6d87a4e4b970e7e39b359c693823b0f46a7d48dace469f06efeb99d13db59',
  central: '192a7c3621e1e6d0907fa7dde7e647344e5df89e9e9b72a0d5cc08fa88d75208',
});
function safeName(name) {
  if (typeof name !== 'string' || !name || name.includes('\\') || path.isAbsolute(name) || name.split('/').some(x => x === '..' || x === '.' || !x) || /[:?#\0]/.test(name)) throw new Error('Unsafe asset path');
  return name;
}
function once(source, before, after) {
  if (!before || source.split(before).length !== 2) throw new Error('Expected one anchor: ' + String(before).slice(0, 80));
  return source.replace(before, after);
}
function resolveBaseline(directory) {
  const manifest = JSON.parse(fs.readFileSync(path.join(directory, 'manifest.json'), 'utf8'));
  if (manifest.after_index_sha256 !== INDEX_SHA256) throw new Error('Reconcile the active PR493 baseline before packaging');
  const names = {}, texts = {}, pins = {};
  function read(key, name, expected) {
    safeName(name);
    const bytes = fs.readFileSync(path.join(directory, 'staged', name));
    if (manifest.outputs[name] !== expected || sha(bytes) !== expected) throw new Error('Baseline pin mismatch: ' + key);
    names[key] = name; texts[key] = bytes.toString('utf8'); pins[key === 'index' ? 'index.html' : name] = expected;
    return texts[key];
  }
  read('index', manifest.review, INDEX_SHA256);
  // The manifest carries obsolete outputs. Only the explicitly active identities
  // and their verified references select files; never choose by output-name regex.
  for (const key of ['editor', 'sections', 'frame', 'home']) read(key, manifest[key], PINS[key]);
  const centralRefs = [...texts.index.matchAll(/\bsrc=["'](?:\.\/)?(assets\/original-central-[^?"'<>\s]+\.js)(?:\?[^"']*)?["']/g)].map(m => m[1]);
  if (centralRefs.length !== 1) throw new Error('Expected one active central script reference');
  read('central', centralRefs[0], PINS.central);
  const frameRefs = [...texts.central.matchAll(/screen-frame-[^"'/?<>\s]+\.html/g)].map(m => m[0]);
  if (frameRefs.length !== 2 || frameRefs[0] !== frameRefs[1]) throw new Error('Both central frame references must match');
  read('html', frameRefs[0], PINS.html);
  if (texts.html.split(names.frame).length !== 2 || texts.frame.split(names.editor).length !== 2 || texts.frame.split(names.sections).length !== 2 || texts.frame.split(path.posix.basename(names.home, '.html')).length !== 2) throw new Error('Active dependency chain changed');
  const runtime = safeName(manifest.preview_runtime_prefix);
  if (!runtime.startsWith('assets/flutter-preview-') || texts.central.split(runtime).length !== 3) throw new Error('Preview runtime references changed');
  return {manifest, names, texts, pins};
}
function quickRegion(markup) {
  const dom = new JSDOM(markup, {includeNodeLocations:true});
  try {
    const regions = dom.window.document.querySelectorAll('[data-quick-carousel-controls]');
    if (regions.length !== 1) throw new Error('Expected one Quick Links navigation region');
    const region = regions[0], loc = dom.nodeLocation(region);
    const prefixes = new Set([...region.querySelectorAll('[name]')].map(node => node.name.match(/^blocks\[[^\]]+\]/)?.[0]));
    if (!loc?.endTag || prefixes.size !== 1 || prefixes.has(undefined)) throw new Error('Quick Links field prefix changed');
    return {start:loc.startOffset, end:loc.endOffset, prefix:[...prefixes][0], html:markup.slice(loc.startOffset, loc.endOffset)};
  } finally { dom.window.close(); }
}
function replaceQuickTemplates(source, markup) {
  const replacement = quickRegion(markup);
  const expected = (source.match(/\bdata-quick-carousel-controls\b/g) || []).length;
  let count = 0;
  const output = source.replace(/(<script\b[^>]*type=["']text\/html["'][^>]*>)([\s\S]*?)(<\/script>)/g, (whole, open, body, close) => {
    if (!body.includes('data-quick-carousel-controls')) return whole;
    if (!/data-type=["']quick_links["']/.test(body)) throw new Error('Navigation region outside Quick Links template');
    const old = quickRegion(body); count++;
    return open + body.slice(0, old.start) + replacement.html.replaceAll(replacement.prefix, old.prefix) + body.slice(old.end) + close;
  });
  if (!expected || count !== expected) throw new Error('Unaccounted Quick Links navigation regions');
  return {output, count};
}
function transformFrame(source) {
  // data() already copies arbitrary text settings. No new serializer/map needed.
  source = once(source, "    if (type === 'quick_links') {", "    if (type === 'quick_links') {\n      if (!['sides', 'top', 'bottom'].includes(result.arrow_position)) result.arrow_position = 'sides';");
  return once(source,
    "result.arrow_position = ['sides','bottom'].includes(settings.arrow_position) ? settings.arrow_position : 'sides';",
    "result.arrow_position = ['sides','top','bottom'].includes(settings.arrow_position) ? settings.arrow_position : 'sides';");
}
function arrowCss(source) {
  const start = source.indexOf('.mobishop-builder-settings-content .mobishop-carousel-arrow-row {');
  const end = source.indexOf('\n.mobishop-home-product-grid-compact .mobishop-builder-essentials {', start);
  if (start < 0 || end < start || source.indexOf('.mobishop-builder-settings-content .mobishop-carousel-arrow-row {', start + 1) !== source.lastIndexOf('.mobishop-builder-settings-content .mobishop-carousel-arrow-row {')) throw new Error('Arrow CSS boundaries changed');
  const block = source.slice(start, end);
  if (!block.includes('@media (max-width: 782px)') || block.includes('.mobishop-home-product-grid-compact')) throw new Error('Arrow CSS scope changed');
  return block;
}
function verifyRuntimeSources(sourceRoot, pins) {
  if (!pins || typeof pins !== 'object' || Array.isArray(pins) || !Object.keys(pins).length) throw new Error('Runtime source pins must be a nonempty map');
  const root = path.resolve(sourceRoot), rootStat = fs.lstatSync(root);
  if (rootStat.isSymbolicLink() || !rootStat.isDirectory() || path.relative(root, fs.realpathSync(root)) !== '') throw new Error('Runtime source root must be a real directory without symlink ancestors');
  for (const [name, expected] of Object.entries(pins)) {
    safeName(name);
    if (typeof expected !== 'string' || !/^[a-f0-9]{64}$/i.test(expected)) throw new Error('Invalid runtime source SHA256: ' + name);
    const target = path.resolve(root, name), relative = path.relative(root, target);
    if (!relative || relative === '..' || relative.startsWith('..' + path.sep) || path.isAbsolute(relative)) throw new Error('Runtime source escaped root: ' + name);
    let current = root;
    const parts = name.split('/');
    for (let index = 0; index < parts.length; index++) {
      current = path.join(current, parts[index]);
      const stat = fs.lstatSync(current);
      if (stat.isSymbolicLink()) throw new Error('Runtime source symlink rejected: ' + name);
      if (index === parts.length - 1 ? !stat.isFile() : !stat.isDirectory()) throw new Error('Runtime source is not a regular file/path: ' + name);
    }
    const realRelative = path.relative(root, fs.realpathSync(target));
    if (!realRelative || realRelative === '..' || realRelative.startsWith('..' + path.sep) || path.isAbsolute(realRelative)) throw new Error('Runtime source escaped root: ' + name);
    if (sha(fs.readFileSync(target)) !== expected.toLowerCase()) throw new Error('Runtime source pin mismatch: ' + name);
  }
}
function loadRuntime(runtime, sourceRoot, oldPrefix) {
  if (!runtime) return null;
  if (!runtime.directory || !runtime.inventoryFile || !/^[a-f0-9]{64}$/.test(runtime.inventorySha256 || '')) throw new Error('Reviewed runtime inventory and SHA256 required');
  const inventoryBytes = fs.readFileSync(runtime.inventoryFile);
  if (sha(inventoryBytes) !== runtime.inventorySha256) throw new Error('Runtime inventory pin mismatch');
  const bundle = JSON.parse(inventoryBytes), inventory = bundle.outputs;
  if (!inventory || Array.isArray(inventory) || typeof inventory !== 'object') throw new Error('Runtime outputs must map relative paths to {sha256,bytes}');
  const requiredChecks = ['relative_base','local_canvaskit','deferred_preview_start','main_js_cache_suffix','canvaskit_version_suffix','error_event','htaccess_exact'];
  if (bundle.source_unchanged_during_build !== true || !bundle.source_hashes || !Object.keys(bundle.source_hashes).length || requiredChecks.some(key => bundle.postprocess_checks?.[key] !== true)) throw new Error('Runtime build/postprocess checks are incomplete');
  verifyRuntimeSources(sourceRoot, bundle.source_hashes);
  const files = {};
  function walk(relative = '') {
    for (const entry of fs.readdirSync(path.join(runtime.directory, relative), {withFileTypes:true})) {
      if (entry.isSymbolicLink()) throw new Error('Runtime symlink rejected');
      const name = safeName(relative + entry.name);
      if (entry.isDirectory()) walk(name + '/');
      else if (entry.isFile()) files[name] = fs.readFileSync(path.join(runtime.directory, name));
      else throw new Error('Non-file runtime entry rejected');
    }
  }
  walk();
  const names = Object.keys(files).sort();
  if (JSON.stringify(names) !== JSON.stringify(Object.keys(inventory).sort()) || names.some(name => sha(files[name]) !== inventory[name]?.sha256 || files[name].length !== inventory[name]?.bytes)) throw new Error('Runtime inventory/files differ');
  for (const name of ['index.html','main.dart.js','flutter_bootstrap.js','.htaccess']) if (!files[name]) throw new Error('Missing prepared runtime file: ' + name);
  if (!files['index.html'].includes(Buffer.from('<base href="./">')) || !files['flutter_bootstrap.js'].includes(Buffer.from('__mobishopStartFlutterPreview')) || !files['.htaccess'].equals(fs.readFileSync(path.join(sourceRoot,'tool/cms-preview.htaccess')))) throw new Error('Runtime is not a prepared CMS preview');
  const prefix = 'assets/flutter-preview-arrow-controls-' + sha(JSON.stringify(Object.fromEntries(names.map(name => [name, inventory[name]])))).slice(0,12);
  if (prefix === oldPrefix) throw new Error('Runtime must use a new namespace');
  return {files, prefix, inventorySha256:runtime.inventorySha256, sourcePins:bundle.source_hashes};
}
function prepare(baselinePackage, contractFile, quickMarkupFile, outputDirectory, options = {}) {
  if (fs.existsSync(outputDirectory)) throw new Error('Use a new immutable output directory');
  const sourceRoot = options.sourceRoot || path.resolve(__dirname, '../..');
  const {replaceTemplate, editorFunction} = require(path.join(sourceRoot, 'tool/builder-assets/prepare-catalog-grid.cjs'));
  const baseline = resolveBaseline(baselinePackage), {manifest:before, names, texts, pins} = baseline;
  const inputs = {}, sourcePins = {};
  function input(name) {const file = path.join(sourceRoot, name), bytes = fs.readFileSync(file); inputs[file] = bytes; sourcePins[name] = sha(bytes); return bytes.toString('utf8');}
  const editorSource = input('mobishop/admin/assets/home-builder.js');
  const sectionsSource = input('mobishop/admin/assets/settings-sections.js');
  const cssSource = input('mobishop/admin/assets/home-builder.css');
  const contractBytes = fs.readFileSync(contractFile), quickBytes = fs.readFileSync(quickMarkupFile), contract = JSON.parse(contractBytes);
  const oldFields = /const catalogGridFields = (\[[^\n]+\]);/.exec(texts.frame);
  if (contract.definition?.id !== 'product_grid' || contract.catalog_fields?.length !== 58 || !oldFields || JSON.stringify(contract.catalog_fields) !== oldFields[1]) throw new Error('Canonical Catalog fields changed beyond Arrow scope');
  const positions = contract.definition.fields.find(field => field.key === 'arrow_position');
  if (JSON.stringify(Object.keys(positions?.options || {})) !== '["sides","top","bottom"]') throw new Error('Export current PHP Arrow controls first');
  const quickDom = new JSDOM(quickBytes.toString('utf8'));
  try {if (JSON.stringify([...quickDom.window.document.querySelectorAll('[name$="[settings][arrow_position]"] option')].map(o => o.value)) !== '["sides","top","bottom"]') throw new Error('Export current Quick Links navigation markup first');} finally {quickDom.window.close();}
  const files = {};
  function emit(prefix, suffix, value) {const bytes = Buffer.from(value), name = prefix + sha(bytes).slice(0,12) + suffix; files[name] = bytes; return name;}
  const quick = replaceQuickTemplates(replaceTemplate(texts.home, contract), quickBytes.toString('utf8'));
  const home = emit(path.posix.dirname(names.home) + '/home-arrow-controls-', '.html', quick.output);
  let editor = texts.editor;
  for (const name of ['refreshUnifiedProducts','refreshQuickLinkNavigation']) editor = once(editor, editorFunction(editor, name), editorFunction(editorSource, name));
  const nextEditor = emit('assets/home-arrow-controls-', '.js', editor);
  let sections = texts.sections;
  if (/function groupArrowControls\(/.test(sections)) throw new Error('Arrow grouping is already present; reconcile baseline');
  for (const name of ['addHeadings','bootSettingsSections']) sections = once(sections, editorFunction(sections, name), editorFunction(sectionsSource, name));
  const anchor = editorFunction(sections, 'compactHomeProductGrid');
  sections = once(sections, anchor, editorFunction(sectionsSource, 'groupArrowControls') + '\n\n' + anchor);
  const nextSections = emit('assets/settings-arrow-controls-', '.js', sections);
  let frame = transformFrame(texts.frame);
  frame = once(frame, names.editor, nextEditor);
  frame = once(frame, names.sections, nextSections);
  frame = once(frame, path.posix.basename(names.home, '.html'), path.posix.basename(home, '.html'));
  const nextFrame = emit('assets/screen-frame-arrow-controls-', '.js', frame);
  let html = once(texts.html, names.frame, nextFrame);
  html = once(html, '</head>', '<style data-arrow-controls>\n' + arrowCss(cssSource) + '\n</style>\n</head>');
  const nextHtml = emit('screen-frame-arrow-controls-', '.html', html);
  let central = texts.central.replaceAll(names.html, nextHtml);
  const runtime = loadRuntime(options.runtime, sourceRoot, before.preview_runtime_prefix);
  if (runtime) {
    central = central.replaceAll(before.preview_runtime_prefix, runtime.prefix);
    for (const [name, bytes] of Object.entries(runtime.files)) files[runtime.prefix + '/' + name] = bytes;
  }
  const nextCentral = emit('assets/original-central-arrow-controls-', '.js', central);
  const index = once(texts.index, names.central, nextCentral);
  const review = emit('index-arrow-controls-', '-review.html', index);
  // Do not silently package half of a concurrent local edit.
  for (const [file, bytes] of Object.entries(inputs)) if (!fs.readFileSync(file).equals(bytes)) throw new Error('Source changed while packaging: ' + file);
  if (!fs.readFileSync(contractFile).equals(contractBytes) || !fs.readFileSync(quickMarkupFile).equals(quickBytes)) throw new Error('Export input changed while packaging');
  const manifest = {protocol:1, review, after_index_sha256:sha(index), baseline:pins,
    outputs:Object.fromEntries(Object.entries(files).map(([name, bytes]) => [name, sha(bytes)])),
    index_last:true, merchant_state_changed:false, native_renderer_changed:!!runtime,
    editor:nextEditor, sections:nextSections, frame:nextFrame, home, html:nextHtml, central:nextCentral,
    quick_links_templates:quick.count, canonical_catalog_fields:58,
    preview_runtime_prefix:runtime?.prefix || before.preview_runtime_prefix,
    preview_runtime_changed:!!runtime, preview_runtime_pending:!runtime,
    runtime_inventory_sha256:runtime?.inventorySha256 || null,
    cms_source_pins:runtime?.sourcePins || null,
    source_publication:before.source_publication,
    contract_sha256:sha(contractBytes), quick_markup_sha256:sha(quickBytes), local_source_pins:sourcePins};
  // Runtime files may have taken time to read: reject any source drift before
  // creating even the first output directory, not only when loading metadata.
  if (runtime) verifyRuntimeSources(sourceRoot, runtime.sourcePins);
  for (const [name, bytes] of Object.entries(files)) {safeName(name); const file = path.join(outputDirectory, 'staged', name); fs.mkdirSync(path.dirname(file), {recursive:true}); fs.writeFileSync(file, bytes, {flag:'wx'});}
  fs.writeFileSync(path.join(outputDirectory, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n', {flag:'wx'});
  return manifest;
}
module.exports = {INDEX_SHA256, PINS, resolveBaseline, quickRegion, replaceQuickTemplates, transformFrame, arrowCss, verifyRuntimeSources, loadRuntime, prepare};
if (require.main === module) {
  if (![6,7].includes(process.argv.length)) throw new Error('Usage: node prepare-arrow-controls.cjs baseline-package exported-catalog.json quick-markup.html new-output [options.json]');
  const args = process.argv.slice(2), options = args[4] ? JSON.parse(fs.readFileSync(args[4], 'utf8')) : {};
  const result = prepare(...args.slice(0,4), options);
  console.log(JSON.stringify({review:result.review, files:Object.keys(result.outputs).length, index_sha256:result.after_index_sha256, runtime_pending:result.preview_runtime_pending}));
}
