'use strict';
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const SOURCE_SHA256 = '9d6df2204d9f389ca2d2a16af8c26678d0e211c5c29192e2898c406514da3d2b';
const SPEC_SHA256 = 'ca7cac3be6c9fa108e2e3479fb9621b8c54751076711434182a0e8490bed6161';
const OUTPUT_SHA256 = '990b415c59162efc2179f7d6e589f86ad86f4be82e3e6eb148705894ec92ecab';
const sha = value => crypto.createHash('sha256').update(value).digest('hex');
function replace(input, from, to) {
  if (input.split(from).length !== 2) throw new Error('Non-unique source anchor: ' + from.slice(0,80));
  return input.replace(from,to);
}
function canonicalSpecs(contract) {
  const fields = contract && contract.catalog_fields;
  if (!Array.isArray(fields) || fields.length !== 58 || new Set(fields.map(field=>field.key)).size !== 58) throw new Error('Expected exactly 58 exported Catalog fields');
  const specs = Object.fromEntries(fields.map(field => {
    if (!field || typeof field.key !== 'string' || !/^[a-z][a-z0-9_]*$/.test(field.key)) throw new Error('Invalid Catalog field key');
    if (!['number','select','product_position','checkbox','color','text'].includes(field.type)) throw new Error('Unhandled canonical type');
    const spec = {type:field.type};
    if (field.type === 'number') { spec.min=field.min; spec.max=field.max; }
    if (field.type === 'select' || field.type === 'product_position') spec.options=Object.keys(field.options || {});
    return [field.key,spec];
  }));
  // Runtime validation uses types, ranges and enum keys only. Editor defaults,
  // labels, HTML controls and step constraints must never enter saved state.
  if (sha(JSON.stringify(specs)) !== SPEC_SHA256) throw new Error('Reviewed Catalog runtime schema changed');
  return specs;
}
function transform(sourceBytes, contract) {
  if (sha(sourceBytes) !== SOURCE_SHA256) throw new Error('Pinned central source changed');
  const specs = canonicalSpecs(contract);
let output=sourceBytes.toString('utf8').replace(/\r\n/g,'\n');
const declaration = '    public const REVISION = \'saved-native-design83-all3\';';
output = replace(output, declaration, declaration+'\n    // Generated from the shared Product Grid definition; defaults stay in the editor.\n    private const CATALOG_GRID_FIELDS_JSON = \''+JSON.stringify(specs)+'\';');
// Use plain PHP single-quoted JSON; the exported enums contain no apostrophes.
if (JSON.stringify(specs).includes("'")) throw new Error('PHP JSON literal escaping required');
const oldGate = "                if (($block['type'] ?? null) === 'product_grid' && is_array($block['settings'] ?? null)) self::productLayout($block['settings']);";
const newGate = `                if (($block['type'] ?? null) === 'product_grid' && is_array($block['settings'] ?? null)) {
                    self::productLayout($block['settings']);
                    if (array_key_exists('products_per_page', $block['settings'])) self::homeSettings('product_grid', $block['settings']);
                }`;
output = replace(output,oldGate,newGate);
output = replace(output,"                $data['limit'] = $settings['limit'];", "                $data['limit'] = $settings['limit'];\n                if (array_key_exists('products_per_page', $settings)) $data['catalog_settings'] = self::catalogGridSettings($settings);");
const methods = `    /** New Catalog controls are explicit saved state; never default an incomplete migration. */
    private static function catalogGridSettings(array $settings): array
    {
        $out = [];
        foreach (json_decode(self::CATALOG_GRID_FIELDS_JSON, true, 32, JSON_THROW_ON_ERROR) as $key => $field) {
            if (!array_key_exists($key, $settings)) self::fail('Saved Home Product Grid is missing Catalog field '.$key.'.');
            $value = $settings[$key];
            $name = 'Home Product Grid '.$key;
            switch ($field['type']) {
                case 'checkbox': $value = self::boolean($value === '' ? false : $value, $name); break;
                case 'number':
                    $value = self::number($value, $name);
                    if ($value < $field['min'] || $value > $field['max']) self::fail('Saved '.$name.' is outside its Catalog range.');
                    break;
                case 'select':
                case 'product_position':
                    if (!is_string($value) || !in_array($value, $field['options'], true)) self::fail('Saved '.$name.' has an unsupported Catalog option.');
                    break;
                case 'color':
                    if (!is_string($value) || !preg_match('/^#(?:[a-fA-F0-9]{3}|[a-fA-F0-9]{6})$/D', $value)) self::fail('Saved '.$name.' must be a Catalog hex color.');
                    break;
                default:
                    if (!is_string($value)) self::fail('Saved '.$name.' must remain text.');
            }
            $out[$key] = $value;
        }
        return $out;
    }

`;
output = replace(output,'    private static function homeSettings(string $type, array $settings): array\n',methods+'    private static function homeSettings(string $type, array $settings): array\n');
output = replace(output,"        $types = json_decode(self::HOME_FIELD_TYPES_JSON, true, 64, JSON_THROW_ON_ERROR)[$type] ?? [];", `        $types = json_decode(self::HOME_FIELD_TYPES_JSON, true, 64, JSON_THROW_ON_ERROR)[$type] ?? [];
        $catalogGrid = $type === 'product_grid' && array_key_exists('products_per_page', $settings);
        if ($type === 'product_grid') {
            foreach (json_decode(self::CATALOG_GRID_FIELDS_JSON, true, 32, JSON_THROW_ON_ERROR) as $key => $field) $types[$key] = $field['type'];
        }`);
const homeStart = output.indexOf('    private static function homeSettings(');
const homeEnd = output.indexOf('    public static function catalogQuery(', homeStart);
const homeSource = output.slice(homeStart, homeEnd);
output = output.slice(0,homeStart) + replace(homeSource,"            if ($key === 'card_outline_color') self::color($value, 'product outline color');", "            if ($key === 'card_outline_color' && !$catalogGrid) self::color($value, 'product outline color');") + output.slice(homeEnd);
output = replace(output,"        if ($type === 'product_grid') self::productLayout($settings);", "        if ($type === 'product_grid') self::productLayout($settings);\n        if ($catalogGrid) self::catalogGridSettings($settings);");
  if (sha(output) !== OUTPUT_SHA256) throw new Error('Generated runtime differs from the reviewed Catalog patch');
  return output;
}
function prepare(baselineFile, contractFile, outputFile) {
  const names = [baselineFile,contractFile,outputFile].map(name=>path.resolve(name));
  if (new Set(names.map(name=>process.platform === 'win32' ? name.toLowerCase() : name)).size !== 3) throw new Error('Baseline, contract and output must be separate files');
  const source = fs.readFileSync(names[0]), contractBytes=fs.readFileSync(names[1]);
  const output = transform(source,JSON.parse(contractBytes));
  // An existing identical candidate is reusable; unrelated files are never overwritten.
  if (fs.existsSync(names[2])) {
    if (sha(fs.readFileSync(names[2])) !== OUTPUT_SHA256) throw new Error('Existing output differs; choose a new output path');
  } else {
    fs.mkdirSync(path.dirname(names[2]),{recursive:true});
    fs.writeFileSync(names[2],output,{flag:'wx'});
  }
  return {source_sha256:sha(source),contract_sha256:sha(contractBytes),spec_sha256:SPEC_SHA256,output_sha256:sha(output),field_count:58};
}
if (require.main === module) {
  if (process.argv.length !== 5) {
    console.error('Usage: node patch-catalog-grid-central.cjs <baseline.php> <editor-contract.json> <output.php>');
    process.exitCode=1;
  } else {
    try { console.log(JSON.stringify(prepare(...process.argv.slice(2)))); }
    catch (error) { console.error(error.message); process.exitCode=1; }
  }
}
module.exports={SOURCE_SHA256,SPEC_SHA256,OUTPUT_SHA256,sha,replace,canonicalSpecs,transform,prepare};
