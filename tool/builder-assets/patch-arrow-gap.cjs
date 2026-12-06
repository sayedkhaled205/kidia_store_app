'use strict';
// Pure patches against the placement-enabled builder; callers pin source hashes.
function once(source, before, after) {
  if (source.split(before).length !== 2) throw Error('Expected one patch boundary: ' + before.slice(0, 80));
  return source.replace(before, after);
}
function fresh(source) {
  if (!source.includes('arrow_placement') || source.includes('arrow_gap')) throw Error('Reconcile the arrow spacing source.');
}
function settingsForEditor(block) {
  const settings = window.KidiaArrowPlacementSettings(block);
  if (!['quick_links', 'product_grid'].includes(block.type)) return settings;
  // A cleared optional value must also clear a previously populated input.
  return Object.assign({}, settings, {arrow_gap: settings.arrow_gap == null ? '' : settings.arrow_gap});
}
function patchFrame(source) {
  fresh(source);
  let output = '\nwindow.KidiaArrowGapSettings = ' + settingsForEditor.toString().replace(/\r\n/g, '\n') + ';\n' + source;
  output = once(output, 'settings(window.KidiaArrowPlacementSettings(block),[]);', 'settings(window.KidiaArrowGapSettings(block),[]);');
  output = once(output, 'applySetting(window.KidiaArrowPlacementSettings(savedBlock), []);', 'applySetting(window.KidiaArrowGapSettings(savedBlock), []);');
  const anchor = "    if (['quick_links', 'product_grid'].includes(type) && !['inside', 'outside'].includes(result.arrow_placement)) delete result.arrow_placement;";
  return once(output, anchor, anchor + `
    if (['quick_links', 'product_grid'].includes(type)) {
      const gap = settings.arrow_gap;
      if ((typeof gap === 'number' || (typeof gap === 'string' && /^-?(?:\\d+(?:\\.\\d+)?|\\.\\d+)$/.test(gap))) && Number.isFinite(Number(gap)) && Number(gap) >= 0 && Number(gap) <= 24) result.arrow_gap = Number(gap);
      else delete result.arrow_gap;
    }`);
}
function patchSections(source) {
  fresh(source);
  let output = once(source, 'show_arrows|arrow_style|arrow_position|arrow_placement|arrow_size', 'show_arrows|arrow_style|arrow_position|arrow_placement|arrow_gap|arrow_size');
  return once(output, "['show_arrows','arrow_position','arrow_placement','arrow_style','arrow_size','arrow_color','arrow_background']", "['show_arrows','arrow_position','arrow_placement','arrow_gap','arrow_style','arrow_size','arrow_color','arrow_background']");
}
function patchEditor(source) {
  fresh(source);
  let output = once(source, "['show_arrows','arrow_style','arrow_position','arrow_placement','arrow_size','arrow_color','arrow_background']", "['show_arrows','arrow_style','arrow_position','arrow_placement','arrow_gap','arrow_size','arrow_color','arrow_background']");
  output = once(output,
    "(layout.value === 'carousel' && (key === 'show_arrows' || !!(arrows && arrows.checked)))",
    "(layout.value === 'carousel' && (key === 'show_arrows' || !!(arrows && arrows.checked)) && (key !== 'arrow_gap' || !!(input('arrow_placement') && input('arrow_placement').value === 'outside')))");
  // Section grouping moves the arrow fields into the Show arrows row.
  output = once(output, "section.querySelectorAll('[data-quick-arrow-field]')", "card.querySelectorAll('[data-quick-arrow-field]')");
  output = once(output, "show(element, field('show_arrows').checked || sharedDotsColor);", `var isGap = element.querySelector('[name$="[settings][arrow_gap]"]');
                show(element, field('layout').value === 'carousel' && ((field('show_arrows').checked && (!isGap || !!(field('arrow_placement') && field('arrow_placement').value === 'outside'))) || sharedDotsColor));`);
  const anchor = "\t\t\tsection.querySelectorAll('[data-quick-autoplay-field]')";
  return once(output, anchor, "\t\t\tvar arrowRow = card.querySelector('.mobishop-carousel-arrow-row');\n\t\t\tif (arrowRow) show(arrowRow, field('layout').value === 'carousel');\n" + anchor);
}
function patchHome(source) {
  fresh(source);
  let count = 0;
  const result = source.replace(/(<div class="(?:mobishop-page-field )?mobishop-builder-field"(?: data-quick-arrow-field)?>\s*<label>Arrow placement<\/label>\s*<select name="([^"]+)\[arrow_placement\]">[\s\S]*?<\/select>\s*<\/div>)/g,
    (all, field, prefix) => {
      count++;
      return all + '<div class="mobishop-builder-field"' + (all.includes('data-quick-arrow-field') ? ' data-quick-arrow-field' : '') + '><label>Arrow spacing</label><input type="number" min="0" max="24" step="any" placeholder="Auto" name="' + prefix + '[arrow_gap]" value=""></div>';
    });
  if (count !== 2) throw Error('Expected exactly the existing Product Grid and Quick links controls; got ' + count);
  return result;
}
module.exports = {settingsForEditor, patchFrame, patchSections, patchEditor, patchHome};
