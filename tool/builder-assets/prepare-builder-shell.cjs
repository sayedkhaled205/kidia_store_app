'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const START='/* Kidia shared editor geometry v1; phone and outer shell remain independent. */',END='/* End Kidia shared editor geometry v1. */';
const sha=b=>crypto.createHash('sha256').update(b).digest('hex');
function once(s,a,b){if(s.split(a).length!==2)throw Error('Expected unique reference: '+a);return s.replace(a,b);}
function relocateCatalogStatus(source){
 const start='  function reportHomeCatalogPreview301() {',end='  const catalogHandler = KidiaCatalogRefresh.createEditorHandler({';
 if(source.split(start).length!==2||source.split(end).length!==2)throw Error('Unknown catalog status function');
 const from=source.indexOf(start),to=source.indexOf(end,from);if(to<from)throw Error('Unknown catalog status boundaries');
 let fn=source.slice(from,to);
 fn=once(fn,"      root.prepend(notice);\n",'');
 fn=once(fn,'    if (notice) {\n',"    if (notice) {\n      const statusHost = root.querySelector('[data-mobishop-builder-cards-scroll]') || root;\n      if (notice.parentElement !== statusHost) statusHost.prepend(notice);\n");
 fn=once(fn,"      // Showing/hiding this status moves the phone slot without resizing it.\n      // Publish its new position so the shared Flutter host cannot retain the\n      // loading notice's old vertical offset until the next scroll/resize.\n",'      // Keep product status inside the controls rail, preserving workspace geometry.\n');
 return source.slice(0,from)+fn+source.slice(to);
}
function prepare(baseline,out){
 const pins=JSON.parse(fs.readFileSync(path.join(baseline,'hashes.json'),'utf8'));
 if(Object.keys(pins).length!==9)throw Error('Expected nine baseline pins');
 const source={};
 for(const [name,hash]of Object.entries(pins)){
  if(path.isAbsolute(name)||name.split(/[\\/]/).includes('..')||!/^[a-f0-9]{64}$/.test(hash))throw Error('Unsafe baseline pin');
  const bytes=fs.readFileSync(path.join(baseline,name));if(sha(bytes)!==hash)throw Error('Baseline hash mismatch: '+name);source[name]=bytes.toString('utf8');
 }
 if(fs.existsSync(out))throw Error('Output already exists');
 const index=source['index.html'];if(!index)throw Error('Missing index');
 const refs=[...index.matchAll(/<script[^>]+src="([^"?]*original-central[^"?]*\.js)(?:\?[^\"]*)?"/g)];
 if(refs.length!==1)throw Error('Expected one central script');
 const centralName=refs[0][1],central=source[centralName];if(!central)throw Error('Unpinned central');
 const htmlRefs=[...central.matchAll(/['"](screen-frame-[^'"?]+\.html)\?/g)].map(m=>m[1]);
 if(htmlRefs.length!==2||htmlRefs[0]!==htmlRefs[1])throw Error('Expected two equal frame references');
 const htmlName=htmlRefs[0],html=source[htmlName];if(!html)throw Error('Unpinned frame');
 if(html.includes('kidia-builder-shell-stability')||html.includes(START))throw Error('Shell patch already installed');
 const authored=fs.readFileSync(path.resolve(__dirname,'../../mobishop/admin/assets/admin-theme.css'),'utf8');
 if(authored.split(START).length!==2||authored.split(END).length!==2)throw Error('CSS marker is not unique');
 const css=START+authored.split(START)[1].split(END)[0]+END;
 const files={},emit=(prefix,ext,s)=>{const name=prefix+sha(s).slice(0,12)+ext;files[name]=s;return name;};
 const frameNames=Object.keys(pins).filter(n=>/^assets\/screen-frame-.*\.js$/.test(n));
 if(frameNames.length!==1)throw Error('Expected one pinned frame script');
 const frameName=frameNames[0],frame=source[frameName],newline=frame.includes('\r\n')?'\r\n':'\n';
 const nextFrame=emit('assets/screen-frame-shell-','.js',relocateCatalogStatus(frame.replaceAll('\r\n','\n')).replaceAll('\n',newline));
 const nextHtml=emit('screen-frame-shell-','.html',once(once(html,frameName,nextFrame),'</head>','<style id="kidia-builder-shell-stability">\n'+css+'\n</style>\n</head>'));
 const nextCentral=emit('assets/original-central-shell-','.js',central.replaceAll(htmlName,nextHtml));
 const nextIndex=once(index,centralName,nextCentral),review=emit('index-shell-','-review.html',nextIndex);
 const manifest={baseline_index_sha256:pins['index.html'],baseline:pins,review,frame:nextFrame,frame_html:nextHtml,central:nextCentral,after_index_sha256:sha(nextIndex),outputs:Object.fromEntries(Object.entries(files).map(([n,s])=>[n,sha(s)])),merchant_state_changed:false,editor_geometry_only:true};
 for(const [n,s]of Object.entries(files)){const target=path.join(out,'staged',n);fs.mkdirSync(path.dirname(target),{recursive:true});fs.writeFileSync(target,s,{flag:'wx'});}
 fs.writeFileSync(path.join(out,'manifest.json'),JSON.stringify(manifest,null,2)+'\n',{flag:'wx'});return manifest;
}
module.exports={prepare,sha,START,END,relocateCatalogStatus};
if(require.main===module){if(process.argv.length!==4)throw Error('Usage: node prepare-builder-shell.cjs baseline new-output');console.log(JSON.stringify(prepare(...process.argv.slice(2))));}
