'use strict';
// Pure patches for the existing captured builder. Deployment checks live hashes.
const FIELD = 'arrow_placement';
function once(source, before, after) {
  if (source.split(before).length !== 2) throw Error('Expected one patch boundary: ' + before.slice(0, 80));
  return source.replace(before, after);
}
function fresh(source) {
  if (source.includes(FIELD)) throw Error('Placement already present; reconcile the current source.');
}
function settingsForEditor(block) {
  const settings = block.settings || {};
  if (!['quick_links', 'product_grid'].includes(block.type) || Object.prototype.hasOwnProperty.call(settings, 'arrow_placement')) return settings;
  return Object.assign({}, settings, {arrow_placement: ['top', 'bottom'].includes(settings.arrow_position) ? 'outside' : 'inside'});
}
function patchFrame(source) {
  fresh(source);
  const helper = '\nwindow.KidiaArrowPlacementSettings = ' + settingsForEditor.toString().replace(/\r\n/g, '\n') + ';\n';
  let output = helper + source;
  output = once(output, "settings(block.settings || {},[]);", "settings(window.KidiaArrowPlacementSettings(block),[]);");
  output = once(output, "applySetting(savedBlock.settings || {}, []);", "applySetting(window.KidiaArrowPlacementSettings(savedBlock), []);");
  output = once(output,
    "['show_arrows','arrow_style','arrow_position','arrow_size','arrow_color','arrow_background'].some",
    "['show_arrows','arrow_style','arrow_position','arrow_placement','arrow_size','arrow_color','arrow_background'].some");
  // The existing generic serializer copies optional strings. Reject invalid
  // preview values without manufacturing a new setting for legacy records.
  const anchor = "    if (type === 'product_grid' && !['grid','carousel'].includes(result.layout))";
  output = once(output, anchor,
    "    if (['quick_links', 'product_grid'].includes(type) && !['inside', 'outside'].includes(result.arrow_placement)) delete result.arrow_placement;\n" + anchor);
  return output;
}
function patchSections(source) {
  fresh(source);
  let output = source;
  const regex = 'show_arrows|arrow_style|arrow_position|arrow_size|arrow_color|arrow_background';
  if (output.split(regex).length !== 2) throw Error('Arrow grouping boundary changed');
  output = output.replace(regex, regex.replace('|arrow_size', '|arrow_placement|arrow_size'));
  return once(output,
    "['show_arrows','arrow_position','arrow_style','arrow_size','arrow_color','arrow_background']",
    "['show_arrows','arrow_position','arrow_placement','arrow_style','arrow_size','arrow_color','arrow_background']");
}
function patchEditor(source) {
  fresh(source);
  return once(source,
    "['show_arrows','arrow_style','arrow_position','arrow_size','arrow_color','arrow_background']",
    "['show_arrows','arrow_style','arrow_position','arrow_placement','arrow_size','arrow_color','arrow_background']");
}
function patchHome(source) {
  fresh(source);
  let count = 0;
  const result = source.replace(/(<div class="(?:mobishop-page-field )?mobishop-builder-field"(?: data-quick-arrow-field)?>\s*<label>Arrow position<\/label>\s*<select name="([^"]+)\[arrow_position\]">[\s\S]*?<\/select>\s*<\/div>)/g,
    (all, field, prefix) => {
      count++;
      return all + '<div class="mobishop-builder-field"' + (all.includes('data-quick-arrow-field') ? ' data-quick-arrow-field' : '') + '><label>Arrow placement</label><select name="' + prefix + '[arrow_placement]"><option value="inside" selected="selected">Inside card</option><option value="outside">Outside card</option></select></div>';
    });
  if (count !== 2) throw Error('Expected exactly the existing Product Grid and Quick links arrow controls; got ' + count);
  return result;
}
module.exports = {settingsForEditor, patchFrame, patchSections, patchEditor, patchHome};
