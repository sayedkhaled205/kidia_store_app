'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {JSDOM} = require('jsdom');
const p = require('./patch-arrow-placement.cjs');
test('editor hydration preserves legacy positions and explicit choices without changing saved data', () => {
  for (const type of ['quick_links', 'product_grid']) for (const position of ['sides','top','bottom']) {
    for (const placement of [undefined,'inside','outside']) {
      const block={type,settings:{arrow_position:position,items:[{id:'a'}]}};
      if (placement) block.settings.arrow_placement=placement;
      const before=JSON.stringify(block), actual=p.settingsForEditor(block);
      assert.equal(actual.arrow_placement, placement || (position==='sides'?'inside':'outside'));
      assert.equal(JSON.stringify(block),before);
      assert.equal(actual.items,block.settings.items);
    }
  }
  const other={type:'hero_slider',settings:{title:'A'}};
  assert.equal(p.settingsForEditor(other),other.settings);
});
test('captured HTML adds exactly one control per existing element without replacing other fields', () => {
  const field=(quick)=>'<div class="'+(quick?'':'mobishop-page-field ')+'mobishop-builder-field"'+(quick?' data-quick-arrow-field':'')+'>\n<label>Arrow position</label>\n<select name="blocks[987654321][settings][arrow_position]"><option value="sides">Sides</option></select>\n</div>';
  const source='<template id="products">'+field(false)+'</template><template id="links">'+field(true)+'</template>';
  const result=p.patchHome(source),dom=new JSDOM(result);
  for(const id of ['products','links']) {
    const template=dom.window.document.getElementById(id).content;
    const control=template.querySelector('[name$="[arrow_placement]"]');
    assert.deepEqual(Array.from(control.options,o=>o.value),['inside','outside']);
    assert.equal(template.querySelectorAll('[name$="[arrow_position]"]').length,1);
    control.closest('div').remove();
  }
  assert.throws(()=>p.patchHome(source.replace(field(false),'')));
  assert.throws(()=>p.patchHome(result));
  dom.window.close();
});
test('frame patch uses the same hydration policy on initial load and save response', () => {
  const source="settings(block.settings || {},[]);\napplySetting(savedBlock.settings || {}, []);\n['show_arrows','arrow_style','arrow_position','arrow_size','arrow_color','arrow_background'].some\n    if (type === 'product_grid' && !['grid','carousel'].includes(result.layout))";
  const result=p.patchFrame(source);
  assert(result.includes('settings(window.KidiaArrowPlacementSettings(block),[])'));
  assert(result.includes('applySetting(window.KidiaArrowPlacementSettings(savedBlock), [])'));
  assert(result.includes('delete result.arrow_placement'));
  assert.throws(()=>p.patchFrame(result));
  assert.throws(()=>p.patchFrame(source.replace('applySetting','changed')));
});
