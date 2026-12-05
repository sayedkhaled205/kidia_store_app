'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),os=require('node:os'),path=require('node:path');
const {prepare,sha,relocateCatalogStatus}=require('../../tool/builder-assets/prepare-builder-shell.cjs');
test('narrow root margin reset covers all three page families without changing forms or preview spacing',()=>{
 const css=fs.readFileSync(path.resolve(__dirname,'../admin/assets/admin-theme.css'),'utf8').split('/* Kidia shared editor geometry v1;')[1];
 const rule=css.match(/@media\(max-width:980px\)\s*\{\s*([^{}]+)\{\s*([^{}]+)\}\s*\}/);
 assert.ok(rule,'Narrow reset must exist');
 assert.equal(rule[1].trim(),'body.kidia-cms-builder-screen :is(.mobishop-builder-wrap,.mobishop-category-builder,.mobishop-page-builder)');
 assert.equal(rule[2].trim(),'margin-block:0!important;');
});
const STATUS_SOURCE=`  function reportHomeCatalogPreview301() {
    if (screen !== 'home-builder') return;
    const state = homeCatalogPreview301.status();
    let notice = root.querySelector('.kidia-home-catalog-preview-status');
    if (!notice && (state.pending || state.error)) {
      notice = document.createElement('p');
      notice.className = 'kidia-home-catalog-preview-status';
      notice.setAttribute('role', 'status');
      root.prepend(notice);
    }
    if (notice) {
      notice.textContent = state.error || (state.pending ? 'Loading the selected products…' : '');
      notice.hidden = !notice.textContent;
      if (state.error && state.retryable) {
        const retry = document.createElement('button');
        retry.type = 'button'; retry.className = 'button'; retry.textContent = 'Retry products';
        retry.addEventListener('click', function () { homeCatalogPreview301.retryFailed(); scheduleFlutterPreview(); });
        notice.append(' ', retry);
      }
      // Showing/hiding this status moves the phone slot without resizing it.
      // Publish its new position so the shared Flutter host cannot retain the
      // loading notice's old vertical offset until the next scroll/resize.
      if (sharedMobile) requestAnimationFrame(reportSharedPhone);
    }
  }
  const catalogHandler = KidiaCatalogRefresh.createEditorHandler({});`;
