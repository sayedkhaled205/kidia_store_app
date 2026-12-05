/* Insert the existing PHP-rendered field; preserve captured HTML outside that insertion. */
'use strict';
const fs=require('node:fs'),path=require('node:path'),{JSDOM}=require('jsdom');
const {FIELD,sha}=require('./patch-product-price-background-source.cjs');
const HOME_SHA256='acbaee371a4376c0b042d5b8ad8374b5c21bd0ca08f3c22e14dd62895a0ed816';
const EXPECTED_FRAME_SHA256='190761bb07c9bfa9249425d437e0fbdc2c3cdaaa78ae5e5996acd37ecc571247';
// A current raw Catalog capture and its reviewed hash are intentionally required.
const CATALOG_SHA256=null;
function requireCondition(ok,message){if(!ok)throw Error(message);}
function one(root,selector,message){const nodes=root.querySelectorAll(selector);requireCondition(nodes.length===1,message);return nodes[0];}
function renderedField(contract,scope,prefix){
  requireCondition(contract.protocol===1&&contract.field?.key===FIELD&&contract.field.type==='color'&&contract.field.default==='#FFFFFF','Canonical PHP field contract changed');
  const raw=contract[scope+'_controls'];requireCondition(typeof raw==='string','Canonical rendered control missing');
  const dom=new JSDOM(raw,{includeNodeLocations:true});
  try{
    const doc=dom.window.document,input=one(doc,'input[name$="[settings]['+FIELD+']"]','Canonical field must occur once');
    requireCondition(input.type==='color'&&input.getAttribute('value')==='#FFFFFF','Canonical color input changed');
    requireCondition(doc.querySelectorAll('[name]').length===1&&!doc.querySelector('script'),'Canonical field contains unexpected controls');
    const wrapper=input.closest('.mobishop-page-field');requireCondition(wrapper,'Canonical field wrapper missing');
    const location=dom.nodeLocation(wrapper);requireCondition(location&&location.startTag&&location.endTag,'Canonical field bounds missing');
    const name=input.getAttribute('name'),expected=(scope==='home'?'blocks[987654321]':'layout[elements][987654321]')+'[settings]['+FIELD+']';
    requireCondition(name===expected,'Canonical field identity changed');
    const fragment=raw.slice(location.startOffset,location.endOffset),anchor='name="'+name+'"';
    requireCondition(fragment.split(anchor).length===2,'Canonical field name is ambiguous');
    return fragment.replace(anchor,'name="'+prefix+'[settings]['+FIELD+']"');
  }finally{dom.window.close();}
}
function insertField(html,contract,scope){
  const dom=new JSDOM(html,{includeNodeLocations:true});
  try{
    const doc=dom.window.document;
    const card=one(doc,scope==='home'?'.mobishop-builder-block[data-type="product_grid"]':'.mobishop-page-card[data-element="product_grid"]','Existing Product Grid must occur exactly once');
    requireCondition(!card.querySelector('[name$="[settings]['+FIELD+']"]'),'Price background control already exists');
    const anchor=one(card,'input[name$="[settings][price_color]"]','Existing price color anchor must occur once');
    requireCondition(anchor.type==='color','Price color anchor type changed');
    const match=(scope==='home'?/^(blocks\[\d+\])\[settings\]\[price_color\]$/:/^(layout\[elements\]\[\d+\])\[settings\]\[price_color\]$/).exec(anchor.name);
    requireCondition(match,'Existing Product Grid field prefix changed');
    const wrapper=anchor.closest('.mobishop-page-field');requireCondition(wrapper&&card.contains(wrapper),'Price color wrapper escaped Product Grid');
    const location=dom.nodeLocation(wrapper);requireCondition(location?.endTag,'Price color wrapper bounds missing');
    const inserted='\n'+renderedField(contract,scope,match[1]);
    return{html:html.slice(0,location.endOffset)+inserted+html.slice(location.endOffset),insertion:{offset:location.endOffset,text:inserted,prefix:match[1]}};
  }finally{dom.window.close();}
}
function transformHome(bytes,contract){
  requireCondition(sha(bytes)===HOME_SHA256,'Pinned Brand/View All Home template changed');
  const html=bytes.toString('utf8'),dom=new JSDOM(html,{includeNodeLocations:true});
  try{
    const template=one(dom.window.document,'script#tmpl-mobishop-block-product_grid','Existing Product Grid template missing or duplicated'),location=dom.nodeLocation(template);
    requireCondition(location?.startTag&&location.endTag,'Existing template bounds missing');
    const start=location.startTag.endOffset,end=location.endTag.startOffset,result=insertField(html.slice(start,end),contract,'home');
    return{html:html.slice(0,start)+result.html+html.slice(end),insertion:{...result.insertion,offset:start+result.insertion.offset},scope:'home'};
  }finally{dom.window.close();}
}
function transformCatalog(bytes,contract,expectedSha){
  requireCondition(typeof expectedSha==='string'&&/^[a-f0-9]{64}$/.test(expectedSha),'Fresh reviewed Catalog SHA is required');
  requireCondition(sha(bytes)===expectedSha,'Reviewed Catalog capture changed');
  return{...insertField(bytes.toString('utf8'),contract,'catalog'),scope:'catalog'};
}
function prepare(scope,input,contractPath,output,expectedSha){
  requireCondition(scope==='home'||scope==='catalog','Expected home or catalog');
  requireCondition(path.resolve(input).toLowerCase()!==path.resolve(output).toLowerCase(),'Use a separate output');
  const raw=fs.readFileSync(input),contractRaw=fs.readFileSync(contractPath),contract=JSON.parse(contractRaw);
  const result=scope==='home'?transformHome(raw,contract):transformCatalog(raw,contract,expectedSha);
  if(fs.existsSync(output))requireCondition(sha(fs.readFileSync(output))===sha(result.html),'Existing output differs');
  else{fs.mkdirSync(path.dirname(path.resolve(output)),{recursive:true});fs.writeFileSync(output,result.html,{flag:'wx'});}
  return{scope,input_sha256:sha(raw),output_sha256:sha(result.html),contract_sha256:sha(contractRaw),insertion_offset:result.insertion.offset,inserted_sha256:sha(result.insertion.text),inserted_bytes:Buffer.byteLength(result.insertion.text),existing_html_preserved:true,merchant_state_changed:false};
}
module.exports={HOME_SHA256,EXPECTED_FRAME_SHA256,CATALOG_SHA256,renderedField,insertField,transformHome,transformCatalog,prepare};
if(require.main===module){try{if(process.argv.length<6||process.argv.length>7)throw Error('Usage: node patch-product-price-background-editor.cjs <home|catalog> <input.html> <canonical-field.json> <new-output.html> [reviewed-catalog-sha256]');console.log(JSON.stringify(prepare(...process.argv.slice(2))));}catch(e){console.error(e.message);process.exitCode=1;}}
