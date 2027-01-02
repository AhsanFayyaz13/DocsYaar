const pagination=process.argv.includes('--pagination')
const {chromium}=require('../.tools/oo-dev/node_modules/playwright-core')
const fs=require('fs'),path=require('path')
const mime={html:'text/html',css:'text/css',js:'text/javascript',json:'application/json',wasm:'application/wasm',png:'image/png',svg:'image/svg+xml',woff:'font/woff',woff2:'font/woff2',ttf:'font/ttf',xml:'application/xml'}
;(async()=>{
const b=await chromium.launch({channel:'chrome',args:['--disable-background-networking'],chromiumSandbox:true})
try{
const work=path.resolve(__dirname,'../results/integration')
fs.mkdirSync(work,{recursive:true})
process.chdir(work)
const workbook=process.argv.includes('--workbook')
const reading=process.argv.includes('--reading')
const legacy=process.argv.includes('--legacy')
const fallback=process.argv.includes('--fallback')
const bundle=(pagination||fallback||reading||legacy)&&require('../.tools/oo-dev/node_modules/esbuild').buildSync({entryPoints:['../../docs_yaar/office/entry.js'],bundle:true,external:['xlsx'],write:false,platform:'browser',target:'chrome110'}).outputFiles[0].contents
const stress=process.argv.includes('--stress')

const inputs=stress?JSON.parse(fs.readFileSync('../step2/files.json','utf8')):[]
for(const file of pagination?['../step2/picture.docx']:workbook?['../marks-staged.xlsx']:legacy?['../legacy/probe.doc','../legacy/probe.xls','../legacy/probe.ppt']:reading?['../rich.docx']:stress?[...inputs.map(name=>'../step2/'+name),'../DocsYaar-Reading/Field-reports.docx','../DocsYaar-Reading/Shipment-ledger.xlsx','../DocsYaar-Reading/Depot-review.pptx','../rich.docx']:['../../docs_yaar/assets/sample.docx','../../docs_yaar/assets/marks.xlsx','../../docs_yaar/assets/sample.pptx']){
const ext=file.split('.').pop(), id=path.basename(file)
const p=await b.newPage({serviceWorkers:'block',viewport:{width:1100,height:800}})
try{
let missed=0
p.on('pageerror',e=>console.log('err',e.message.slice(0,130)))
p.on('console',m=>{if(m.type()==='error'&&missed++<12)console.log(m.text().slice(0,160))})
await p.route('**/*',async route=>{
const u=new URL(route.request().url())
if(u.origin!=='https://lab.invalid')return route.abort()
if(bundle&&u.pathname==='/app.js')return route.fulfill({body:Buffer.from(bundle),contentType:mime.js})
if(bundle&&u.pathname==='/index.html')return route.fulfill({path:'../../docs_yaar/office/index.html',contentType:mime.html})
if(reading&&u.pathname==='/reading-part')return route.fulfill({path:'../../docs_yaar/build/import-check/rich.xml',contentType:'text/plain; charset=utf-8'})
if(u.pathname==='/input.'+ext){
 if(pagination&&u.searchParams.get('view')==='1')return route.fulfill({path:'../step2/picture-preview.docx',contentType:'application/octet-stream'})
 if(fallback)return route.fulfill({status:422,body:'Simulated preview failure'})
 const data=await p.evaluate(()=>window.output)
 if(data)return route.fulfill({body:Buffer.from(data,'base64'),contentType:'application/octet-stream'})
}
if(u.pathname==='/vendor/plugins.json')return route.fulfill({json:{pluginsData:[],uri:''}})
const name=decodeURIComponent(u.pathname.slice(1))
if(name.endsWith('_ie.js')||name.startsWith('vendor/sdkjs/slide/themes/src/')){console.error('Unexpected legacy fallback',name);process.exitCode=1;return route.fulfill({status:404})}
const src=name==='input.'+ext?file:'../../.tools/office-assets/office/'+name
if(name.includes('..')||name.includes('\\')||!fs.existsSync(src)||!fs.statSync(src).isFile()){if(missed++<12)console.log('missing',name);return route.fulfill({status:404})}
return route.fulfill({path:src,contentType:mime[name.split('.').pop()]||'application/octet-stream'})
})
await p.addInitScript(()=>{window.Office={previewFailed(){window.fallbacks=(window.fallbacks||0)+1},hasOriginal:()=>false,filename:()=> 'Test document.'+location.hash.slice(1),setEditing(v){this.editing=v},parts:[],chunk(i,s){if(!this.editing){this.illegalWrite=true;throw Error('View write')}if(i===0)this.parts=[];this.parts.push(s);return true},finish(mode){console.info('saved '+mode);window.output=this.parts.join('');window.mode=mode;setTimeout(()=>mode==='leave'?draftReady():saved('Draft saved'),100)},exitEditor(){window.exited=true},close(){window.leave()}}})
const start=Date.now()
await p.goto('https://lab.invalid/index.html#'+ext)
if(fallback){
 await p.waitForFunction(()=>window.fallbacks,null,{timeout:10000})
 if(!await p.evaluate(()=>window.fallbacks===1&&!Office.editing&&!Office.illegalWrite&&!window.output))throw Error('Invalid fallback')
 console.log(id,'initial failure requested Classic once without writes')
 continue
}
const view=()=>p.waitForFunction(legacy=>(legacy ? document.querySelector('#edit').hidden && document.querySelector('#edit').disabled && document.querySelector('#status').textContent==='View only' : !document.querySelector('#edit').disabled)&&document.querySelector('#save').hidden&&!Office.editing,legacy,{timeout:60000})
await view()
console.log(id,'view ms',Date.now()-start)
await p.waitForTimeout(1750)
let viewerFound=false
for(const frame of p.frames()){
const result=await frame.evaluate(()=>{const ed=window.Asc?.editor||window.editor;if(!ed)return null;return [ed.isViewMode,ed.asc_isDocumentModified?.(),ed.asc_getWorksheetsCount?.(),ed.getCountPages?.(),ed.asc_getCountPages?.(),ed.WordControl?.m_oLogicDocument?.Slides?.length,ed.WordControl?.m_oDrawingDocument?.m_lPagesCount] }).catch(()=>null)
if(result){
 const clean=await frame.evaluate(()=>{
   const stage=document.querySelector('.docs-paper')
   return stage && stage.offsetLeft===0 && stage.offsetWidth>=innerWidth-2 &&
     !document.querySelector('#left-menu')?.offsetWidth &&
     document.querySelector('#slot-btn-search')?.offsetWidth>0
 })
 if(!clean)throw Error('Viewer margins or search control incorrect')
 console.log(id,JSON.stringify(result))
 if(pagination && result[6]){
  // Only positions and counts. Keep private report text out of logs.
  const pages=await frame.evaluate(()=>{
   const doc=(window.Asc?.editor||window.editor).WordControl.m_oLogicDocument
   return doc.Pages.map(page=>[page.Pos,page.EndPos])
  })
  console.log('Page block ranges',JSON.stringify(pages))
  if(pages.length!==16||pages[0][1]!==29)throw Error('Unexpected Word cover pagination')
 }
 if(result[0]===true&&result.slice(2).some(n=>n>0))viewerFound=true
}
}
if(!viewerFound)throw Error('No read-only SDK with pages or sheets')
if(pagination)continue
if(reading){
 await p.click('#read')
 await p.waitForSelector('#paper article',{timeout:7000})
 const result=await p.evaluate(()=>{
   if(document.querySelectorAll('article table tr').length<2)throw Error('Missing table')
   const paragraphs=[...document.querySelectorAll('#paper p')]
   const line=paragraphs.find(el=>el.textContent.includes('اردو'))
   return {count:paragraphs.length,emoji:line?.textContent,rtl:line&&getComputedStyle(line).direction,
     title:getComputedStyle(paragraphs[0].firstElementChild).color,locked:document.querySelector('#host').inert}
 })
 console.log('Text preview',JSON.stringify(result))
 if(!result.locked||result.rtl!=='rtl'||!result.emoji.includes('👍🏽  🇵🇰  👩‍💻  ❤️')||result.title!=='rgb(4, 120, 107)')throw Error('Text preview mismatch')
 await p.setViewportSize({width:390,height:760})
 await p.screenshot({path:'reading-rich.png'})
 await p.fill('#find','اردو')
 await p.waitForFunction(()=>document.querySelector('#matches').textContent.startsWith('1 / '))
 await p.click('#next')
 if(!await p.locator('#matches').textContent().then(t=>t.startsWith('2 / ')))throw Error('Next match failed')
 await p.click('#previous')
 await p.click('#larger')
 if(await p.locator('#paper').evaluate(e=>getComputedStyle(e).fontSize)!=='20px')throw Error('Size failed')
 await p.screenshot({path:'reading-find.png'})
 await p.click('#smaller')
 await p.fill('#find','[missing].*')
 await p.waitForFunction(()=>document.querySelector('#matches').textContent==='0 / 0')
 await p.click('#read')
 await view()
 await p.route('**/reading-part',route=>route.fulfill({contentType:'text/plain',body:
  '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>'+
  '<w:p><w:pPr><w:jc w:val="center"/></w:pPr><w:r><w:rPr><w:highlight w:val="yellow"/><w:strike/></w:rPr><w:t>Mixed</w:t></w:r>'+
  '<w:r><w:rPr><w:vertAlign w:val="superscript"/></w:rPr><w:t>Case</w:t></w:r></w:p>'+
  '<w:tbl><w:tr><w:tc><w:tcPr><w:shd w:fill="103D39"/></w:tcPr><w:p><w:r><w:t>Table</w:t></w:r></w:p></w:tc></w:tr></w:tbl>'+
  '</w:body></w:document>'}))
 await p.click('#read')
 await p.waitForSelector('#paper article')
 await p.fill('#find','mixedcase')
 await p.waitForFunction(()=>document.querySelector('#matches').textContent==='1 / 1')
 const valid=await p.evaluate(()=>{
   const [a,b]=document.querySelectorAll('article span')
   const cell=getComputedStyle(document.querySelector('article td'))
   return a.style.backgroundColor==='rgb(255, 255, 0)'&&a.style.textDecorationLine==='line-through'&&
     b.style.verticalAlign==='super'&&a.parentNode.style.textAlign==='center'&&
     cell.backgroundColor==='rgb(16, 61, 57)'&&cell.color==='rgb(255, 255, 255)'&&
     [...CSS.highlights.get('current')][0].toString()==='MixedCase'
 })
 if(!valid)throw Error('Styles or cross-run search failed')
 await p.click('#close')
 if(await p.evaluate(()=>!document.querySelector('#paper').hidden||Office.illegalWrite||Office.parts.length||window.exited||document.querySelector('#host').inert))throw Error('Text view failed to return safely')
 console.log('Text view passed')
 continue
}
await p.screenshot({path:'integrated-'+id+'.png'})
await p.mouse.click(550,420)
await p.keyboard.type('Should stay read only')
await p.mouse.wheel(0,600)
await p.evaluate(()=>window.flushDraft())
if(await p.evaluate(()=>Office.illegalWrite||Office.parts.length||window.mode))throw Error('View created draft')
for(const frame of p.frames()){
 const flags=await frame.evaluate(()=>{const ed=window.Asc?.editor||window.editor;return ed?[ed.isViewMode,ed.asc_isDocumentModified?.()]:null})
 if(flags&&(flags[0]===false||flags[1]))throw Error('Viewer not read only')
}
if(stress||legacy){
 await p.waitForTimeout(700)
 await p.screenshot({path:'scroll-'+id+'.png'})
 await p.click('#close')
 await p.waitForFunction(()=>window.exited)
 continue
}
await p.click('#edit')
await p.waitForFunction(()=>!document.querySelector('#save').disabled&&Office.editing,null,{timeout:60000})
await p.waitForTimeout(850)
console.log(id,'edit ready')
if(!(await Promise.all(p.frames().map(frame=>frame.evaluate(()=>
  !!document.querySelector('#editor_sdk')&&!document.querySelector('.docs-paper')&&
  document.querySelector('#left-menu')?.offsetWidth>0
).catch(()=>false)))).some(Boolean))throw Error('Editing tools missing')
if(ext==='docx'){
 await p.mouse.click(550,420)
 await p.keyboard.press('Control+End')
 await p.keyboard.press('Enter')
 await p.keyboard.type('Integration test')
 await p.waitForFunction(()=>window.mode==='draft',null,{timeout:14000})
 console.log('draft ok')
 await p.waitForTimeout(550)
 await p.evaluate(()=>{window.mode=null})
 await p.keyboard.type(' second change')
 await p.waitForFunction(()=>window.mode==='draft',null,{timeout:15000})
 console.log('second draft ok')
 fs.writeFileSync('repeat-draft.docx',Buffer.from(await p.evaluate(()=>window.output),'base64'))
 await p.waitForTimeout(400)
}
await p.click('#save')
await p.waitForFunction(()=>window.mode==="copy",null,{timeout:40000})
const buf=Buffer.from(await p.evaluate(()=>window.output),'base64')
console.log('saved',id,buf.length,buf.subarray(0,2).toString())
fs.writeFileSync('integration-'+id,buf)
await p.waitForTimeout(400)
await p.click('#edit')
await view()
if(await p.evaluate(()=>Office.illegalWrite))throw Error('Write outside Edit')
console.log(id,'returned to view')
await p.click('#close')
await p.waitForFunction(()=>window.exited,null,{timeout:10000})
}catch(e){console.log(id,e.message);await p.screenshot({path:'error-'+id+'.png'});process.exitCode=1}finally{await p.close()}
}
}finally{await b.close()}
})()
