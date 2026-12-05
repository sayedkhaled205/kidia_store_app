'use strict';

const before = 'if (/^(title|subtitle|source|limit|category_id|product_ids)$/.test(productKey)) { section = "content_data"; }';
const after = 'if (/^(title|subtitle|source|limit|category_id|product_ids)$/.test(productKey) || (homeBlock && homeBlock.dataset.type === "product_grid" && productKey === "brand_id")) { section = "content_data"; }';

function patchBrandPickerPlacement(capturedSettings, editorSettings) {
  if (!editorSettings.includes(after)) throw new Error('Brand picker placement is missing from the editor source');
  if (capturedSettings.split(before).length !== 2) throw new Error('Expected one prior product settings section rule');
  return capturedSettings.replace(before, after);
}

module.exports = { patchBrandPickerPlacement };
