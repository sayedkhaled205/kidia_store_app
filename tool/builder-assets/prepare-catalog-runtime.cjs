// Apply the existing CMS preview bootstrap to an isolated Flutter web build.
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process');
const root=process.argv[2];if(!root)throw new Error('Provide the isolated CMS preview build');
const index=path.join(root,'index.html'),bootstrap=path.join(root,'flutter_bootstrap.js');
let html=fs.readFileSync(index,'utf8');
if(!html.includes('<base href="/">')&&!html.includes('<base href="./">'))throw new Error('Unexpected generated base');
let source=fs.readFileSync(bootstrap,'utf8');
const pattern=/_flutter\.loader\.load\((?:\{\s*serviceWorkerSettings:\s*\{[\s\S]*?\}\s*\}|\s*)\);/g;
if([...source.matchAll(pattern)].length!==1)throw new Error('Unexpected generated Flutter loader');
fs.writeFileSync(index,html.replace('<base href="/">','<base href="./">'));
source=source.replace(pattern,'if (window.__mobishopPreviewVersion) { _flutter.buildConfig.builds.forEach(function (build) { if (build.mainJsPath) { build.mainJsPath += "?v=" + encodeURIComponent(window.__mobishopPreviewVersion); } }); }\n_flutter.loader.load({config:{canvasKitBaseUrl:"canvaskit/"}});');
fs.writeFileSync(bootstrap,source);
for(const script of ['patch_cms_flutter_bootstrap.mjs','normalize_cms_preview_artifacts.mjs']) {
 const result=cp.spawnSync(process.execPath,[path.join(__dirname,'..',script),script.startsWith('patch_')?bootstrap:root],{stdio:'inherit'});
 if(result.status!==0)process.exit(result.status||1);
}
fs.copyFileSync(path.join(__dirname,'../cms-preview.htaccess'),path.join(root,'.htaccess'));
