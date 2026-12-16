const assert = require('node:assert/strict');
const {execFileSync} = require('node:child_process');
const {join} = require('node:path');
const {chromium} = require('playwright');
const {pageLink} = require('../../tool/builder-assets/preview-page-links.js');
const html = execFileSync(process.env.PHP_BINARY || 'php', [
  join(__dirname, 'kidia-product-app-link.php'), 'fixture',
], {encoding: 'utf8'});
const expected = 'https://kidiastore.com/app/product/656217';
const campaign = pageLink('https://kidiastore.com', '/product/656217');
(async () => {
  const browser = await chromium.launch({executablePath: process.env.CHROME_BINARY || undefined});
  try {
    const page = await browser.newPage({offline: true});
    await page.setContent(html);
    const input = page.getByLabel('رابط المنتج في التطبيق');
    const button = page.getByRole('button', {name: 'نسخ رابط واتساب'});
    const status = page.getByRole('status');
    assert.equal(await input.inputValue(), expected);
    assert.equal(await input.evaluate(e => e.readOnly && !e.name), true);
    assert.equal(await button.getAttribute('type'), 'button');
    for (const width of [320, 390, 1140]) {
      await page.setViewportSize({width, height: 400});
      assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
    }
    await page.locator('summary').click();
    assert.equal(await page.getByLabel('رابط الإشعارات', {exact: true}).inputValue(), campaign);
    await page.locator('summary').click();
    // Exercise the actual handlers without touching the operator's clipboard.
    await page.evaluate(() => {
      document.querySelector('form').onsubmit = () => { throw Error('Unexpected submit'); };
      Object.defineProperty(navigator, 'clipboard', {
        value: {writeText: async value => { window.copied = value; }},
      });
    });
    await button.click();
    assert.equal(await page.evaluate(() => window.copied), expected);
    assert.match(await status.textContent(), /تم نسخ رابط واتساب/);
    await page.locator('summary').click();
    await page.getByRole('button', {name: 'نسخ رابط الإشعارات'}).click();
    assert.equal(await page.evaluate(() => window.copied), campaign);
    await page.locator('summary').click();
    await page.evaluate(() => {
      navigator.clipboard.writeText = () => Promise.reject(Error('Unavailable'));
      document.execCommand = cmd => (window.command = cmd) === 'copy';
    });
    await button.focus();
    await button.press('Enter');
    assert.equal(await page.evaluate(() => window.command), 'copy');
    assert.match(await status.textContent(), /تم نسخ/);
    await page.evaluate(() => { document.execCommand = () => false; });
    await button.click();
    assert.match(await status.textContent(), /يدويًا/);
    assert.equal(await input.evaluate(e => e.value.slice(e.selectionStart, e.selectionEnd)), expected);
    console.log('PASS builder URL, RTL widths, copy, keyboard and manual fallback');
  } finally {
    await browser.close();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
