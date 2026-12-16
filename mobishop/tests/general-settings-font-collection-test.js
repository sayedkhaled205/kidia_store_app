const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const root = path.resolve(__dirname, '..');
const read = (...parts) => fs.readFileSync(path.join(root, ...parts), 'utf8');

const setupPage = read('admin', 'pages', 'setup-wizard.php');
const wizard = read('includes', 'class-mobishop-setup-wizard.php');
const pageStore = read('includes', 'class-mobishop-page-layout-store.php');
const exporter = read('includes', 'class-mobishop-app-exporter.php');
const chrome = read('..', 'lib', 'features', 'page_builder', 'presentation', 'widgets', 'cms_page_chrome.dart');

assert.match(setupPage, /General Settings/);
for (const setting of ['primary_color', 'secondary_color', 'language', 'direction', 'app_icon_shape', 'font_family']) {
  assert.match(setupPage, new RegExp(`setup\\[${setting}\\]`));
}
for (const font of ['system', 'poppins', 'roboto', 'noto_sans_arabic', 'serif', 'monospace']) {
  assert.match(setupPage, new RegExp(`value="${font}"`));
  assert.match(pageStore, new RegExp(`['"]${font}['"]`));
}
assert.match(wizard, /app_icon_shape[\s\S]*font_family/);
assert.match(wizard, /apply_pages\([\s\S]*\$font_family/);
assert.match(exporter, /appIconShape[\s\S]*fontFamily/);
const resolver = read('..', 'lib', 'core', 'theme', 'builder_font_family.dart');
assert.match(chrome, /cmsPageFontFamily\(String configuredFont\)\s*=>\s*builderFontFamily\(configuredFont\);/);
assert.match(chrome, /configuredFont = widget\.layout\.string\('font_family', 'system'\);\s*final String\? fontFamily = cmsPageFontFamily\(configuredFont\);/);
for (const [key, family] of Object.entries({
  poppins: 'Poppins', roboto: 'Roboto', noto_sans_arabic: 'Noto Sans Arabic',
  serif: 'Noto Serif', monospace: 'Roboto Mono',
})) {
  assert.match(resolver, new RegExp(`'${key}'\\s*=>\\s*'${family}'`));
}
assert.match(resolver, /_\s*=>\s*null/);

console.log('General Settings and font collection contract passed.');
