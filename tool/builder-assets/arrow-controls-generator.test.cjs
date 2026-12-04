/* Local generated-package tests. No browser, server, build or merchant writes. */
'use strict';
const {test} = require('node:test'), assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm'), crypto = require('node:crypto');
const {JSDOM} = require('jsdom');
const generator = require('./prepare-arrow-controls.cjs');
const sourceRoot = process.env.KIDIA_ARROW_SOURCE_ROOT;
const baselinePath = process.env.KIDIA_ARROW_BASELINE;
const contractPath = process.env.KIDIA_ARROW_CONTRACT;
const quickPath = process.env.KIDIA_ARROW_QUICK;
if (![sourceRoot,baselinePath,contractPath,quickPath].every(Boolean)) throw new Error('Set KIDIA_ARROW_SOURCE_ROOT/BASELINE/CONTRACT/QUICK to isolated verified local inputs');
const {sha, once, editorFunction, replaceTemplate, templateBounds} = require(path.join(sourceRoot,'tool/builder-assets/prepare-catalog-grid.cjs'));
const scratch = path.resolve(process.env.KIDIA_ARROW_TEST_SCRATCH || path.resolve(__dirname, '../..'), 'test-artifacts-' + crypto.randomBytes(4).toString('hex'));
fs.mkdirSync(scratch);
const output = path.join(scratch, 'package');
const manifest = generator.prepare(baselinePath,contractPath,quickPath,output,{sourceRoot});
const baseline = generator.resolveBaseline(baselinePath), contract = JSON.parse(fs.readFileSync(contractPath,'utf8'));
const read = name => fs.readFileSync(path.join(output,'staged',name),'utf8');
const home = read(manifest.home), editor = read(manifest.editor), sections = read(manifest.sections), frame = read(manifest.frame);
const sourceEditor = fs.readFileSync(path.join(sourceRoot,'mobishop/admin/assets/home-builder.js'),'utf8');
const sourceSections = fs.readFileSync(path.join(sourceRoot,'mobishop/admin/assets/settings-sections.js'),'utf8');
const plain = value => JSON.parse(JSON.stringify(value));
function preview(source) {
  const marker = source.indexOf("// Mirror the original plugin's build_api_data/build_api_block boundary.");
  const start = source.lastIndexOf('(function (host)',marker), ending = "}(typeof window === 'object' ? window : globalThis));", end = source.indexOf(ending,marker)+ending.length;
  assert(start>=0 && end>start);const context={module:{exports:{}},URL};vm.runInNewContext(source.slice(start,end),context);return context.module.exports;
}
const oldPreview = preview(baseline.texts.frame), newPreview = preview(frame);
function fragment(type,text=home) {
  const pattern = new RegExp('<script\\b[^>]*id="tmpl-mobishop-block-'+type+'"[^>]*>([\\s\\S]*?)<\\/script>');
  const result = pattern.exec(text);assert(result,type);return result[1];
}
test('seven immutable outputs use explicit active fields, pin all baselines, and retain runtime',()=>{
  assert.equal(Object.keys(manifest.outputs).length,7);
  assert.equal(manifest.baseline['index.html'],generator.INDEX_SHA256);
  assert.equal(Object.keys(manifest.baseline).length,7);
  assert.equal(manifest.preview_runtime_prefix,baseline.manifest.preview_runtime_prefix);
  assert.equal(manifest.preview_runtime_pending,true);assert.equal(manifest.native_renderer_changed,false);
  assert.equal(manifest.merchant_state_changed,false);assert.equal(manifest.index_last,true);
  for(const [name,hash] of Object.entries(manifest.outputs))assert.equal(sha(fs.readFileSync(path.join(output,'staged',name))),hash,name);
  for(const key of ['editor','sections','frame','central'])new vm.Script(read(manifest[key]));
});
test('editor changes only the two intended helpers; serialization and all live patches stay exact',()=>{
  let restored=editor;
  for(const name of ['refreshUnifiedProducts','refreshQuickLinkNavigation'])restored=once(restored,editorFunction(sourceEditor,name),editorFunction(baseline.texts.editor,name));
  assert.equal(restored,baseline.texts.editor);
});
test('settings changes only grouping and two intended functions, retaining icon/prefix/category patches',()=>{
  let restored=sections;
  restored=once(restored,editorFunction(sourceSections,'groupArrowControls')+'\n\n','');
  for(const name of ['addHeadings','bootSettingsSections'])restored=once(restored,editorFunction(sourceSections,name),editorFunction(baseline.texts.sections,name));
  assert.equal(restored,baseline.texts.sections);
});
test('Home changes only canonical Product Grid settings and each Quick Links navigation region',()=>{
  const canonical=replaceTemplate(baseline.texts.home,contract);
  let restored=home;
  const prior=fragment('quick_links',canonical), after=fragment('quick_links',home);
  const oldRegion=generator.quickRegion(prior), newRegion=generator.quickRegion(after);
  assert.equal(after.slice(0,newRegion.start),prior.slice(0,oldRegion.start));
  assert.equal(after.slice(newRegion.end),prior.slice(oldRegion.end));
  assert.equal(newRegion.prefix,oldRegion.prefix);
  restored=once(restored,after,after.slice(0,newRegion.start)+oldRegion.html+after.slice(newRegion.end));
  assert.equal(restored,canonical);
  const oldBounds=templateBounds(baseline.texts.home),newBounds=templateBounds(canonical);
  assert.equal(canonical.slice(0,newBounds.start),baseline.texts.home.slice(0,oldBounds.start));
  assert.equal(canonical.slice(newBounds.end),baseline.texts.home.slice(oldBounds.end));
});
test('Quick Links replacement supports multiple template prefixes without duplicating controls or touching items',()=>{
  const old=fragment('quick_links',baseline.texts.home), first=generator.quickRegion(old), next=old.replaceAll(first.prefix,'blocks[__SECOND__]');
  const fixture='<script type="text/html" id="one">'+old+'</script><script type="text/html" id="two">'+next+'</script>';
  const result=generator.replaceQuickTemplates(fixture,fs.readFileSync(quickPath,'utf8'));
  assert.equal(result.count,2);
  const dom=new JSDOM(result.output);
  for(const node of dom.window.document.querySelectorAll('script')){
    const card=new JSDOM(node.textContent);const select=card.window.document.querySelectorAll('[name$="[settings][arrow_position]"]');
    assert.equal(select.length,1);assert.deepEqual([...select[0].options].map(o=>o.value),['sides','top','bottom']);
    assert(select[0].name.startsWith(node.id==='one'?first.prefix:'blocks[__SECOND__]'));
    card.window.close();
  }
  dom.window.close();
});
test('frame, Integrations, CSS and index reverse to exact baselines outside the allowed delta',()=>{
  let restored=frame;
  restored=once(restored,manifest.editor,baseline.names.editor);
  restored=once(restored,manifest.sections,baseline.names.sections);
  restored=once(restored,path.posix.basename(manifest.home,'.html'),path.posix.basename(baseline.names.home,'.html'));
  assert.equal(restored,generator.transformFrame(baseline.texts.frame));
  const css=generator.arrowCss(fs.readFileSync(path.join(sourceRoot,'mobishop/admin/assets/home-builder.css'),'utf8'));
  const html=read(manifest.html), cssBlock='<style data-arrow-controls>\n'+css+'\n</style>\n';
  assert.equal(once(once(html,cssBlock,''),manifest.frame,baseline.names.frame),baseline.texts.html);
  assert.equal(read(manifest.central).replaceAll(manifest.html,baseline.names.html),baseline.texts.central);
  assert.equal(once(read(manifest.review),manifest.central,baseline.names.central),baseline.texts.index);
});
test('preview accepts all three positions, defaults malformed/missing values, and preserves every other field',()=>{
  const defaults=Object.fromEntries(contract.definition.fields.map(field=>[field.key,field.default]));
  for(const type of ['quick_links','product_grid'])for(const position of ['sides','top','bottom',null,[],false,'header']){
    const settings={...defaults,layout:'carousel',show_arrows:false,arrow_style:'rounded',arrow_position:position,arrow_size:27.5,arrow_color:'#123456',arrow_background:'#abcdef',show_dots:true,auto_play:false,loop:false};
    const old=plain(oldPreview.data(type,settings,{})),next=plain(newPreview.data(type,settings,{}));
    assert.equal(next.arrow_position,['sides','top','bottom'].includes(position)?position:'sides');
    delete old.arrow_position;delete next.arrow_position;assert.deepEqual(next,old,type);
  }
  for(const type of ['quick_links','product_grid']){
    const settings={...defaults};delete settings.arrow_position;
    assert.equal(newPreview.data(type,settings,{}).arrow_position,'sides');
  }
  for(const type of ['hero_slider','image_banner','product_carousel','category_grid'])assert.deepEqual(plain(newPreview.data(type,defaults,{})),plain(oldPreview.data(type,defaults,{})),type);
});
function harness(t,type){
  const dom=new JSDOM('<form><div id="mobishop-home-builder">'+fragment(type)+'</div></form>',{runScripts:'outside-only',url:'https://builder.test/'});t.after(()=>dom.window.close());
  const w=dom.window,card=w.document.querySelector('[data-type="'+type+'"]');
  w.eval('var actionChoices={category:[]};'+editorFunction(editor,'refreshUnifiedProducts')+'\n'+editorFunction(editor,'refreshQuickLinkNavigation')+';window.refresh=refreshQuickLinkNavigation;');
  const funcs=['toArray','getBlocks','settingPath','assignSetting','serializeBlocks'].map(n=>editorFunction(editor,n)).join('\n');
  w.eval('window.serialize=(()=>{const builder=document.getElementById("mobishop-home-builder");'+funcs+';return serializeBlocks;})();');
  w.eval('window.restore=(()=>{const root=document.querySelector("form");'+editorFunction(frame,'scalarBooleanCheckboxes')+'\n'+editorFunction(frame,'setHydratedFieldValue')+';return setHydratedFieldValue;})();');
  const input=key=>card.querySelector((key==='show_arrows'?'input[type="checkbox"]':'')+'[name$="[settings]['+key+']"]');
  w.eval(sections);w.document.dispatchEvent(new w.Event('DOMContentLoaded'));w.refresh(card);
  return {w,card,input};
}
for(const type of ['product_grid','quick_links'])test(type+' actual generated controls group once and save/reload top, fractions, colors, explicit off without resetting unrelated fields',t=>{
  const h=harness(t,type), values={layout:'carousel',show_arrows:true,arrow_position:'top',arrow_style:'plain',arrow_size:'27.5',arrow_color:'#123456',arrow_background:'#abcdef'};
  for(const [key,value] of Object.entries(values))h.w.restore(h.input(key),[value]);
  const initial=plain(h.w.serialize()[0]);h.w.refresh(h.card);
  const nodes=['show_arrows','arrow_position','arrow_style','arrow_size','arrow_color','arrow_background'].map(h.input);
  for(let i=0;i<5;i++){h.w.refresh(h.card);h.w.document.dispatchEvent(new h.w.Event('mobishop:cms-page-ready'));}
  assert.deepEqual(plain(h.w.serialize()[0]),initial);
  assert.equal(h.card.querySelectorAll('.mobishop-carousel-arrow-row').length,1);
  nodes.forEach(n=>assert(n.closest('.mobishop-carousel-arrow-row')));
  const next=harness(t,type);
  for(const [key,value] of Object.entries(initial.settings)){
    if(value&&typeof value==='object')continue;
    const matches=next.card.querySelectorAll('[name$="[settings]['+key+']"]');matches.forEach(node=>next.w.restore(node,[value]));
  }
  for(const [key,value] of Object.entries(values))assert.equal(next.w.serialize()[0].settings[key],typeof value==='boolean'?'1':value,key);
  next.w.restore(next.input('show_arrows'),[false]);next.w.refresh(next.card);
  assert(['','0'].includes(next.w.serialize()[0].settings.show_arrows));
  assert.equal(next.w.serialize()[0].settings.arrow_position,'top');
  assert(next.input('arrow_position').closest('.mobishop-builder-field').hidden);
});
function badBaseline(name,mutate){
  const directory=path.join(scratch,name);fs.mkdirSync(path.join(directory,'staged'),{recursive:true});
  const copy=structuredClone(baseline.manifest);
  for(const name of Object.values(baseline.names)){const target=path.join(directory,'staged',name);fs.mkdirSync(path.dirname(target),{recursive:true});fs.copyFileSync(path.join(baselinePath,'staged',name),target);}
  mutate(copy,directory);fs.writeFileSync(path.join(directory,'manifest.json'),JSON.stringify(copy));return directory;
}
test('wrong index, obsolete active pointer, and tampered dependency fail before package output',()=>{
  const cases=[
    ['bad-index',m=>m.after_index_sha256='0'.repeat(64),/Reconcile/],
    ['old-active',m=>m.editor='assets/home-grid-editor-1a4c72c202f9.js',/ENOENT|Baseline pin/],
    ['tampered',(_,d)=>fs.appendFileSync(path.join(d,'staged',baseline.names.sections),'\n// mutation'),/Baseline pin/],
  ];
  for(const [name,change,pattern]of cases){const directory=badBaseline(name,change),destination=path.join(scratch,name+'-out');assert.throws(()=>generator.prepare(directory,contractPath,quickPath,destination,{sourceRoot}),pattern);assert(!fs.existsSync(destination));}
});
test('refuses an existing output rather than overwriting a prepared package',()=>assert.throws(()=>generator.prepare(baselinePath,contractPath,quickPath,output,{sourceRoot}),/immutable output/));
function runtimeFixture(name){
  const directory=path.join(scratch,name);fs.mkdirSync(directory);
  const files={'index.html':'<base href="./">','main.dart.js':'// test fixture only','flutter_bootstrap.js':'__mobishopStartFlutterPreview','test-asset.txt':'test asset','.htaccess':fs.readFileSync(path.join(sourceRoot,'tool/cms-preview.htaccess'))};
  for(const [name,bytes]of Object.entries(files))fs.writeFileSync(path.join(directory,name),bytes);
  const sourceName='lib/cms_preview_main.dart';
  const bundle={outputs:Object.fromEntries(Object.entries(files).map(([name,value])=>[name,{sha256:sha(value),bytes:Buffer.byteLength(value)}])),source_hashes:{[sourceName]:sha(fs.readFileSync(path.join(sourceRoot,sourceName)))},source_unchanged_during_build:true,postprocess_checks:Object.fromEntries(['relative_base','local_canvaskit','deferred_preview_start','main_js_cache_suffix','canvaskit_version_suffix','error_event','htaccess_exact'].map(k=>[k,true]))};
  const inventoryFile=path.join(scratch,name+'-inventory.json');fs.writeFileSync(inventoryFile,JSON.stringify(bundle));
  return {runtime:{directory,inventoryFile,inventorySha256:sha(fs.readFileSync(inventoryFile))},files,bundle,sourceName};
}
test('optional runtime requires reviewed exact inventory and retains the old namespace untouched',()=>{
  const {runtime,files}=runtimeFixture('runtime'),{directory}=runtime,destination=path.join(scratch,'runtime-package');
  const result=generator.prepare(baselinePath,contractPath,quickPath,destination,{sourceRoot,runtime});
  assert.equal(result.preview_runtime_changed,true);assert.notEqual(result.preview_runtime_prefix,baseline.manifest.preview_runtime_prefix);
  assert(Object.keys(result.outputs).every(name=>!name.startsWith(baseline.manifest.preview_runtime_prefix+'/')));
  assert.equal(fs.readFileSync(path.join(directory,'main.dart.js'),'utf8'),files['main.dart.js']);
  fs.appendFileSync(path.join(directory,'main.dart.js'),' changed');
  const rejected=path.join(scratch,'bad-runtime-out');assert.throws(()=>generator.prepare(baselinePath,contractPath,quickPath,rejected,{sourceRoot,runtime}),/inventory\/files differ/);assert(!fs.existsSync(rejected));
});
test('runtime sources reject invalid maps, unsafe paths, malformed hashes and missing/non-file entries',()=>{
  const root=path.join(scratch,'source-validation');fs.mkdirSync(path.join(root,'lib'),{recursive:true});
  fs.writeFileSync(path.join(root,'lib','entry.dart'),'current source');
  const digest=sha('current source');
  generator.verifyRuntimeSources(root,{'lib/entry.dart':digest});
  for(const pins of [null,[],{},'bad'])assert.throws(()=>generator.verifyRuntimeSources(root,pins),/nonempty map/);
  for(const name of ['../entry.dart','lib/../entry.dart','lib\\entry.dart',path.resolve(root,'lib/entry.dart')])assert.throws(()=>generator.verifyRuntimeSources(root,{[name]:digest}),/Unsafe asset path/);
  for(const value of ['',digest.slice(1),'z'.repeat(64),123,null])assert.throws(()=>generator.verifyRuntimeSources(root,{'lib/entry.dart':value}),/Invalid runtime source SHA256/);
  assert.throws(()=>generator.verifyRuntimeSources(root,{'lib/missing.dart':digest}),/ENOENT/);
  assert.throws(()=>generator.verifyRuntimeSources(root,{'lib':digest}),/not a regular file/);
});
test('runtime sources detect changed bytes at the same valid path',()=>{
  const root=path.join(scratch,'source-drift');fs.mkdirSync(root);
  const file=path.join(root,'entry.dart');fs.writeFileSync(file,'before');
  const pins={'entry.dart':sha('before')};generator.verifyRuntimeSources(root,pins);
  fs.writeFileSync(file,'after');assert.throws(()=>generator.verifyRuntimeSources(root,pins),/Runtime source pin mismatch/);
});
test('runtime source validation rejects directory links including in-root and outside-root ancestors',()=>{
  const root=path.join(scratch,'source-links'),outside=path.join(scratch,'outside-source');fs.mkdirSync(path.join(root,'lib'),{recursive:true});fs.mkdirSync(outside);
  for(const directory of [path.join(root,'lib'),outside])fs.writeFileSync(path.join(directory,'entry.dart'),'source');
  const type=process.platform==='win32'?'junction':'dir';
  fs.symlinkSync(path.join(root,'lib'),path.join(root,'inside-link'),type);
  fs.symlinkSync(outside,path.join(root,'outside-link'),type);
  for(const name of ['inside-link/entry.dart','outside-link/entry.dart','outside-link'])assert.throws(()=>generator.verifyRuntimeSources(root,{[name]:sha('source')}),/symlink rejected/);
  assert.throws(()=>generator.verifyRuntimeSources(path.join(root,'inside-link'),{'entry.dart':sha('source')}),/without symlink ancestors/);
  fs.mkdirSync(path.join(outside,'nested'));fs.writeFileSync(path.join(outside,'nested','entry.dart'),'source');
  assert.throws(()=>generator.verifyRuntimeSources(path.join(root,'outside-link','nested'),{'entry.dart':sha('source')}),/without symlink ancestors/);
});
test('runtime source validation rejects a linked file even when its target is inside the root',t=>{
  const root=path.join(scratch,'source-file-link');fs.mkdirSync(root);fs.writeFileSync(path.join(root,'entry.dart'),'source');
  try{fs.symlinkSync(path.join(root,'entry.dart'),path.join(root,'linked.dart'),'file');}catch(error){if(['EPERM','EACCES'].includes(error.code)){t.skip('Host does not allow creating file symlinks; real directory-link cases still run');return;}throw error;}
  assert.throws(()=>generator.verifyRuntimeSources(root,{'linked.dart':sha('source')}),/symlink rejected/);
});
test('prepare rechecks runtime source pins immediately before its first output write',t=>{
  const {runtime,sourceName}=runtimeFixture('runtime-drift'),target=path.resolve(sourceRoot,sourceName),original=fs.readFileSync;
  let sourceReads=0;
  t.mock.method(fs,'readFileSync',function(file,...args){
    const bytes=original.call(this,file,...args);
    if(typeof file==='string' && path.resolve(file)===target && ++sourceReads>1)return Buffer.concat([Buffer.from(bytes),Buffer.from('\n// simulated concurrent source edit')]);
    return bytes;
  });
  const rejected=path.join(scratch,'runtime-source-drift-out');
  assert.throws(()=>generator.prepare(baselinePath,contractPath,quickPath,rejected,{sourceRoot,runtime}),/Runtime source pin mismatch/);
  assert.equal(sourceReads,2);assert(!fs.existsSync(rejected));
});
