// The Product template ships with prebuilt rows and radio buttons. Its editors
// listen for user changes, but loading stored fields does not update their UI.
const productTabTemplates = new WeakMap();
function restoreProductControls(root, hydratedFields) {
  for (const field of hydratedFields) {
    if (!root.contains(field)) continue;
    if (field.matches('select[data-mobishop-position-enhanced="1"]')) {
      const picker = field.nextElementSibling;
      if (picker?.matches('.mobishop-product-position')) {
        picker.querySelectorAll('input[type="radio"]').forEach((radio, index) => {
          radio.checked = index === field.selectedIndex;
        });
      }
      continue;
    }
    if (!field.matches('.mobishop-product-tabs-json')) continue;
    const rows = field.closest('.mobishop-product-tabs-editor')?.querySelector('.mobishop-product-tabs-rows');
    if (!rows) continue;
    let tabs;
    try { tabs = JSON.parse(field.value); } catch { continue; }
    if (!Array.isArray(tabs) || tabs.some(tab => !tab || typeof tab !== 'object')) continue;

    // Keep a row template even after restoring an empty set of tabs.
    const template = productTabTemplates.get(rows) || rows.querySelector('.mobishop-product-tab-row');
    if (!template) continue;
    productTabTemplates.set(rows, template);
    rows.replaceChildren(...tabs.slice(0, 10).map(tab => {
      const row = template.cloneNode(true);
      row.querySelector('.mobishop-product-tab-label').value = String(tab.label ?? '');
      row.querySelector('.mobishop-product-tab-target').value = String(tab.target ?? 'overview');
      row.querySelector('.mobishop-product-tab-enabled input').checked = tab.enabled !== false;
      return row;
    }));
  }
}
