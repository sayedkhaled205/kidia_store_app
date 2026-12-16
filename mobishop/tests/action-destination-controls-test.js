const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),{JSDOM}=require('jsdom');
const actual=path.resolve(__dirname,'../admin/assets/home-builder.js'),source=fs.readFileSync(actual,'utf8');
const frameErrors=[];
require('node:test').afterEach(()=>assert.deepEqual(frameErrors.splice(0),[],'uncaught frame errors'));
function fn(name){const re=new RegExp('^([ \\t]*)function '+name+'\\(','m'),m=re.exec(source);assert(m,name);const end=source.indexOf('\n'+m[1]+'}',m.index);assert(end>m.index);return source.slice(m.index,end+m[1].length+2);}
const kinds=['','product','category','collection','brand','brands','search','external','support','on_sale'];
function setup(family='image_banner',initial='category',value='17',name='blocks[0][settings]'){
 const dom=new JSDOM(`<form><div id="b"><section data-type="${family}"><div class="mobishop-builder-field"><select name="${name}[action_type]">${kinds.map(k=>`<option value="${k}">${k||'None'}</option>`).join('')}</select></div><div class="mobishop-builder-field"><label>Action Value</label><input name="${name}[action_value]" value="${value}"></div></section></div></form>`,{runScripts:'outside-only',url:'https://api.woomobile.app/'}),w=dom.window;
 w.requests=[];w.parent.postMessage=p=>w.requests.push(p);w.timers=[];w.setTimeout=fn=>{w.timers.push(fn);return w.timers.length;};w.clearTimeout=()=>{};
 w.eval(`var builder=document.getElementById('b'),labels={},config={},actionChoices={category:[{value:'17',label:'Category'}],product:[{value:'100',label:'Product'}],collection:[{value:'latest',label:'Latest'}],brand:[]},destinationRequests=new Map(),actionValueControls=new WeakSet();`+[fn('toArray'),fn('actionValueField'),fn('makeActionValueControl'),fn('refreshActionValueControls')].join('\n')+(source.includes('function productSearch(')?fn('productSearch'):'')+`;window.make=makeActionValueControl;window.refresh=refreshActionValueControls;window.pending=destinationRequests;`);
 // The real late-catalog listener also refreshes quick links and product sources.
 // jsdom reports uncaught event errors on its console without failing the test.
 w.addEventListener('error',event=>frameErrors.push(event.error));
 const listener=source.match(/document.addEventListener\('mobishop:action-choices', function[\s\S]*?\}\);/);
 assert.ok(listener,'late catalog listener');
 w.eval([fn('refreshUnifiedProducts'),fn('refreshQuickLinkNavigation'),listener[0]].join('\n'));
 const type=w.document.querySelector('select');type.value=initial;w.make(type);return {w,dom,type,value:()=>w.document.querySelector('[name$="[action_value]"]')};
}
for(const family of ['image_banner','hero_slider','quick_links','banner_grid','brand_carousel','countdown','coupon_banner','product_carousel','product_grid','promo_strip','section_header','video_banner'])test(family+' all action kinds and explicit switch isolation',()=>{
 const x=setup(family);for(const k of kinds){x.type.value=k;x.w.make(x.type,true);const v=x.value(),hidden=['','brands','support','on_sale'].includes(k);assert.equal(v.closest('.mobishop-builder-field').hidden,hidden);assert.equal(v.disabled,hidden);assert.equal(v.value,'');if(!hidden)assert.equal(v.tagName,['product','category','collection','brand'].includes(k)?'SELECT':'INPUT');if(k==='external')assert.equal(v.type,'url');if(k==='search')assert.equal(v.type,'search');}x.dom.window.close();
});
test('hydrate unknown saved ID, preserve empty, late catalogs and inserted/reindexed repeaters',()=>{
 const x=setup('quick_links','category','17','blocks[9][settings][items][3]');assert.equal(x.value().value,'17');x.value().value='';x.w.refresh(x.w.document.getElementById('b'));assert.equal(x.value().value,'');
 x.w.document.dispatchEvent(new x.w.CustomEvent('mobishop:action-choices',{detail:{category:[{value:'84',label:'New category'}]}}));assert.equal(x.value().value,'');assert(Array.from(x.value().options).some(o=>o.value==='84'));
 x.value().add(new x.w.Option('Saved unknown','999'));x.value().value='999';x.w.refresh(x.w.document.getElementById('b'));assert.equal(x.value().value,'999');assert.equal(x.value().name,'blocks[9][settings][items][3][action_value]');const clone=x.w.document.querySelector('section').cloneNode(true);clone.querySelectorAll('[name]').forEach(n=>n.name=n.name.replace('blocks[9]','blocks[21]'));clone.querySelector('[name$="[action_type]"]').value='category';x.w.document.getElementById('b').append(clone);x.w.refresh(clone);assert.equal(clone.querySelector('[name$="[action_value]"]').value,'999');assert.equal(x.value().value,'999');x.dom.window.close();
});
test('real refresh callback on three saved destinations never treats forEach index as explicit intent',()=>{
 const x=setup('quick_links','category','17');const root=x.w.document.getElementById('b');
 for(const [index,id] of [[1,'84'],[2,'92']]){const clone=root.querySelector('section').cloneNode(true);clone.querySelectorAll('[name]').forEach(n=>n.name=n.name.replace('blocks[0]','blocks['+index+']'));clone.querySelector('[name$="[action_type]"]').value='category';const v=clone.querySelector('[name$="[action_value]"]');v.add(new x.w.Option('Saved '+id,id));v.value=id;v.dataset.savedValue=id;root.append(clone);}
 const values=()=>Array.from(root.querySelectorAll('[name$="[action_value]"]')).map(v=>v.value);
 x.w.refresh(root);assert.deepEqual(values(),['17','84','92']);
 x.w.document.dispatchEvent(new x.w.CustomEvent('mobishop:action-choices',{detail:{category:[{value:'17',label:'A'},{value:'84',label:'B'},{value:'92',label:'C'}]}}));assert.deepEqual(values(),['17','84','92']);
 root.querySelectorAll('[name$="[action_value]"]')[1].value='';x.w.refresh(root);assert.deepEqual(values(),['17','','92']);
 x.w.document.dispatchEvent(new x.w.CustomEvent('mobishop:action-choices',{detail:{category:[]}}));assert.deepEqual(values(),['17','','92']);
 const clone=root.querySelector('section').cloneNode(true);clone.querySelectorAll('[name]').forEach(n=>n.name=n.name.replace('blocks[0]','blocks[7]'));clone.querySelector('[name$="[action_type]"]').value='category';root.append(clone);x.w.refresh(root);assert.deepEqual(values(),['17','','92','17']);x.dom.window.close();
});

