'use strict';
const fs=require('node:fs'),path=require('node:path'),{sha,once,editorFunction}=require('./prepare-catalog-grid.cjs');
const CSS_MARKER='/* Home Product Grid organization; no Catalog or other block layout changes. */';
function prepare(parentDirectory,outputDirectory){
 const parent=JSON.parse(fs.readFileSync(path.join(parentDirectory,'manifest.json'),'utf8'));
 if(fs.existsSync(outputDirectory))throw new Error('Use a new immutable directory');
 const files={},read=name=>{if(!name||path.isAbsolute(name)||name.split(/[\\/]/).includes('..')||!parent.outputs[name])throw new Error('Unapproved parent path');const bytes=fs.readFileSync(path.join(parentDirectory,'staged',name));if(sha(bytes)!==parent.outputs[name])throw new Error('Parent hash mismatch: '+name);files[name]=bytes;return bytes.toString('utf8');};
 // Verify and preserve the complete parent package, including its reviewed Flutter runtime.
 for(const name of Object.keys(parent.outputs))read(name);
 const index=read(parent.review);if(sha(index)!==parent.after_index_sha256)throw new Error('Parent index mismatch');
 const centralNames=[...index.matchAll(/<script[^>]+src="([^"?]+original-central[^"?]+\.js)(?:\?[^\"]*)?"/g)].map(m=>m[1]);
 if(centralNames.length!==1)throw new Error('Expected one active central script');
 const centralName=centralNames[0],central=read(centralName);
 const htmlNames=[...central.matchAll(/['"](screen-frame-[^'"?]+\.html)\?/g)].map(m=>m[1]);
 if(htmlNames.length!==2||htmlNames[0]!==htmlNames[1])throw new Error('Expected two matching frame references');
 const htmlName=htmlNames[0],html=read(htmlName),frameName=parent.frame,frame=read(frameName),sectionsName=parent.sections,sections=read(sectionsName);
 if(!html.includes(frameName)||!frame.includes(sectionsName))throw new Error('Parent chain mismatch');
 if(sections.includes('function compactHomeProductGrid('))throw new Error('Organization already installed');
 const root=path.resolve(__dirname,'../..'),authored=fs.readFileSync(path.join(root,'mobishop/admin/assets/settings-sections.js'),'utf8');
 const headingsSource=once(sections,editorFunction(sections,'addHeadings'),editorFunction(authored,'addHeadings'));
 const nextSectionsSource=once(headingsSource,editorFunction(headingsSource,'bootSettingsSections'),editorFunction(authored,'bootSettingsSections'));
 const anchor=editorFunction(authored,'compactHomeProductGrid');
 const combined=once(nextSectionsSource,'\n\t/*\n\t * Mount the shared layout controls','\n'+anchor+'\n\n\t/*\n\t * Mount the shared layout controls');
 const css=fs.readFileSync(path.join(root,'mobishop/admin/assets/home-builder.css'),'utf8');
 if(css.split(CSS_MARKER).length!==2)throw new Error('CSS marker must occur once');
 if(html.includes('id="kidia-home-product-organization"'))throw new Error('Organization CSS already present');
 const emit=(prefix,ext,value)=>{const name=prefix+sha(value).slice(0,12)+ext;files[name]=Buffer.from(value);return name;};
 const nextSections=emit('assets/settings-home-organization-','.js',combined);
 const nextFrame=emit('assets/screen-frame-home-organization-','.js',once(frame,sectionsName,nextSections));
 const nextHtml=emit('screen-frame-home-organization-','.html',once(once(html,frameName,nextFrame),'</head>','<style id="kidia-home-product-organization">\n'+CSS_MARKER+css.split(CSS_MARKER)[1]+'\n</style>\n</head>'));
 const nextCentral=emit('assets/original-central-home-organization-','.js',central.replaceAll(htmlName,nextHtml));
 const nextIndex=once(index,centralName,nextCentral),review=emit('index-home-organization-','-review.html',nextIndex);
 for(const [name,bytes]of Object.entries(files)){const dest=path.join(outputDirectory,'staged',name);fs.mkdirSync(path.dirname(dest),{recursive:true});fs.writeFileSync(dest,bytes,{flag:'wx'});}
 const manifest={...parent,review,after_index_sha256:sha(nextIndex),sections:nextSections,frame:nextFrame,outputs:Object.fromEntries(Object.entries(files).map(([name,bytes])=>[name,sha(bytes)])),organization_parent_index:parent.after_index_sha256,organization_only:true,merchant_state_changed:false};
 fs.writeFileSync(path.join(outputDirectory,'manifest.json'),JSON.stringify(manifest,null,2)+'\n',{flag:'wx'});return manifest;
}
module.exports={prepare,CSS_MARKER};
if(require.main===module){if(process.argv.length!==4)throw new Error('Usage: node prepare-home-product-organization.cjs parent-package new-output');console.log(JSON.stringify(prepare(...process.argv.slice(2))));}
