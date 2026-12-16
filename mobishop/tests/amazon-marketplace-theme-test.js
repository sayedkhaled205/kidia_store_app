const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const root = path.resolve(__dirname, '..');
const source = fs.readFileSync(path.join(root, 'includes/class-mobishop-setup-wizard.php'), 'utf8');
const plugin = fs.readFileSync(path.join(root, 'mobishop.php'), 'utf8');

assert.match(source, /'amazon_marketplace'\s*=>\s*self::theme/);
assert.match(source, /'layout_profile'\s*=>\s*'amazon_marketplace'/);
assert.match(source, /'blocks'\s*=>\s*array\(\s*'promo_strip',\s*'quick_links',\s*'hero_slider',\s*'category_grid',\s*'countdown',\s*'product_carousel',\s*'banner_grid',\s*'product_grid',\s*'brand_carousel'/);
assert.match(source, /'amazon_marketplace'\s*=>\s*array\(\s*\$row[\s\S]*?'search_bar'[\s\S]*?'cart'[\s\S]*?'account'[\s\S]*?'orders'/);
assert.match(source, /'amazon_marketplace'\s*===\s*\$profile\s*&&\s*'promo_strip'\s*===\s*\$type[\s\S]*Deliver to your saved address[\s\S]*'addresses'/);
assert.match(source, /'amazon_marketplace'\s*=>\s*array\([\s\S]{0,5000}'chrome'\s*=>\s*array[\s\S]*?'catalog'\s*=>\s*array[\s\S]*?'product'\s*=>\s*array[\s\S]*?'wishlist'\s*=>\s*array[\s\S]*?'account'\s*=>\s*array/);
assert.match(source, /preview fallbacks only[\s\S]*connected store logo and brand palette/);
const header = plugin.match(/^\s*\* Version:\s+(\d+)\.(\d+)\.(\d+)\s*$/m);
assert.ok(header, 'The plugin header must declare its release version.');
const [major, minor, patch] = header.slice(1).map(Number);
assert.ok(major > 1 || (major === 1 && (minor > 46 || (minor === 46 && patch >= 51))),
  'The marketplace preset requires version 1.46.51 or later.');
assert.equal(plugin.match(/define\(\s*'MOBISHOP_VERSION',\s*'([^']+)'\s*\)/)?.[1],
  header.slice(1).join('.'), 'Runtime and plugin versions must match.');

console.log('Amazon marketplace preset contract passed.');