test('status remains in cards rail during pending, error, retry and recovery; late rail relocates fallback',()=>{
 const {JSDOM}=require('jsdom'),dom=new JSDOM('<main><section id="workspace"></section></main>'),document=dom.window.document,root=document.querySelector('main');
 let state={pending:true},retried=0,scheduled=0,reported=0;
 const code=relocateCatalogStatus(STATUS_SOURCE).split('  const catalogHandler')[0];
 const report=new Function('screen','root','document','homeCatalogPreview301','scheduleFlutterPreview','sharedMobile','requestAnimationFrame','reportSharedPhone',code+';return reportHomeCatalogPreview301;')('home-builder',root,document,{status:()=>state,retryFailed:()=>retried++},()=>scheduled++,true,fn=>fn(),()=>reported++);
 report();const notice=root.querySelector('[role="status"]');assert.equal(notice.parentElement,root);assert.match(notice.textContent,/Loading/);
 const rail=document.createElement('div');rail.dataset.mobishopBuilderCardsScroll='';document.querySelector('#workspace').append(rail);report();assert.equal(notice.parentElement,rail);assert.equal(root.querySelector(':scope>.kidia-home-catalog-preview-status'),null);
 state={error:'Products unavailable',retryable:true};report();assert.match(notice.textContent,/Products unavailable/);notice.querySelector('button').click();assert.equal(retried,1);assert.equal(scheduled,1);
 state={};report();assert.equal(notice.hidden,true);assert.equal(notice.querySelector('button'),null);assert.equal(reported,4);assert.throws(()=>relocateCatalogStatus(relocateCatalogStatus(STATUS_SOURCE)),/unique reference/);
 dom.window.close();
});
test('authored geometry accommodates captured 38px buttons and all toolbar families',()=>{const css=fs.readFileSync(path.resolve(__dirname,'../admin/assets/admin-theme.css'),'utf8').split('/* Kidia shared editor geometry v1;')[1];assert.match(css,/grid-template-rows:38px 38px/);assert.match(css,/height:104px!important/);assert.match(css,/mobishop-checkout-toolbar/);assert.match(css,/mobishop-splash-builder \.mobishop-page-toolbar/);assert.match(css,/mobishop-builder-cards-scroll,\.kidia-checkout-editor-scroll/);assert.doesNotMatch(css,/display:none|visibility:hidden/);});
function fixture(){const root=fs.mkdtempSync(path.join(os.tmpdir(),'builder-shell-')),baseline=path.join(root,'baseline');fs.mkdirSync(path.join(baseline,'assets'),{recursive:true});const files={'index.html':'<script src="assets/original-central-old.js?v=1"></script>', 'assets/original-central-old.js':"const a='screen-frame-old.html?v=1',b=\"screen-frame-old.html?v=2\";const integrations='unchanged';",'screen-frame-old.html':'<head><script src="assets/flutter-494.js"></script></head><body>unchanged</body>'};files['assets/screen-frame-old.js']=STATUS_SOURCE;files['screen-frame-old.html']=files['screen-frame-old.html'].replace('</head>','<script src='+String.fromCharCode(34)+'assets/screen-frame-old.js'+String.fromCharCode(34)+'></script></head>');for(let i=0;i<5;i++)files['assets/pin'+i+'.css']='untouched '+i;for(const[n,s]of Object.entries(files))fs.writeFileSync(path.join(baseline,n),s);fs.writeFileSync(path.join(baseline,'hashes.json'),JSON.stringify(Object.fromEntries(Object.entries(files).map(([n,s])=>[n,sha(s)]))));return{root,baseline,files};}
test('injects CSS only and preserves runtime, Integrations and all nine originals',()=>{const f=fixture();try{const m=prepare(f.baseline,path.join(f.root,'out'));assert.equal(Object.keys(m.outputs).length,4);const read=n=>fs.readFileSync(path.join(f.root,'out/staged',n),'utf8');assert.match(read(m.frame_html),/flutter-494\.js/);assert.match(read(m.frame_html),/scrollbar-gutter:auto!important/);assert.match(read(m.central),/integrations='unchanged'/);for(const[n,s]of Object.entries(f.files))assert.equal(fs.readFileSync(path.join(f.baseline,n),'utf8'),s);assert.equal(read(m.frame_html).replace(m.frame,'assets/screen-frame-old.js').replace(/<style id="kidia-builder-shell-stability">[\s\S]*?<\/style>\n/,''),f.files['screen-frame-old.html']);}finally{fs.rmSync(f.root,{recursive:true,force:true});}});
test('rejects changed pins before producing output',()=>{const f=fixture();try{fs.appendFileSync(path.join(f.baseline,'assets/pin4.css'),'x');assert.throws(()=>prepare(f.baseline,path.join(f.root,'out')),/hash mismatch/);assert.equal(fs.existsSync(path.join(f.root,'out')),false);}finally{fs.rmSync(f.root,{recursive:true,force:true});}});
test('rejects unsafe pins and already installed CSS',()=>{for(const kind of ['unsafe','installed']){const f=fixture();try{const p=path.join(f.baseline,'hashes.json'),pins=JSON.parse(fs.readFileSync(p));if(kind==='unsafe'){pins['../bad']=pins['assets/pin4.css'];delete pins['assets/pin4.css'];}else{const n='screen-frame-old.html',s=f.files[n].replace('</head>','<style id="kidia-builder-shell-stability"></style></head>');fs.writeFileSync(path.join(f.baseline,n),s);pins[n]=sha(s);}fs.writeFileSync(p,JSON.stringify(pins));assert.throws(()=>prepare(f.baseline,path.join(f.root,'out')),kind==='unsafe'?/Unsafe/:/already installed/);}finally{fs.rmSync(f.root,{recursive:true,force:true});}}});
