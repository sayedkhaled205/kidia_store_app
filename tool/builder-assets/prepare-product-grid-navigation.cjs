/* Incremental Home Product Grid controls; no merchant/design writes. */
'use strict';
const fs=require('node:fs'),path=require('node:path');
const {sha,once,replaceTemplate,editorFunction}=require('./prepare-catalog-grid.cjs');
const INDEX_SHA256='29415d157d4fe181abc9484b1279049232e2bc20b8a1ecc1a405284aca753b4d';
const HOME_PATH='screens-navigation-banners-77c0db96dbfa/home-catalog-grid-58260a15f679.html';
const HOME_SHA256='58260a15f679f2b7e48aec03b1646e4df9720c9242def70935daaff32c7519fe';
const NORMALIZE=`    if (type === 'product_grid' && ['show_arrows','arrow_style','arrow_position','arrow_size','arrow_color','arrow_background'].some(key => Object.prototype.hasOwnProperty.call(settings,key))) {
      result.show_arrows = [true,1,'1'].includes(settings.show_arrows);
      result.arrow_style = ['circle','rounded','plain'].includes(settings.arrow_style) ? settings.arrow_style : 'circle';
      result.arrow_position = ['sides','bottom'].includes(settings.arrow_position) ? settings.arrow_position : 'sides';
      result.arrow_size = number(settings.arrow_size,22,36,16);
      for (const [key,fallback] of [['arrow_color','#1F2933'],['arrow_background','#FFFFFF']]) result[key] = /^#(?:[0-9a-f]{3}|[0-9a-f]{6})$/i.test(String(settings[key] || '')) ? settings[key] : fallback;
    }
`;
function transformFrame(source){return once(source,"    if (type === 'product_grid' && !['grid','carousel'].includes(result.layout)) result.layout = 'grid';",NORMALIZE+"    if (type === 'product_grid' && !['grid','carousel'].includes(result.layout)) result.layout = 'grid';");}
function prepare(baselinePackage,contractFile,homeSourceFile,outputDirectory){
 const before=JSON.parse(fs.readFileSync(path.join(baselinePackage,'manifest.json'),'utf8'));
 if(before.after_index_sha256!==INDEX_SHA256)throw new Error('Reconcile the active grid-editor V3 before applying navigation');
 const files={},pins={};
 const select=pattern=>{const names=Object.keys(before.outputs).filter(name=>pattern.test(name));if(names.length!==1)throw new Error('Ambiguous active asset: '+pattern);return names[0];};
 const read=name=>{if(path.isAbsolute(name)||name.split(/[\\/]/).includes('..'))throw new Error('Unsafe baseline asset name');const bytes=fs.readFileSync(path.join(baselinePackage,'staged',name));if(sha(bytes)!==before.outputs[name])throw new Error('Baseline hash mismatch: '+name);pins[name===before.review?'index.html':name]=sha(bytes);return bytes.toString('utf8');};
 const emit=(prefix,extension,value)=>{const name=prefix+sha(value).slice(0,12)+extension;files[name]=Buffer.from(value);return name;};
 const current={editor:select(/\/home-grid-editor-[^/]+\.js$/),sections:select(/\/settings-grid-editor-[^/]+\.js$/),frame:select(/\/screen-frame-grid-editor-[^/]+\.js$/),html:select(/^screen-frame-grid-editor-[^/]+\.html$/),central:select(/\/original-central-grid-editor-[^/]+\.js$/)};
 const contractBytes=fs.readFileSync(contractFile),contract=JSON.parse(contractBytes);
 if(contract.catalog_fields.length!==58)throw new Error('Canonical Catalog field count changed');
 const homeBytes=fs.readFileSync(homeSourceFile);if(sha(homeBytes)!==HOME_SHA256)throw new Error('Home template differs from the reviewed live dependency');pins[HOME_PATH]=HOME_SHA256;
 const home=emit(path.posix.dirname(HOME_PATH)+'/home-product-nav-','.html',replaceTemplate(homeBytes.toString('utf8'),contract));
 const root=path.resolve(__dirname,'../..');
 let editor=read(current.editor);editor=once(editor,editorFunction(editor,'refreshUnifiedProducts'),editorFunction(fs.readFileSync(path.join(root,'mobishop/admin/assets/home-builder.js'),'utf8'),'refreshUnifiedProducts'));
 const nextEditor=emit('assets/home-product-nav-','.js',editor);
 let sections=read(current.sections);sections=once(sections,editorFunction(sections,'addHeadings'),editorFunction(fs.readFileSync(path.join(root,'mobishop/admin/assets/settings-sections.js'),'utf8'),'addHeadings'));
 const nextSections=emit('assets/settings-product-nav-','.js',sections);
 let frame=transformFrame(read(current.frame));frame=once(frame,current.editor,nextEditor);frame=once(frame,current.sections,nextSections);frame=once(frame,path.posix.basename(HOME_PATH,'.html'),path.posix.basename(home,'.html'));
 const nextFrame=emit('assets/screen-frame-product-nav-','.js',frame);
 const nextHtml=emit('screen-frame-product-nav-','.html',once(read(current.html),current.frame,nextFrame));
 let central=read(current.central);if(central.split(current.html).length!==3)throw new Error('Both application-frame references must match');central=central.replaceAll(current.html,nextHtml);
 const nextCentral=emit('assets/original-central-product-nav-','.js',central);
 const index=once(read(before.review),current.central,nextCentral),review=emit('index-product-nav-','-review.html',index);
 if(fs.existsSync(outputDirectory))throw new Error('Use a new immutable output directory');
 for(const [name,bytes] of Object.entries(files)){const target=path.join(outputDirectory,'staged',name);fs.mkdirSync(path.dirname(target),{recursive:true});fs.writeFileSync(target,bytes,{flag:'wx'});}
 const manifest={protocol:1,review,after_index_sha256:sha(index),baseline:pins,outputs:Object.fromEntries(Object.entries(files).map(([name,bytes])=>[name,sha(bytes)])),index_last:true,merchant_state_changed:false,native_renderer_changed:false,editor:nextEditor,sections:nextSections,frame:nextFrame,home,preview_runtime_prefix:before.preview_runtime_prefix,source_publication:before.source_publication,contract_sha256:sha(contractBytes)};
 fs.writeFileSync(path.join(outputDirectory,'manifest.json'),JSON.stringify(manifest,null,2)+'\n',{flag:'wx'});return manifest;
}
module.exports={INDEX_SHA256,HOME_PATH,HOME_SHA256,NORMALIZE,transformFrame,prepare};
if(require.main===module){if(process.argv.length!==6)throw new Error('Usage: node prepare-product-grid-navigation.cjs grid-editor-v3-package new-contract.json current-home.html new-output');const result=prepare(...process.argv.slice(2));console.log(JSON.stringify({review:result.review,files:Object.keys(result.outputs).length,index_sha256:result.after_index_sha256}));}
