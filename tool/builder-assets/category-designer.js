/* category-designer-v6: restore selected media by ID, never by stale catalog pixels. */
(function (scope) {
  'use strict';
  const shared = {card_width_percent:100, card_height:0, show_arrow:1,
    image_scale:100, image_effect:'none', border_width:0, image_text_gap:10,
    font_size:14, font_weight:600, text_max_lines:2, line_height:125,
    margin_top:0, margin_bottom:0, space_up:0, space_down:0};
  const designs = [
    ['default','Clean list','Clear rows with a photo and name',
      {card_radius:14,card_gap:10,card_style:'outlined',image_size:64,image_shape:'rounded',image_radius:18,image_fit:'contain',text_align:'start'}],
    ['visual_grid','Square cards','Two square cards side by side',
      {grid_columns:2,card_radius:16,card_gap:14,card_style:'outlined',image_size:118,image_shape:'rounded',image_radius:14,image_fit:'contain',text_align:'center'}],
    ['circular_grid','Circle gallery','Light, spacious circles in three columns',
      {grid_columns:3,card_radius:0,card_gap:12,card_style:'no_shadow',image_size:82,image_shape:'circle',image_radius:50,image_fit:'cover',text_align:'center',font_size:13}],
    ['compact_grid','Quick tiles','Compact horizontal tiles for many categories',
      {grid_columns:2,card_radius:12,card_gap:10,card_style:'outlined',image_size:44,image_shape:'rounded',image_radius:20,image_fit:'contain',text_align:'start',font_size:13,image_text_gap:6}],
    ['sidebar','Side menu','Main categories beside their subcategories',
      {grid_columns:2,card_radius:12,card_gap:10,card_style:'no_shadow',image_size:68,image_shape:'rounded',image_radius:16,image_fit:'contain',text_align:'center',font_size:13}],
    ['image_banner','Wide banners','Full-width photos with readable titles',
      {grid_columns:2,card_radius:18,card_gap:14,card_style:'no_shadow',image_size:118,image_shape:'rounded',image_radius:14,image_fit:'cover',text_align:'start',font_size:18}],
    ['top_tabs','Department tabs','Switch departments above a full-width grid',
      {grid_columns:2,card_radius:12,card_gap:12,card_style:'outlined',image_size:100,image_shape:'rounded',image_radius:12,image_fit:'contain',text_align:'center'}],
    ['split_rows','Split image rows','Large photos beside clear category names',
      {grid_columns:2,card_radius:12,card_gap:12,card_style:'no_shadow',image_size:118,image_shape:'square',image_radius:0,image_fit:'contain',text_align:'start',font_size:17}],
    ['grouped_shelves','Grouped shelves','Browse subcategories under each department',
      {grid_columns:2,card_radius:12,card_gap:10,card_style:'outlined',image_size:90,image_shape:'rounded',image_radius:12,image_fit:'contain',text_align:'center',font_size:13}],
    ['text_directory','Text directory','Fast scanning, even without category photos',
      {grid_columns:2,card_radius:0,card_gap:0,card_style:'no_shadow',image_size:64,image_shape:'square',image_radius:0,image_fit:'contain',text_align:'start',font_size:17}]
  ].map(([id,title,description,settings]) => ({id,title,description,settings:{...shared,...settings,category_layout:id}}));
  const q=(root,selector)=>root.querySelector(selector);
  const savedCategories=new WeakMap();
  const artworkByRoot=new WeakMap();
  const el=(doc,tag,cls,text)=>{const item=doc.createElement(tag);if(cls)item.className=cls;if(text!=null)item.textContent=text;return item;};
  function imageUrl(value){try{const u=new URL(String(value||''));return ['https:','http:'].includes(u.protocol)?u.href:'';}catch(_){return '';}}
  function receiveArtwork(root,store,artwork){
    const owner=String(store?.public_id||'');
    let state=artworkByRoot.get(root);
    if(!state||state.owner!==owner){savedCategories.delete(root);state={owner,images:new Map()};artworkByRoot.set(root,state);}
    for(const [key,value] of Object.entries(artwork||{})){
      const id=Number(key),url=imageUrl(value?.image_url||value?.url||value);
      if(Number.isSafeInteger(id)&&id>0&&url)state.images.set(id,url);
    }
  }
  function rememberArtwork(root,id,url){
    const state=artworkByRoot.get(root),key=Number(id),src=imageUrl(url);
    if(state&&Number.isSafeInteger(key)&&key>0&&src)state.images.set(key,src);
  }
  function syncArtwork(root){
    const state=artworkByRoot.get(root);
    root.querySelectorAll('.mobishop-category-row').forEach(row=>{
      const id=Number(q(row,'.mobishop-category-image-id')?.value)||0;
      const box=q(row,'.mobishop-category-image');if(!box)return;
      const src=id>0?state?.images.get(id):imageUrl(row.dataset.defaultImage);
      // An unresolved selected ID must not masquerade as the website image.
      box.dataset.artworkId=String(id);
      if(src){const img=el(root.ownerDocument,'img');img.src=src;img.alt='';box.replaceChildren(img);box.removeAttribute('title');}
      else {box.replaceChildren(el(root.ownerDocument,'span','dashicons dashicons-format-image'));if(id>0)box.title='Selected image could not be loaded. Choose it again or use the website image.';else box.removeAttribute('title');}
    });
  }
  function normalize(items) {
    const map=new Map();
    for(const item of Array.isArray(items)?items:[]){const id=Number(item?.id);if(!Number.isSafeInteger(id)||id<1)continue;
      map.set(id,{id,name:String(item.name||''),parent:Number(item.parent)||0,count:Number(item.count)||0,image:imageUrl(item.image_url||item.image)});}
    for(const item of map.values()){let parent=item.parent;const seen=new Set([item.id]);while(parent){if(seen.has(parent)||!map.has(parent)){item.parent=0;break;}seen.add(parent);parent=map.get(parent).parent;}}
    return Array.from(map.values());
  }
  function prepare(root){
    const area=q(root,'.mobishop-category-items');if(!area)return;
    area.querySelectorAll('.mobishop-category-list,.kidia-menu-layout,.kidia-menu-tools').forEach(n=>n.remove());
    area.dataset.menuReady='loading';
    const status=el(root.ownerDocument,'p','kidia-category-source','Loading categories from your connected store…');
    status.setAttribute('role','status');area.append(status);
    installDesigns(root);
    if(!root.dataset.categoryRefreshReady){root.dataset.categoryRefreshReady='1';scope.addEventListener('message',event=>{
      if(event.source!==scope.parent||event.origin!==scope.location.origin||event.data?.type!=='kidia:catalog-update')return;
      refresh(root,event.data.store||{});
    });}
  }
  function hydrate(root,store,settings,identity,artwork){
    const area=q(root,'.mobishop-category-items');if(!area)return;
    receiveArtwork(root,store,artwork||store.category_artwork);
    const colorName='category_general[name_highlight_color]';
    const brand=String(identity?.primary_color||'');
    if(settings&&/^#[0-9a-f]{6}$/i.test(brand)){
      const entries=Array.isArray(settings.entries)?settings.entries:[];
      const saved=entries.filter(([name])=>name===colorName).at(-1)?.[1];
      // A saved custom color always wins, including a previously chosen pale color.
      if(!/^#[0-9a-f]{6}$/i.test(String(saved||'')))
        settings.entries=[...entries.filter(([name])=>name!==colorName),[colorName,brand]];
    }
    if(settings?.entries)savedCategories.set(root,settings.entries.filter(([name])=>name.startsWith('categories[')));
    if(!Array.isArray(store.category_items)&&area.querySelector('.mobishop-category-row'))return false;
    const items=normalize(store.category_items);
    const signature=JSON.stringify([store.public_id,items]);
    if(area.dataset.catalogSignature===signature){syncArtwork(root);return false;}
    // Only the current connector's category IDs may have form controls. Never
    // clone captured merchant rows, even when the connector returns no records.
    area.querySelectorAll('.mobishop-category-list,.kidia-menu-layout,.kidia-menu-tools').forEach(n=>n.remove());
    area.removeAttribute('data-menu-ready');
    area.dataset.catalogSignature=signature;
    const appearance=q(root,'.kidia-category-appearance');
    if(appearance){const general=q(appearance,'.mobishop-category-general');if(general)appearance.replaceWith(general);}
    const doc=root.ownerDocument;
    const status=q(area,'.kidia-category-source')||el(doc,'p','kidia-category-source');
    status.setAttribute('role','status');
    let host='';try{host=new URL(store.url).hostname;}catch(_){}
    status.textContent=items.length?`${items.length} categories from ${host||'your connected store'}`
      :store.items_error?'Categories are temporarily unavailable. Retrying automatically…':'No categories in the connected store.';
    if(!status.parentNode)area.prepend(status);
    const byParent=new Map();items.forEach(item=>{if(!byParent.has(item.parent))byParent.set(item.parent,[]);byParent.get(item.parent).push(item);});
    function field(card,id,key,value,cls,type='hidden'){
      const input=el(doc,'input',cls);input.type=type;input.name=`categories[${id}][${key}]`;input.value=String(value);card.append(input);return input;
    }
    function level(parent){const list=el(doc,'ul','mobishop-category-list');list.dataset.parentId=String(parent);
      for(const [order,item] of (byParent.get(parent)||[]).entries()){
        const row=el(doc,'li','mobishop-category-row');row.dataset.termId=String(item.id);row.dataset.defaultName=item.name;row.dataset.defaultImage=item.image;
        const card=el(doc,'div','mobishop-category-card');row.append(card);
        card.append(el(doc,'span','dashicons dashicons-move mobishop-category-handle'));
        const artwork=el(doc,'div','mobishop-category-image');if(item.image){const img=el(doc,'img');img.src=item.image;img.alt='';artwork.append(img);}else artwork.append(el(doc,'span','dashicons dashicons-format-image'));card.append(artwork);
        const name=el(doc,'div','mobishop-category-name');const label=el(doc,'label','','App display name');label.htmlFor='category-name-'+item.id;name.append(label);
        const input=field(name,item.id,'name','','mobishop-category-name-input','text');input.id=label.htmlFor;input.placeholder=item.name;
        name.append(el(doc,'small','',item.name));card.append(name);
        field(card,item.id,'order',order,'mobishop-category-order');field(card,item.id,'image_id',0,'mobishop-category-image-id');
        const actions=el(doc,'div','mobishop-category-image-actions');for(const [cls,title] of [['mobishop-category-image-button','Change image'],['mobishop-category-image-clear','Use website image']]){const b=el(doc,'button','button '+cls,title);b.type='button';actions.append(b);}card.append(actions);
        const visibility=el(doc,'label','mobishop-category-visibility mobishop-page-master-toggle');field(visibility,item.id,'hidden',1,'');const check=field(visibility,item.id,'hidden',0,'','checkbox');check.checked=true;check.setAttribute('aria-label','Show '+item.name);card.append(visibility);
        if(byParent.has(item.id)){const children=el(doc,'div','mobishop-category-children');children.hidden=true;children.append(level(item.id));row.append(children);}
        list.append(row);
      }return list;
    }
    area.append(level(0));
    return true;
  }
  function refresh(root,store){
    if(!Array.isArray(store.category_items)||store.items_error&&!store.category_items.length)return;
    const previousOwner=artworkByRoot.get(root)?.owner;
    const sameStore=previousOwner==null||previousOwner===String(store.public_id||'');
    const hadRows=Boolean(q(root,'.mobishop-category-row'));
    const draft=!sameStore?[]:hadRows?Array.from(new scope.FormData(root.closest('form')||q(root,'form'))).filter(([name])=>name.startsWith('categories[')):(savedCategories.get(root)||[]);
    const open=Boolean(q(root,'.kidia-category-appearance')?.open);
    if(!hydrate(root,store))return;
    scope.KidiaCategoryMenu?.init();
    const groups=new Map();for(const [name,value] of draft){if(!groups.has(name))groups.set(name,[]);groups.get(name).push(String(value));}
    for(const input of root.querySelectorAll('input[name]')){const values=groups.get(input.name);if(!values)continue;if(input.type==='checkbox'||input.type==='radio')input.checked=values.includes(input.value);else if(!(input.type==='hidden'&&input.name.endsWith('[hidden]')))input.value=values[values.length-1];}
    scope.KidiaCategoryMenu?.restore();
    root.querySelectorAll('.mobishop-category-name-input').forEach(input=>input.dispatchEvent(new Event('input',{bubbles:true})));
    syncArtwork(root);
    const appearance=q(root,'.kidia-category-appearance');if(appearance)appearance.open=open;
    q(root,'.mobishop-category-name-input')?.dispatchEvent(new Event('change',{bubbles:true}));
  }
  function installDesigns(root){
    installNameHighlight(root);
    installNamePadding(root);
    installViewAll(root);
    const navigation=q(root,'[name="category_general[navigation_mode]"]');
    if(navigation&&!Array.from(navigation.options).some(option=>option.value==='products_with_children')){
      const option=el(root.ownerDocument,'option','','Subcategories above products');
      option.value='products_with_children';navigation.append(option);
    }
    installNavigationHelp(root,navigation);
    const select=q(root,'[name="category_general[category_layout]"]');if(!select||q(root,'.kidia-category-designs'))return;
    const doc=root.ownerDocument;const current=select.value;
    select.replaceChildren(...designs.map(d=>{const option=el(doc,'option','',d.title);option.value=d.id;return option;}));select.value=current||'default';
    select.hidden=true;select.tabIndex=-1;select.setAttribute('aria-hidden','true');
    const oldLabel=select.closest('label');if(oldLabel){oldLabel.hidden=true;oldLabel.classList.add('kidia-category-layout-field');}
    const section=el(doc,'section','kidia-category-designs');section.append(el(doc,'h3','','Choose a category design'),el(doc,'p','',`${designs.length} useful layouts. Choose the one that fits your catalog.`));
    const grid=el(doc,'div','kidia-category-design-grid');grid.setAttribute('role','group');grid.setAttribute('aria-label','Category designs');section.append(grid);
    function update(){grid.querySelectorAll('button').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset.design===select.value)));}
    function apply(id){const preset=designs.find(d=>d.id===id);if(!preset)return;
      for(const [key,value] of Object.entries(preset.settings)){
        root.querySelectorAll(`[name="category_general[${key}]"]`).forEach(f=>{if(f.type==='checkbox')f.checked=Boolean(value);else f.value=String(value);});
      }
      update();select.dispatchEvent(new Event('input',{bubbles:true}));select.dispatchEvent(new Event('change',{bubbles:true}));
      select.closest('form')?.dispatchEvent(new CustomEvent('mobishop:dirty',{bubbles:true}));
    }
    for(const design of designs){const button=el(doc,'button','kidia-category-design');button.type='button';button.dataset.design=design.id;
      const sample=el(doc,'span','kidia-category-sample is-'+design.id);sample.setAttribute('aria-hidden','true');for(let i=0;i<6;i++){const tile=el(doc,'i');tile.append(el(doc,'b'),el(doc,'em'));sample.append(tile);}button.append(sample,el(doc,'strong','',design.title),el(doc,'small','',design.description));button.onclick=()=>apply(design.id);grid.append(button);}
    const general=q(root,'.mobishop-category-general');general.prepend(section);select.addEventListener('change',update);root.addEventListener('change',update);update();
    // Keep the hidden form value for saved themes; the gallery is the only picker.
    if(!doc.getElementById('kidia-category-designer-style')){const style=el(doc,'style');style.id='kidia-category-designer-style';style.textContent=`
      .kidia-category-designs{margin:0 0 22px;padding:18px;background:#f6faf9;border:1px solid #cfdfdb;border-radius:16px}.kidia-category-designs h3{margin:0 0 6px!important}.kidia-category-designs p{margin:0 0 16px!important;color:#647873}.kidia-category-design-grid{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:12px}.kidia-category-design{padding:12px;border:1px solid #cbded8;border-radius:13px;background:#fff;color:#23433a;text-align:start;cursor:pointer;display:grid;gap:6px;min-width:0}.kidia-category-design[aria-pressed=true]{border:2px solid #287f6d;padding:11px;box-shadow:0 0 0 3px #e2f2ed;background:#f0f9f6}.kidia-category-design:focus-visible{outline:3px solid #319c85;outline-offset:3px}.kidia-category-design strong{font-size:14px}.kidia-category-design small{font-size:12px;line-height:1.45;color:#60756e}.kidia-category-sample{display:grid;gap:5px;background:#eef3f1;border-radius:8px;padding:10px;height:108px;box-sizing:border-box;overflow:hidden}.kidia-category-sample i{display:flex;align-items:center;gap:6px;background:white;border-radius:4px;padding:4px;min-height:0}.kidia-category-sample b{display:block;background:#b3d7ca;width:25%;height:100%;min-height:9px;border-radius:3px}.kidia-category-sample em{display:block;background:#83aa9e;width:45%;height:4px;border-radius:4px}.kidia-category-sample.is-default i:nth-child(n+4){display:none}.kidia-category-sample.is-visual_grid{grid-template-columns:repeat(2,1fr)}.kidia-category-sample.is-visual_grid i{flex-direction:column}.kidia-category-sample.is-visual_grid b{width:100%;flex:1}.kidia-category-sample.is-visual_grid i:nth-child(n+5){display:none}.kidia-category-sample.is-circular_grid{grid-template-columns:repeat(3,1fr)}.kidia-category-sample.is-circular_grid i{flex-direction:column;background:none}.kidia-category-sample.is-circular_grid b{width:25px;height:25px;border-radius:50%}.kidia-category-sample.is-circular_grid em{width:80%}.kidia-category-sample.is-compact_grid{grid-template-columns:repeat(2,1fr)}.kidia-category-sample.is-sidebar{grid-template-columns:30% 1fr 1fr}.kidia-category-sample.is-sidebar i:nth-child(3n+1){background:#c1e0d5}.kidia-category-sample.is-sidebar i{flex-direction:column}.kidia-category-sample.is-sidebar b{width:80%;flex:1}.kidia-category-sample.is-image_banner{grid-template-rows:1fr 1fr}.kidia-category-sample.is-image_banner i{background:linear-gradient(115deg,#85b2a2,#cfdfb9);align-items:end}.kidia-category-sample.is-image_banner b{display:none}.kidia-category-sample.is-image_banner em{background:#fff;width:60%}.kidia-category-sample.is-image_banner i:nth-child(n+3){display:none}.kidia-category-source{color:#44675d;padding:10px 0}.kidia-category-design-grid button:hover{border-color:#287f6d}@media(max-width:700px){.kidia-category-design-grid{grid-template-columns:repeat(2,minmax(0,1fr))}}
      .kidia-category-designs button.kidia-category-design{display:grid!important;grid-template-columns:minmax(0,1fr)!important;grid-auto-flow:row!important;align-content:start!important;align-items:start!important;height:auto!important;min-height:195px;white-space:normal!important;gap:6px!important;direction:ltr;text-align:left!important}.kidia-category-designs .kidia-category-sample{display:grid!important;width:100%!important;min-width:0!important;flex:none!important}.kidia-category-designs .kidia-category-design strong,.kidia-category-designs .kidia-category-design small{display:block!important;width:100%!important;white-space:normal!important;text-align:left!important}
      .kidia-category-layout-field{display:none!important}.kidia-category-general select[name="category_general[category_layout]"]{display:none!important}
      .kidia-category-designs{padding:14px}.kidia-category-designs h3{font-size:18px!important}.kidia-category-designs p{font-size:12px!important;margin-bottom:12px!important}
      .kidia-category-design-grid{grid-template-columns:repeat(4,minmax(0,1fr));gap:9px}
      .kidia-category-designs button.kidia-category-design{min-height:158px;padding:9px!important;gap:5px!important;border-width:1px;box-shadow:none}
      .kidia-category-designs button.kidia-category-design[aria-pressed=true]{border-color:#287f6d;box-shadow:inset 0 0 0 1px #287f6d;background:#eef8f4}
      .kidia-category-designs .kidia-category-sample{height:76px;padding:7px;gap:4px}
      .kidia-category-designs .kidia-category-design strong{font-size:12px!important;line-height:1.3}
      .kidia-category-designs .kidia-category-design small{font-size:11px!important;line-height:1.35}
      .kidia-category-sample.is-circular_grid b{width:17px;height:17px;min-height:17px}
      .kidia-category-sample.is-top_tabs{grid-template-columns:repeat(3,1fr);grid-template-rows:12px 1fr 1fr}
      .kidia-category-sample.is-top_tabs:before{content:'';grid-column:1/-1;background:repeating-linear-gradient(90deg,#6b9e8d 0 28%,transparent 28% 34%);border-radius:3px}
      .kidia-category-sample.is-top_tabs i{flex-direction:column}.kidia-category-sample.is-top_tabs b{width:80%;flex:1}
      .kidia-category-sample.is-split_rows{grid-template-rows:1fr 1fr 1fr}.kidia-category-sample.is-split_rows i{flex-direction:row-reverse}.kidia-category-sample.is-split_rows b{width:48%}.kidia-category-sample.is-split_rows i:nth-child(n+4){display:none}
      .kidia-category-sample.is-grouped_shelves{grid-template-columns:repeat(3,1fr);grid-template-rows:8px 1fr 8px 1fr}.kidia-category-sample.is-grouped_shelves:before,.kidia-category-sample.is-grouped_shelves:after{content:'';grid-column:1/-1;background:#83aa9e;width:55%;border-radius:3px}.kidia-category-sample.is-grouped_shelves:after{grid-row:3}.kidia-category-sample.is-grouped_shelves i{flex-direction:column}.kidia-category-sample.is-grouped_shelves b{width:80%;flex:1}
      .kidia-category-sample.is-text_directory{gap:0}.kidia-category-sample.is-text_directory i{border-radius:0;border-bottom:1px solid #cdded8}.kidia-category-sample.is-text_directory b{display:none}.kidia-category-sample.is-text_directory em{width:70%;height:3px}
      .kidia-category-view-all{margin-top:16px;padding:14px;border:1px solid #cfdfdb;border-radius:12px;background:#f6faf9}
      .kidia-category-view-all h4{margin:0 0 12px;color:#23433a}
      .kidia-category-view-all-fields{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,220px),1fr));gap:14px}
      .mobishop-category-general .kidia-category-view-all-field{display:flex;flex-direction:column;align-items:stretch;gap:6px;margin:0;min-width:0}
      .mobishop-category-general .kidia-category-view-all-field select{box-sizing:border-box;width:100%;max-width:none;min-height:36px;margin:0}
      .kidia-category-option-help{display:block;color:#506a61;font-size:12px;font-weight:400;line-height:1.45;white-space:normal}
      @media(max-width:540px){.kidia-category-design-grid{grid-template-columns:repeat(2,minmax(0,1fr))}}
    `;doc.head.append(style);}
  }
  function installNameHighlight(root){
    const general=q(root,'.mobishop-category-general');
    if(!general||q(general,'[name="category_general[name_highlight_enabled]"]'))return;
    const doc=root.ownerDocument;
    const anchor=q(general,'[name="category_general[font_color]"]')?.closest('label');
    const toggle=el(doc,'label','','Highlight category names');
    const off=el(doc,'input');off.type='hidden';off.name='category_general[name_highlight_enabled]';off.value='0';
    const input=el(doc,'input');input.type='checkbox';input.name=off.name;input.value='1';
    toggle.append(off,input);
    const colorLabel=el(doc,'label','','Name highlight color');
    const color=el(doc,'input');color.type='color';color.name='category_general[name_highlight_color]';color.value='#eff8f5';colorLabel.append(color);
    if(anchor){anchor.after(toggle,colorLabel);}else{general.append(toggle,colorLabel);}
    // The ordinary form pipeline owns persistence, dirty state and preview updates.
  }
  function installNamePadding(root){
    const general=q(root,'.mobishop-category-general');
    if(!general||q(general,'[name="category_general[name_vertical_padding]"]'))return;
    const label=el(root.ownerDocument,'label','','Name strip vertical padding (px)');
    const input=el(root.ownerDocument,'input');
    input.type='number';input.name='category_general[name_vertical_padding]';
    input.min='0';input.max='24';input.step='1';input.value='7';label.append(input);
    const anchor=q(general,'[name="category_general[name_highlight_color]"]')?.closest('label');
    if(anchor)anchor.after(label);else general.append(label);
  }
  function optionHelp(doc,control,field,id,text){
    const note=el(doc,'small','kidia-category-option-help',text);
    note.id=id;
    field.append(note);
    const prior=control.getAttribute('aria-describedby');
    control.setAttribute('aria-describedby',prior?prior+' '+id:id);
  }
  function installNavigationHelp(root,navigation){
    const doc=root.ownerDocument;
    const navField=navigation?.closest('label');
    if(navField&&!q(navField,'.kidia-category-option-help')){
      const title='When a customer taps a category';
      const text=Array.from(navField.childNodes).find(node=>node.nodeType===3&&node.textContent.trim());
      if(text)text.textContent=title;
      else navField.prepend(el(doc,'span','',title));
      navigation.setAttribute('aria-label',title);
      for(const option of navigation.options){
        if(option.value==='expand_inline')option.textContent='Expand subcategories here';
        if(option.value==='separate_page')option.textContent='Open a separate screen';
      }
      optionHelp(doc,navigation,navField,'kidia-category-navigation-help','Controls where subcategories open. A category without subcategories opens its products.');
    }
    const arrow=q(root,'input[type="checkbox"][name="category_general[show_arrow]"]');
    const arrowField=arrow?.closest('label');
    if(arrowField&&!q(arrowField,'.kidia-category-option-help')){
      const title='Show arrows on category cards';
      const heading=q(arrowField,'b');
      if(heading)heading.textContent=title;
      else arrowField.prepend(el(doc,'b','',title));
      arrow.setAttribute('aria-label',title);
      optionHelp(doc,arrow,arrowField,'kidia-category-arrow-help','On shows the arrow. Off hides it. The card still opens when tapped.');
    }
  }
  function installViewAll(root){
    const general=q(root,'.mobishop-category-general');
    if(!general||q(general,'[name="category_general[root_view_all_mode]"]'))return;
    const doc=root.ownerDocument;
    const section=el(doc,'section','kidia-category-view-all');
    const heading=el(doc,'h4','','View all button');
    heading.id='kidia-category-view-all-title';
    section.setAttribute('aria-labelledby',heading.id);
    const fields=el(doc,'div','kidia-category-view-all-fields');
    section.append(heading,fields);
    for(const [key,title,choices,help] of [
      ['root_view_all_mode','On the main Categories screen',[['hidden','Hide heading and button'],['visible','Show heading and button']],
        'Show displays the Categories heading and the button to open all products. View all still appears inside a category.'],
      ['view_all_style','Button appearance',[['outline','Outline only'],['soft','Tinted background']],
        'Applies to the button on the main screen and inside categories.']
    ]){
      const label=el(doc,'label','kidia-category-view-all-field');
      const name=el(doc,'strong','',title);
      name.id='kidia-category-label-'+key;
      const select=el(doc,'select');select.name=`category_general[${key}]`;
      select.setAttribute('aria-labelledby',name.id);
      for(const [value,text] of choices){const option=el(doc,'option','',text);option.value=value;select.append(option);}
      label.append(name,select);
      optionHelp(doc,select,label,'kidia-category-help-'+key,help);
      fields.append(label);
    }
    general.append(section);
  }
  const api={designs,normalize,prepare,hydrate,refresh,installDesigns,syncArtwork,rememberArtwork};scope.KidiaCategoryDesigner=api;
  if(typeof module!=='undefined')module.exports=api;
})(typeof window==='undefined'?globalThis:window);
