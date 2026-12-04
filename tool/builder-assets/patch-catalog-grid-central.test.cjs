'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process');
const generator=require('./patch-catalog-grid-central.cjs');
const baseline=process.env.KIDIA_CENTRAL_BASELINE;
const contractPath=process.env.KIDIA_CATALOG_CONTRACT;
const fixtureRoot=process.env.KIDIA_CENTRAL_FIXTURES;
const outputRoot=process.env.KIDIA_CENTRAL_TEST_OUTPUT;
const php=process.env.MOBISHOP_TEST_PHP;
if(!baseline||!contractPath||!fixtureRoot||!outputRoot||!php)throw new Error('Set KIDIA_CENTRAL_BASELINE, KIDIA_CATALOG_CONTRACT, KIDIA_CENTRAL_FIXTURES, KIDIA_CENTRAL_TEST_OUTPUT and MOBISHOP_TEST_PHP to existing local fixtures/runtime.');
const source=fs.readFileSync(baseline),contractBytes=fs.readFileSync(contractPath),contract=JSON.parse(contractBytes);
const expected=fs.readFileSync(path.join(fixtureRoot,'app/Services/SavedBuilderNativeDesign.php'));
fs.mkdirSync(outputRoot,{recursive:true});
const run=fs.mkdtempSync(path.join(outputRoot,'run-'));
const output=path.join(run,'app/Services/SavedBuilderNativeDesign.php');
const clone=value=>JSON.parse(JSON.stringify(value));

test('reviewed baseline plus exported editor schema reproduces the exact reviewed PHP runtime',()=>{
  assert.equal(generator.sha(source),generator.SOURCE_SHA256);
  assert.equal(generator.sha(expected),generator.OUTPUT_SHA256);
  assert.equal(generator.transform(source,contract),expected.toString('utf8'));
  const specs=generator.canonicalSpecs(contract);
  assert.equal(Object.keys(specs).length,58);
  assert.ok(!Object.hasOwn(specs,'share_style_across_app'));
  for(const spec of Object.values(specs))assert.ok(!Object.hasOwn(spec,'default')&&!Object.hasOwn(spec,'step'));
});
test('editor defaults, labels, option labels and step constraints never change the runtime',()=>{
  const altered=clone(contract);
  for(const field of altered.catalog_fields){field.default={ignored:true};field.step='changed';field.label='Different editor label';if(field.options&&!Array.isArray(field.options))for(const key of Object.keys(field.options))field.options[key]='Translated option';}
  altered.controls='Different canonical PHP HTML';altered.definition={};
  assert.equal(generator.transform(source,altered),expected.toString('utf8'));
});
test('schema field count, duplicate keys, unknown types and changed ranges/options fail closed',()=>{
  const mutations=[c=>c.catalog_fields.pop(),c=>c.catalog_fields[1].key=c.catalog_fields[0].key,c=>c.catalog_fields[0].type='html',c=>c.catalog_fields.find(f=>f.type==='number').max++,c=>c.catalog_fields.find(f=>f.type==='select').options.unreviewed='New option',c=>c.catalog_fields.reverse()];
  for(const mutate of mutations){const altered=clone(contract);mutate(altered);assert.throws(()=>generator.transform(source,altered),/58 exported|Unhandled|schema changed/);}
});
test('source fingerprint and replacement anchors reject drift or ambiguity',()=>{
  assert.throws(()=>generator.transform(Buffer.concat([source,Buffer.from('\n')]),contract),/Pinned central source/);
  assert.throws(()=>generator.replace('no match','anchor','new'),/Non-unique source anchor/);
  assert.throws(()=>generator.replace('anchor and anchor','anchor','new'),/Non-unique source anchor/);
});
test('three-argument CLI writes the reviewed output and reports exact hashes without modifying inputs',()=>{
  const result=cp.spawnSync(process.execPath,[path.join(__dirname,'patch-catalog-grid-central.cjs'),baseline,contractPath,output],{encoding:'utf8'});
  assert.equal(result.status,0,result.stderr);const report=JSON.parse(result.stdout);
  assert.equal(report.source_sha256,generator.SOURCE_SHA256);assert.equal(report.output_sha256,generator.OUTPUT_SHA256);assert.equal(report.field_count,58);
  assert.deepEqual(fs.readFileSync(output),expected);assert.deepEqual(fs.readFileSync(baseline),source);assert.deepEqual(fs.readFileSync(contractPath),contractBytes);
  assert.deepEqual(generator.prepare(baseline,contractPath,output),report);
});
test('CLI usage errors and changed source do not produce a candidate',()=>{
  const entry=path.join(__dirname,'patch-catalog-grid-central.cjs');
  const usage=cp.spawnSync(process.execPath,[entry],{encoding:'utf8'});assert.equal(usage.status,1);assert.match(usage.stderr,/Usage:/);
  const changed=path.join(run,'changed.php'),target=path.join(run,'rejected.php');fs.writeFileSync(changed,Buffer.concat([source,Buffer.from('\n')]));
  const result=cp.spawnSync(process.execPath,[entry,changed,contractPath,target],{encoding:'utf8'});assert.equal(result.status,1);assert.match(result.stderr,/Pinned central source/);assert.equal(fs.existsSync(target),false);
});
test('input paths and unrelated existing output cannot be overwritten',()=>{
  assert.throws(()=>generator.prepare(baseline,contractPath,baseline),/separate files/);
  assert.throws(()=>generator.prepare(baseline,contractPath,contractPath),/separate files/);
  const other=path.join(run,'unrelated.php');fs.writeFileSync(other,'untouched');assert.throws(()=>generator.prepare(baseline,contractPath,other),/Existing output differs/);assert.equal(fs.readFileSync(other,'utf8'),'untouched');
});
test('generated PHP passes lint and the existing central runtime/legacy fixture suite',()=>{
  generator.prepare(baseline,contractPath,output);
  const tests=path.join(run,'tests');fs.mkdirSync(path.join(tests,'fixtures'),{recursive:true});
  for(const relative of ['catalog-grid-contract-test.php','fixtures/product-grid-contract.json'])fs.copyFileSync(path.join(fixtureRoot,'tests',relative),path.join(tests,relative));
  const lint=cp.spawnSync(php,['-l',output],{encoding:'utf8'});assert.equal(lint.status,0,lint.stdout+lint.stderr);
  const args=[path.join(tests,'catalog-grid-contract-test.php'),baseline];
  if(process.env.KIDIA_CENTRAL_WP_FIXTURES)args.push(process.env.KIDIA_CENTRAL_WP_FIXTURES);
  const result=cp.spawnSync(php,args,{encoding:'utf8'});assert.equal(result.status,0,result.stdout+result.stderr);const report=JSON.parse(result.stdout.trim());
  assert.ok(report.passed>=900);assert.equal(report.catalog_fields,58);assert.equal(report.baseline_checked,true);
  if(process.env.KIDIA_CENTRAL_WP_FIXTURES)assert.equal(report.wp_adapter_checked,true);
  fs.writeFileSync(path.join(outputRoot,'php-fixture-result.json'),JSON.stringify(report,null,2)+'\n');
});
