/* Build-time reuse of the canonical PHP Product Grid controls. No live writes. */
'use strict';
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const {JSDOM} = require('jsdom');
const sha = value => crypto.createHash('sha256').update(value).digest('hex');
function once(source, before, after) {
  if (source.split(before).length !== 2) throw new Error('Expected one source anchor: ' + before.slice(0, 100));
  return source.replace(before, after);
}
function editorFunction(source, name) {
  const found=new RegExp('^([ \\t]*)function '+name+'\\(','m').exec(source);
  if(!found)throw new Error('Missing editor function: '+name);
  const end=source.indexOf('\n'+found[1]+'}',found.index);
  if(end<0)throw new Error('Missing editor function end: '+name);
  return source.slice(found.index,end+found[1].length+3);
}
function transformHomeEditor(source, intendedSource) {
  // The live editor contains save, selection and validation fixes that are not
  // all in the plugin asset. Replace only the intended Product Grid helper.
  return once(source,editorFunction(source,'refreshUnifiedProducts'),editorFunction(intendedSource,'refreshUnifiedProducts'));
}
function selectAsset(outputs, pattern) {
  const names = Object.keys(outputs).filter(name => pattern.test(name));
  if (names.length !== 1) throw new Error('Ambiguous baseline asset: ' + pattern);
  return names[0];
}
function templateBounds(source) {
  const anchor = '<script type="text/html" id="tmpl-mobishop-block-product_grid">';
  const start = source.indexOf(anchor), content = start + anchor.length;
  const end = source.indexOf('</script>', content);
  if (start < 0 || end < content || source.indexOf(anchor,content) >= 0) throw new Error('Product Grid template boundary changed');
  return {start:content,end};
}
function replaceTemplate(source, contract) {
  const bounds=templateBounds(source), fragment=source.slice(bounds.start,bounds.end);
  const dom=new JSDOM(fragment,{includeNodeLocations:true});
  const card=dom.window.document.querySelector('.mobishop-builder-block[data-type="product_grid"]');
  const contents=card && card.querySelectorAll('.mobishop-builder-settings-content');
  if(!contents || contents.length!==1)throw new Error('Expected original Home settings container');
  const location=dom.nodeLocation(contents[0]);
  const sourceControl=card.querySelector('[name$="[settings][source]"]');
  const prefix=sourceControl && sourceControl.name.match(/^blocks\[([^\]]+)\]/)?.[0];
  if(!prefix || !location?.endTag)throw new Error('Original Home field names or container changed');
  const legacy={margin_horizontal:'0',block_radius:'0',content_scale:'100',block_background:''};
  for(const key of Object.keys(legacy)) {
    const nodes=card.querySelectorAll('[name$="[settings]['+key+']"]');
    if(nodes.length>1 || (nodes.length===1 && !contents[0].contains(nodes[0])))throw new Error('Duplicate/outside legacy control: '+key);
    if(nodes.length)legacy[key]=nodes[0].getAttribute('value') || '';
  }
  const rendered=new JSDOM(contract.controls);
  if(rendered.window.document.querySelector('[name$="[share_style_across_app]"]'))throw new Error('Global sharing must stay in Catalog');
  const prefixes=new Set([...rendered.window.document.querySelectorAll('[name]')].map(node=>node.name.match(/^blocks\[[^\]]+\]/)?.[0]));
  if(prefixes.size!==1 || prefixes.has(undefined))throw new Error('Canonical controls have inconsistent names');
  const originalPrefix=[...prefixes][0];
  let controls=contract.controls.replaceAll(originalPrefix,prefix);
  const escape=value=>String(value).replaceAll('&','&amp;').replaceAll('"','&quot;').replaceAll('<','&lt;').replaceAll('>','&gt;');
  controls+='\n'+Object.entries(legacy).map(([key,value])=>'<input type="hidden" data-catalog-legacy="'+key+'" name="'+prefix+'[settings]['+key+']" value="'+escape(value)+'">').join('\n')+'\n';
  const output=fragment.slice(0,location.startTag.endOffset)+controls+fragment.slice(location.endTag.startOffset);
  dom.window.close();rendered.window.close();
  return source.slice(0,bounds.start)+output+source.slice(bounds.end);
}
function previewSpec(contract) {
  if(contract.definition?.id!=='product_grid' || contract.catalog_fields?.length!==58)throw new Error('Canonical Product Grid contract is incomplete');
  const fields={};
  for(const field of contract.catalog_fields) {
    if(field.key==='share_style_across_app' || fields[field.key])throw new Error('Duplicate/global Catalog field');
    const rule={type:field.type};
    if(field.type==='number'){rule.min=field.min;rule.max=field.max;}
    if(['select','product_position'].includes(field.type))rule.options=Object.keys(field.options);
    if(!['number','checkbox','select','product_position','text','color'].includes(field.type))throw new Error('Unsupported Catalog type');
    fields[field.key]=rule;
  }
  const ranges=Object.fromEntries(contract.definition.fields.filter(field=>field.type==='number').map(field=>[field.key,[field.default,field.min,field.max]]));
  return {fields,ranges};
}
function transformPreview(source,contract) {
  const spec=previewSpec(contract);
  const helper=`  // Generated from the same PHP Product Grid definition used by both editors.
  const catalogGridFields = ${JSON.stringify(contract.catalog_fields)};
  host.KidiaCatalogGridFields = catalogGridFields;
  const catalogGridRanges = ${JSON.stringify(spec.ranges)};
  function catalogGridSettings(settings) {
    const output = {};
    for (const field of catalogGridFields) {
      const key = field.key;
      if (!Object.prototype.hasOwnProperty.call(settings, key)) return null;
      let value = settings[key];
      if (field.type === 'number') {
        if (!['number','string'].includes(typeof value) || (typeof value === 'string' && !/^-?(?:\\d+(?:\\.\\d+)?|\\.\\d+)$/.test(value)) || !Number.isFinite(Number(value))) return null;
        value = Number(value);
        if (value < field.min || value > field.max) return null;
      } else if (field.type === 'checkbox') {
        if ([true,1,'1'].includes(value)) value = true;
        else if ([false,0,'0',''].includes(value)) value = false;
        else return null;
      } else if (field.type === 'select' || field.type === 'product_position') {
        if (typeof value !== 'string' || !Object.prototype.hasOwnProperty.call(field.options, value)) return null;
      } else if (field.type === 'color') {
        if (typeof value !== 'string' || ![4,7].includes(value.length) || !/^#(?:[a-fA-F0-9]{3}|[a-fA-F0-9]{6})$/.test(value)) return null;
      } else if (typeof value !== 'string') return null;
      output[key] = value;
    }
    return output;
  }

`;
  source=once(source,'  function data(type, settings, catalog) {',helper+'  function data(type, settings, catalog) {');
  source=once(source,'    Object.entries(ranges[type] || {}).forEach(function ([key, rule]) {',`    const hasCatalogGrid = type === 'product_grid' && Object.prototype.hasOwnProperty.call(settings, 'products_per_page');
    const activeRanges = hasCatalogGrid ? Object.assign({}, ranges.product_grid, catalogGridRanges) : (ranges[type] || {});
    Object.entries(activeRanges).forEach(function ([key, rule]) {`);
  source=once(source,"    const previous = settings.presentation && typeof settings.presentation === 'object' ? settings.presentation : {};",`    if (hasCatalogGrid) {
      const canonical = catalogGridSettings(settings);
      if (canonical) result.catalog_settings = canonical;
      else delete result.catalog_settings; // Invalid/incomplete editor state never invents a saved Catalog map.
    }
    const previous = settings.presentation && typeof settings.presentation === 'object' ? settings.presentation : {};`);
  return source;
}
function transformSharedControls(source) {
  source=once(source,'    return {known:true, enabled:boolean(grid && grid.settings && grid.settings.share_style_across_app)};',`    const settings = grid && grid.settings && !Array.isArray(grid.settings) ? Object.assign({}, grid.settings) : {};
    return {known:true, enabled:boolean(settings.share_style_across_app), settings};`);
  source=once(source,"    return {known:true, enabled:prefix ? boolean(entries.get(prefix+'[settings][share_style_across_app]')) : false};",`    const settings = {};
    if (prefix) {
      const fieldPrefix = prefix + '[settings][';
      for (const [name, value] of entries) {
        if (typeof name === 'string' && name.startsWith(fieldPrefix) && /^[a-zA-Z0-9_]+\\]$/.test(name.slice(fieldPrefix.length))) settings[name.slice(fieldPrefix.length, -1)] = value;
      }
    }
    return {known:true, enabled:boolean(settings.share_style_across_app), settings};`);
  return once(source,"      const shared = status && status.known === true && status.enabled === true;",`      if (card.dataset.type === 'product_grid' && card.querySelector('[name$="[settings][products_per_page]"]')) {
        card.classList.remove('kidia-shared-card-active');
        card.querySelectorAll('.kidia-shared-card-appearance,.kidia-shared-card-invalid').forEach(field => field.classList.remove('kidia-shared-card-appearance', 'kidia-shared-card-invalid'));
        card.querySelector('[data-kidia-home-card-sharing]')?.remove();
        return;
      }
      const shared = status && status.known === true && status.enabled === true;`);
}
function transformHydration(source) {
  // A template brand default is only for a new block. Once an actual saved
  // outline value is assigned, earlier controls' change events must not replace it.
  source=once(source,'  function setHydratedFieldValue(field, values) {',`  function setHydratedFieldValue(field, values) {
    if (String(field.name || '').endsWith('[card_outline_color]')) delete field.dataset.outlineBrandDefault;`);
  // Validate every legacy section before inserting any controls. New controls
  // use the saved Catalog values already loaded by the existing shell.
  const marker = '      const builderList = root.querySelector(\'#mobishop-home-builder\');';
  source=once(source,marker,`      blocks = blocks.map(block => {
        if (block && block.type === 'product_grid') {
          return Object.assign({}, block, {settings: KidiaCatalogGridMigration.upgrade(block.settings || {}, payload.shared_card_style, window.KidiaCatalogGridFields)});
        }
        return block;
      });
`+marker);
  return once(source,'  async function hydrate(payload) {',fs.readFileSync(path.join(__dirname,'catalog-grid-migration.js'),'utf8')+'\n  async function hydrate(payload) {');
}
function prepare(baselinePackage,contractFile,sharedFile,outputDirectory,runtimeDirectory) {
  const before=JSON.parse(fs.readFileSync(path.join(baselinePackage,'manifest.json'),'utf8'));
  const sourceDirectory=path.join(baselinePackage,'staged');
  const read=name=>{
    if(path.isAbsolute(name) || name.split(/[\\/]/).includes('..'))throw new Error('Unsafe asset name');
    const bytes=fs.readFileSync(path.join(sourceDirectory,name));
    if(!before.outputs[name] || sha(bytes)!==before.outputs[name])throw new Error('Baseline hash mismatch: '+name);
    return bytes.toString('utf8');
  };
  const names={
    index:before.review,
    home:selectAsset(before.outputs,/\/home-[^/]+\.html$/),
    editor:selectAsset(before.outputs,/\/home-[^/]+\.js$/),
    frame:selectAsset(before.outputs,/\/screen-frame-[^/]+\.js$/),
    frameHtml:selectAsset(before.outputs,/^screen-frame-[^/]+\.html$/),
    central:selectAsset(before.outputs,/\/original-central-[^/]+\.js$/),
  };
  const baseline=Object.fromEntries(Object.values(names).map(name=>[name,read(name)]));
  if(sha(baseline[names.index])!==before.after_index_sha256)throw new Error('Baseline index pin mismatch');
  const contractBytes=fs.readFileSync(contractFile),contract=JSON.parse(contractBytes);
  previewSpec(contract);
  const shared=fs.readFileSync(sharedFile,'utf8');
  const sharedName='assets/'+path.basename(sharedFile);
  const files={};
  const emit=(prefix,suffix,contents)=>{const name=prefix+sha(contents).slice(0,12)+suffix;files[name]=Buffer.from(contents);return name;};
  const home=emit(path.posix.dirname(names.home)+'/home-catalog-grid-','.html',replaceTemplate(baseline[names.home],contract));
  const nextShared=emit('assets/shared-card-controls-catalog-','.js',transformSharedControls(shared));
  const editorSource=fs.readFileSync(path.join(__dirname,'../../mobishop/admin/assets/home-builder.js'),'utf8');
  const nextEditor=emit('assets/home-catalog-grid-','.js',transformHomeEditor(baseline[names.editor],editorSource));
  let frame=transformHydration(transformPreview(baseline[names.frame],contract));
  frame=once(frame,names.editor,nextEditor);
  frame=once(frame,path.posix.basename(names.home,'.html'),path.posix.basename(home,'.html'));
  const nextFrame=emit('assets/screen-frame-catalog-grid-','.js',frame);
  let frameHtml=once(baseline[names.frameHtml],names.frame,nextFrame);
  frameHtml=once(frameHtml,sharedName,nextShared);
  const nextFrameHtml=emit('screen-frame-catalog-grid-','.html',frameHtml);
  let central=baseline[names.central];
  let runtimePrefix=null;
  if(runtimeDirectory) {
    const runtime={};
    function walk(directory,relative='') {
      for(const entry of fs.readdirSync(directory,{withFileTypes:true})) {
        if(entry.isSymbolicLink())throw new Error('Unexpected runtime symlink');
        const name=relative+entry.name;
        if(entry.isDirectory()){if(!name.includes('experimental_webparagraph'))walk(path.join(directory,entry.name),name+'/');continue;}
        if(/\.(symbols|map)$/.test(name)||/\/(skwasm|wimp)/.test(name))continue;
        runtime[name]=fs.readFileSync(path.join(directory,entry.name));
      }
    }
    walk(runtimeDirectory);
    if(!runtime['index.html']?.includes(Buffer.from('<base href="./">')) || !runtime['flutter_bootstrap.js']?.includes(Buffer.from('__mobishopStartFlutterPreview')))throw new Error('CMS preview runtime has not been prepared');
    runtime['.htaccess']=fs.readFileSync(path.join(__dirname,'../cms-preview.htaccess'));
    const inventory=Object.fromEntries(Object.keys(runtime).sort().map(name=>[name,sha(runtime[name])]));
    runtimePrefix='assets/flutter-preview-catalog-grid-'+sha(JSON.stringify(inventory)).slice(0,12);
    const oldRuntime='assets/flutter-preview-products-bed770b2cc0a';
    if(central.split(oldRuntime).length!==3)throw new Error('Current preview runtime references changed');
    central=central.replaceAll(oldRuntime,runtimePrefix);
    for(const [name,bytes] of Object.entries(runtime))files[runtimePrefix+'/'+name]=bytes;
  }
  if(central.split(names.frameHtml).length!==3)throw new Error('Both central frame references must be present');
  const nextCentral=emit('assets/original-central-catalog-grid-','.js',central.replaceAll(names.frameHtml,nextFrameHtml));
  let index=once(baseline[names.index],names.central,nextCentral);
  index=once(index,sharedName,nextShared);
  const review=emit('index-catalog-grid-','-review.html',index);
  fs.mkdirSync(outputDirectory,{recursive:true});
  for(const [name,bytes] of Object.entries(files)) {
    const target=path.join(outputDirectory,'staged',name);fs.mkdirSync(path.dirname(target),{recursive:true});
    if(fs.existsSync(target) && sha(fs.readFileSync(target))!==sha(bytes))throw new Error('Immutable target already differs: '+name);
    fs.writeFileSync(target,bytes);
  }
  const pins=Object.fromEntries(Object.entries(baseline).map(([name,text])=>[name===names.index?'index.html':name,sha(text)]));
  pins[sharedName]=sha(shared);
  const manifest={protocol:1,review,after_index_sha256:sha(files[review]),baseline:pins,baseline_review:names.index,shared_baseline:{path:sharedName,sha256:sha(shared)},contract_sha256:sha(contractBytes),outputs:Object.fromEntries(Object.entries(files).map(([name,bytes])=>[name,sha(bytes)])),index_last:true,merchant_state_changed:false,canonical_catalog_fields:58,legacy_hidden_fields:['margin_horizontal','block_radius','content_scale','block_background'],editor:nextEditor,preview_runtime_pending:!runtimeDirectory,preview_runtime_prefix:runtimePrefix,hydration_migration_pending:false};
  fs.writeFileSync(path.join(outputDirectory,'manifest.json'),JSON.stringify(manifest,null,2)+'\n');
  return manifest;
}
module.exports={sha,once,editorFunction,transformHomeEditor,templateBounds,replaceTemplate,previewSpec,transformPreview,transformHydration,transformSharedControls,prepare};
if(require.main===module) {
  if(![6,7].includes(process.argv.length))throw new Error('Usage: node prepare-catalog-grid.cjs baseline-package editor-contract.json shared-controls.js output-dir [prepared-CMS-runtime]');
  const manifest=prepare(...process.argv.slice(2));
  console.log(JSON.stringify({review:manifest.review,files:Object.keys(manifest.outputs).length,index_sha256:manifest.after_index_sha256}));
}