test('full unmodified boot and catalog listener preserve three saved destinations',()=>{
 const cards=['17','84','92'].map((id,i)=>`<section class="mobishop-builder-block" data-type="image_banner"><input class="mobishop-block-type" name="blocks[${i}][type]" value="image_banner"><input class="mobishop-block-id" name="blocks[${i}][id]" value="b${i}"><div class="mobishop-builder-field"><select name="blocks[${i}][settings][action_type]"><option selected value="category">Category</option></select></div><div class="mobishop-builder-field"><label>Action Value</label><input name="blocks[${i}][settings][action_value]" value="${id}"></div></section>`).join('');
 const dom=new JSDOM('<form id="mobishop-home-builder-form"><div id="mobishop-home-builder">'+cards+'</div></form>',{runScripts:'outside-only',url:'https://api.woomobile.app/'});const w=dom.window;
 w.mobishopHomeBuilder={actionChoices:{category:[{value:'17',label:'A'},{value:'84',label:'B'},{value:'92',label:'C'}]}};w.eval(source);const values=()=>Array.from(w.document.querySelectorAll('[name$="[action_value]"]')).map(n=>n.value);assert.deepEqual(values(),['17','84','92']);
 w.document.dispatchEvent(new w.CustomEvent('mobishop:action-choices',{detail:{category:[]}}));assert.deepEqual(values(),['17','84','92']);w.document.querySelectorAll('[name$="[action_value]"]')[1].value='';w.document.dispatchEvent(new w.CustomEvent('mobishop:action-choices',{detail:{category:[{value:'84',label:'Recovered'}]}}));assert.deepEqual(values(),['17','','92']);dom.window.close();
});


