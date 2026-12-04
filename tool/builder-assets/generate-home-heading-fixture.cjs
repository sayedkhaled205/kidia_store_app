// Capture only relevant public builder functions, not whole deployed assets or private state.
// Usage: node generate-home-heading-fixture.cjs <home-builder.js> <patched-frame.js> <patched-central.js> [output.json]
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');
const [editorPath,framePath,centralPath,output=path.join(__dirname,'home-heading-localization.fixture.json'),homePath] = process.argv.slice(2);
assert.ok(editorPath && framePath && centralPath,'Provide the three reviewed public JavaScript assets.');
const read = file => fs.readFileSync(file,'utf8').replace(/\r\n/g,'\n');
const editor=read(editorPath),frame=read(framePath),central=read(centralPath);
assert.ok(central.includes('if (event.origin !== location.origin || !event.data) return;') && central.includes('event.source === mobileFrame.contentWindow'),'Central message boundary changed; review before capturing.');
assert.ok(frame.includes('event.source !== flutterFrame.contentWindow || event.origin !== location.origin'),'Frame message boundary changed; review before capturing.');
function declaration(text,name) {
  const pattern=new RegExp('^([ \\t]*)(?:async )?function '+name+'\\(','gm');
  const found=Array.from(text.matchAll(pattern)).at(-1);
  assert.ok(found,'Missing function: '+name);
  const closing='\n'+found[1]+'}',end=text.indexOf(closing,found.index+found[0].length);
  assert.ok(end>found.index,'Missing closing brace: '+name);
  return text.slice(found.index,end+closing.length);
}
function helper(text,marker) {
  const index=text.indexOf(marker),start=Array.from(text.slice(0,index).matchAll(/^\(function\b/gm)).at(-1)?.index;
  const closing=/\n\}\)?\(typeof[^\n]+/.exec(text.slice(index));
  assert.ok(index>-1&&start>-1&&closing,'Missing helper: '+marker);
  return text.slice(start,index+closing.index+closing[0].length);
}
function capture(text,names) {return Object.fromEntries(names.map(name=>[name,declaration(text,name)]));}
const appSave=helper(frame,'scope.KidiaApplicationSave =');
const appFunctions=capture(appSave,['state','homeBlocks','homeRepeater','prepareHomeItems','homeItemsForSave','applyHome','hydrationValues','create']);
const appSource='(function(scope){\n'+Object.values(appFunctions).join('\n')+'\nscope.KidiaApplicationSave={homeBlocks,homeItemsForSave,applyHome,prepareHomeItems,hydrationValues,create};\n})(window);';
function provenance(file) {return {file:path.basename(file),sha256:crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex')};}
const receiptStart=frame.indexOf('    apply: async state => {');
const receiptEnd=frame.indexOf('\n    }\n  });',receiptStart);
assert.ok(receiptStart>-1&&receiptEnd>receiptStart,'Missing saved-receipt callback');
const saveReceiptApply=frame.slice(receiptStart+'    apply: '.length,receiptEnd)+'\n    }';
assert.ok(frame.startsWith('(function (scope) {') && frame.indexOf('scope.KidiaActionValueRequired =') < frame.indexOf('})(window);') && frame.indexOf('})(window);') > 0, 'Missing current action validation dependency');
const fixture={
  actionValueRequired: frame.slice(0,frame.indexOf('})(window);')+'})(window);'.length),
  saveReceiptApply,
  provenance:{description:'Relevant functions extracted without editing their bodies from reviewed public builder assets. Regenerate with the command documented in generate-home-heading-fixture.cjs.',editor:provenance(editorPath),frame:provenance(framePath),central:provenance(centralPath)},
  editorFunctions:capture(editor,['refreshUnifiedProducts','refreshQuickLinkNavigation','toArray','getBlocks','settingPath','assignSetting','serializeBlocks','updateIndexes','reindexHeroItems','reindexRepeatableItems']),
  frameFunctions:capture(frame,['serialize','scalarBooleanCheckboxes','setHydratedFieldValue','homePreviewLayout','valuesByName','hydrate','sendFlutterPreview']),
  centralFunctions:capture(central,['sendMobilePreview','handleMobileMessage']),
  applicationSave:appSource,
  homePreviewContract:helper(frame,'host.KidiaHomePreviewContract = api'),
};
if(homePath){
 const home=read(homePath);fixture.provenance.home=provenance(homePath);
 fixture.productTemplates=Object.fromEntries(['product_grid','product_carousel'].map(type=>{
  const marker='<script type="text/html" id="tmpl-mobishop-block-'+type+'">',start=home.indexOf(marker);
  assert.ok(start>=0,'Missing real product template '+type);
  return [type,home.slice(start+marker.length,home.indexOf('</script>',start))];
 }));
}
fs.writeFileSync(output,JSON.stringify(fixture,null,2)+'\n');
console.log('Public Home-heading fixture generated:',fs.statSync(output).size,'bytes');
