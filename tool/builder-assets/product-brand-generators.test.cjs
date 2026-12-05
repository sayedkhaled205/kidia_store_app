'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const service=require('./patch-product-brand-source.cjs'),controller=require('./patch-product-brand-controller.cjs');
const task=process.env.KIDIA_BRAND_TASK;if(!task)throw Error('Set KIDIA_BRAND_TASK to reviewed source snapshots.');
for(const [label,generator,file] of [['SBD',service,'app/Services/SavedBuilderNativeDesign.php'],['Dashboard',controller,'app/Http/Controllers/Portal/DashboardController.php']]){
  test(label+' final layer is pinned to exact current source and produces frozen reviewed candidate',()=>{
    const before=fs.readFileSync(path.join(task,'baseline',file)),after=fs.readFileSync(path.join(task,'workspace',file));
    assert.equal(generator.sha(before),generator.SOURCE_SHA256);assert.equal(generator.sha(after),generator.OUTPUT_SHA256);
    assert.equal(generator.transform(before),after.toString('utf8'));assert.throws(()=>generator.transform(Buffer.concat([before,Buffer.from('\n')])));
    assert.throws(()=>generator.patch(after.toString('utf8')),'must reject a duplicate or ambiguous transform');
  });
}
test('new product definitions and block/bridge mirrors agree while retaining established connector code',()=>{
  const root=path.resolve(__dirname,'../..');
  for(const file of ['api/class-product-brand-bridge.php','includes/blocks/class-mobishop-product-grid-block.php','includes/class-mobishop-page-layout-store.php']){
    const source=fs.readFileSync(path.join(root,'mobishop',file),'utf8');
    const mirror=fs.readFileSync(path.join(root,'connectors/woocommerce/source',file),'utf8');
    const productDefinition=text=>file.endsWith('page-layout-store.php')?text.slice(text.indexOf('public static function product_grid_definition('),text.indexOf('private static function product_grid_fields(')):text;
    assert.equal(productDefinition(source).replaceAll('\r\n','\n').replaceAll("'mobishop'","'mobi2app-connector'"),productDefinition(mirror).replaceAll('\r\n','\n'),file);
    assert.equal(fs.readFileSync(path.join(task,'workspace/connector',file),'utf8'),mirror,file+' private candidate');
  }
});