test('page builder full startup preserves three pairs, validates URLs, recovers Save and isolates cloned rows',async()=>{
function card(i,type,value){return `<div class="mobishop-page-card" data-type="empty_recommendations"><div class="mobishop-page-card__body"><div class="mobishop-page-field"><select name="layout[elements][${i}][settings][action_type]">${['product','category','url','none'].map(t=>`<option value="${t}"${t===type?' selected':''}>${t}</option>`).join('')}</select></div><div class="mobishop-page-field"><label>Action value</label><input name="layout[elements][${i}][settings][action_value]" value="${value}"></div></div></div>`;}
 const dom=new JSDOM(`<div class="mobishop-page-builder"><form><button type="submit">Save</button><div id="mobishop-page-live-preview"></div><div id="mobishop-page-elements">${card(1,'category','84')}${card(3,'product','')}${card(5,'url','https://kidiastore.com/?mobishop_page=/categories/84')}</div></form></div>`,{runScripts:'outside-only',pretendToBeVisual:true}),w=dom.window;
 w.mobishopPageBuilder={page:'wishlist',storeUrl:'https://kidiastore.com/',actionChoices:{category:[{value:'84',label:'Chairs'},{value:'92',label:'Strollers'}]}};
 const source=fs.readFileSync(path.resolve(__dirname,'../admin/assets/page-builder.js'),'utf8');w.eval(source);
 const get=(i,k)=>w.document.querySelector(`[name="layout[elements][${i}][settings][${k}]"]`);
 assert.equal(get(0,'action_value').tagName,'SELECT');assert.equal(get(0,'action_value').value,'84');assert.equal(get(1,'action_value').type,'hidden');assert.equal(get(2,'action_value').type,'url');assert.equal(get(2,'action_value').validationMessage,'');
 for(const url of ['https://evil.example/?mobishop_page=/account','https://kidiastore.com/plain-page','javascript:alert(1)','https://kidiastore.com/?mobishop_page=https://evil.example/']){get(2,'action_value').value=url;get(2,'action_value').dispatchEvent(new w.Event('input',{bubbles:true}));assert.notEqual(get(2,'action_value').validationMessage,'');}
 get(2,'action_value').value='https://kidiastore.com/?mobishop_page=/account';get(2,'action_value').dispatchEvent(new w.Event('input',{bubbles:true}));assert.equal(get(2,'action_value').validationMessage,'');
 get(0,'action_value').value='';w.document.dispatchEvent(new w.CustomEvent('mobishop:action-choices',{detail:{category:[{value:'84',label:'Chairs updated'},{value:'100',label:'New'}]}}));assert.equal(get(0,'action_value').value,'');
 const clone=w.document.querySelector('.mobishop-page-card').cloneNode(true);clone.querySelectorAll('[name]').forEach(f=>f.name=f.name.replace('[0]','[9]'));clone.querySelector('[name$="[action_value]"]').value='84';w.document.getElementById('mobishop-page-elements').appendChild(clone);await new Promise(resolve=>setTimeout(resolve,0));assert.equal(get(9,'action_value').tagName,'SELECT');assert.equal(get(9,'action_value').value,'84');assert.equal(get(0,'action_value').value,'');
 const form=w.document.querySelector('form'), button=form.querySelector('button');
 get(2,'action_value').value='https://unsupported.example/';get(2,'action_value').dispatchEvent(new w.Event('input',{bubbles:true}));
 const invalidSubmit=new w.Event('submit',{bubbles:true,cancelable:true});form.dispatchEvent(invalidSubmit);assert.equal(invalidSubmit.defaultPrevented,true);assert.equal(button.disabled,false);
 get(2,'action_type').value='none';get(2,'action_type').dispatchEvent(new w.Event('change',{bubbles:true}));assert.equal(get(2,'action_value').validationMessage,'');
 const validSubmit=new w.Event('submit',{bubbles:true,cancelable:true});form.dispatchEvent(validSubmit);assert.equal(validSubmit.defaultPrevented,false);assert.equal(button.disabled,true);w.dispatchEvent(new w.Event('pageshow'));assert.equal(button.disabled,false);
 dom.window.close();
});
