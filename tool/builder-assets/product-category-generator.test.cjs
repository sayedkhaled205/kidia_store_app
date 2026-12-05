'use strict';
const {test}=require('node:test'),assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),os=require('node:os'),cp=require('node:child_process');
const layer=require('./patch-product-category-command.cjs');
const baseline=process.env.KIDIA_CATEGORY_BASELINE,runtime=process.env.KIDIA_CATEGORY_RUNTIME,schema=process.env.KIDIA_CATEGORY_SCHEMA,php=process.env.MOBISHOP_TEST_PHP;
if(!baseline||!runtime||!schema||!php)throw Error('Set KIDIA_CATEGORY_BASELINE, KIDIA_CATEGORY_RUNTIME, KIDIA_CATEGORY_SCHEMA and MOBISHOP_TEST_PHP.');
const source=fs.readFileSync(baseline),candidate=fs.readFileSync(runtime);
test('final command layer reproduces the pinned post-arrow candidate byte-for-byte',()=>{
  assert.equal(layer.sha(source),layer.SOURCE_SHA256);assert.equal(layer.sha(candidate),layer.OUTPUT_SHA256);
  assert.equal(layer.transform(source),candidate.toString('utf8'));
  const reverse=candidate.toString('utf8').replace(layer.PRODUCT_COMMAND_SETTINGS,'').replace('                    self::productCommandSettings($block);',
    "                    self::productLayout($block['settings']);\n                    if (array_key_exists('products_per_page', $block['settings'])) self::homeSettings('product_grid', $block['settings']);");
  assert.equal(reverse,source.toString('utf8'),'all other methods, schemas and publication semantics are byte-identical');
});
test('historical Catalog and following navigation stage retain their original shared pin',()=>{
  const catalog=require('./patch-catalog-grid-central.cjs'),navigation=require('./patch-product-grid-navigation-central.cjs');
  assert.equal(catalog.OUTPUT_SHA256,'990b415c59162efc2179f7d6e589f86ad86f4be82e3e6eb148705894ec92ecab');
  assert.equal(navigation.SOURCE_SHA256,catalog.OUTPUT_SHA256);
  assert.throws(()=>layer.transform(Buffer.concat([source,Buffer.from('\n')])),/Pinned post-arrow/);
  assert.throws(()=>layer.patchProductCategoryCommand(candidate.toString('utf8')),/Non-unique source anchor/);
});
test('explicit final-layer CLI preserves inputs and refuses unrelated output',()=>{
  const directory=fs.mkdtempSync(path.join(os.tmpdir(),'kidia-category-generator-')),output=path.join(directory,'candidate.php');
  const report=layer.prepare(baseline,output);assert.equal(report.output_sha256,layer.OUTPUT_SHA256);
  assert.deepEqual(fs.readFileSync(output),candidate);assert.deepEqual(fs.readFileSync(baseline),source);
  assert.deepEqual(layer.prepare(baseline,output),report);assert.throws(()=>layer.prepare(baseline,baseline),/separate/);
  const unrelated=path.join(directory,'unrelated.php');fs.writeFileSync(unrelated,'untouched');assert.throws(()=>layer.prepare(baseline,unrelated),/Existing output differs/);assert.equal(fs.readFileSync(unrelated,'utf8'),'untouched');
  const cli=cp.spawnSync(process.execPath,[path.join(__dirname,'patch-product-category-command.cjs'),baseline,output],{encoding:'utf8'});
  assert.equal(cli.status,0,cli.stderr);assert.deepEqual(JSON.parse(cli.stdout),report);
});
test('generated final layer passes the complete focused PHP command/projection matrix',()=>{
  const result=cp.spawnSync(php,[path.join(__dirname,'product-category-save-gate-test.php'),runtime,schema],{encoding:'utf8'});
  assert.equal(result.status,0,result.stdout+result.stderr);const report=JSON.parse(result.stdout);assert.equal(report.passed,report.total);assert(report.total>=329);assert.deepEqual(report.failures,[]);
});
