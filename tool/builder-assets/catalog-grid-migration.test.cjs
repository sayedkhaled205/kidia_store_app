const test = require('node:test');
const assert = require('node:assert/strict');
require('./catalog-grid-migration.js');
const {upgrade} = globalThis.KidiaCatalogGridMigration;
const fields = ['columns','card_radius','show_name','margin_top','space_up','space_down','products_per_page','price_color'].map(key=>({key}));
const catalog = {columns:2,card_radius:8,show_name:true,margin_top:0,space_up:0,space_down:0,products_per_page:12,price_color:'#4ea999'};
test('migrates existing section without changing selection, identity-independent data or saved false/zero',()=>{
  const old = {source:'manual',product_ids:'42,17',limit:'all',title_ar:'منتجات',columns:3,card_radius:20,show_name:false,margin_top:0,space_up:17,space_down:9};
  const output=upgrade(old,{known:true,enabled:true,settings:catalog},fields);
  assert.deepEqual(output,{...old,card_radius:8,products_per_page:12,price_color:'#4ea999'});
  assert.equal(old.products_per_page,undefined);
});
test('independent old appearance is preserved; missing fields use actual Catalog values',()=>{
  assert.deepEqual(upgrade({card_radius:0},{known:true,enabled:false,settings:catalog},fields),{...catalog,card_radius:0});
});
test('a migrated section never changes when Catalog changes or becomes unavailable',()=>{
  const saved={...catalog,products_per_page:16,price_color:'#123456'};
  assert.strictEqual(upgrade(saved,null,fields),saved);
  assert.strictEqual(upgrade(saved,{known:true,enabled:true,settings:{}},fields),saved);
});
test('missing Catalog data fails before using captured fixture defaults',()=>{
  for(const status of [null,{known:false},{known:true,settings:{}},{known:true,settings:{...catalog,price_color:undefined}}]) {
    if(status?.settings && Object.hasOwn(status.settings,'price_color')) delete status.settings.price_color;
    assert.throws(()=>upgrade({},status,fields),/Catalog Product Grid/);
  }
});
