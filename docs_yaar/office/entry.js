import {readingContent} from './reading.js'
import {createEditor,loadApi,buildDocsConfig} from '../../.tools/zen/packages/oo-offline/src/index.ts'
const type=location.hash.slice(1)
const legacy=['doc','xls','ppt'].includes(type)
const status=document.querySelector('#status'), button=document.querySelector('#save')
const show=msg=>status.textContent=msg
function bindPinch(w,api){
 let span=0
 const capture={capture:true,passive:false}
 function gesture(e){
   if(e.touches.length!==2){span=0;return}
   e.preventDefault()
   e.stopImmediatePropagation()
   const [a,b]=e.touches
   const next=Math.hypot(a.clientX-b.clientX,a.clientY-b.clientY)
   if(!span){span=next;return}
   const scale=next/span
   if(scale>0.85&&scale<1.18)return
   if(scale>1)api.zoomIn()
   else api.zoomOut()
   span=next
 }
 w.addEventListener('touchstart',gesture,capture)
 w.addEventListener('touchmove',gesture,capture)
 for(const kind of ['touchend','touchcancel'])w.addEventListener(kind,()=>{span=0},capture)
}
// Each view/edit transition creates a fresh SDK frame. Keep reader styles
// local to the view frame so the editor retains all its own controls.
const slides=document.createElement('button')
slides.hidden=true
slides.textContent='Slides'
document.querySelector('#read').before(slides)
function readingLayout(w,api){
 const doc=w.document
 const stage=doc.querySelector('#editor_sdk')?.closest('#viewport-hbox-layout > .layout-item')
 if(!stage)return
 stage.classList.add('docs-paper')
 const style=doc.createElement('style')
 style.textContent=`
   #left-menu, #toolbar .ribtab, #toolbar .btn-current-user,
   .synch-tip-root, #cell-editing-box, #cell-editing-box + .layout-resizer {display:none!important}
   #viewport-hbox-layout > .docs-paper {left:0!important;right:0!important;width:100%!important}
   #cell-editing-box ~ #editor_sdk {top:0!important;height:100%!important}
   #toolbar .tabs {visibility:hidden}
 `
 doc.head.append(style)
 w.dispatchEvent(new w.Event('resize'))
 api.Resize?.()
 api.asc_Resize?.()
 if(type==='xlsx'||type==='xls'){
   if(w.innerWidth<500)api.asc_setZoom?.(.85)
 }
 if(type==='pptx'||type==='ppt'){
   const thumbs=doc.getElementById('left-btn-thumbs')
   if(thumbs){
     slides.hidden=false
     slides.onclick=()=>thumbs.click()
     if(doc.getElementById('id_panel_thumbnails')?.offsetWidth)thumbs.click()
   }
 }
}
function fitPage(position){

 const visit=w=>{
  try{
   const api=w.Asc?.editor || w.editor
   if(typeof api?.zoomIn==='function'||typeof api?.asc_setZoom==='function'){
    sdk=api
    if(!editing)readingLayout(w,api)
    if(type==='docx'||type==='doc')api.zoomFitToWidth()
    if(type==='pptx'||type==='ppt')bindPinch(w,api)
    if(position){
      if(position.sheet!=null)api.asc_showWorksheet?.(position.sheet)
      if(position.scale)api.asc_setZoom?.(position.scale)
      if(position.zoom)api.zoom?.(position.zoom)
      if(position.page>0)api.goToPage?.(position.page)
      if(type==='docx'&&position.y)api.WordControl?.m_oScrollVerApi?.scrollToY(position.y)
    }
    if(!editing)return true
    // The SDK's modified flag can stay true after a local export.
    for(const kind of ['input','paste','cut','compositionend'])w.addEventListener(kind,changed,true)
    w.addEventListener('keydown',e=>{
      if((e.key.length===1&&!e.ctrlKey&&!e.metaKey)||['Backspace','Delete','Enter'].includes(e.key)||
         ((e.ctrlKey||e.metaKey)&&['b','i','u','z','y','v','x'].includes(e.key.toLowerCase())))changed()
    },true)
    w.addEventListener('pointerup',()=>{if(edited)changed()},true)
    return true
   }
   for(let i=0;i<w.frames.length;i++)if(visit(w.frames[i]))return true
  }catch{}
  return false
 }
 if(visit(window))console.info('Editor gestures ready')
}
let dirty=false, busy=false, edited=false, timer, leaving=false, failed=false
function changed(){
 if(!editing||!ready)return
 edited=true
 dirty=true
 clearTimeout(timer)
 timer=setTimeout(()=>save('draft'),3000)
}
document.querySelector('#close').onclick=()=>Office.close()
const read = document.querySelector('#read')
const paper = document.querySelector('#paper')
// Search paragraph text so a match can cross Word run/style boundaries.
const tools = document.querySelector('#reading-tools')
const query = document.querySelector('#find')
const counter = document.querySelector('#matches')
const prev = document.querySelector('#previous')
const next = document.querySelector('#next')
const larger = document.querySelector('#larger')
const smaller = document.querySelector('#smaller')
let matches = [], selected = 0, fontSize = 18, searchTimer
function chooseMatch(step) {
  paper.querySelector('.found')?.classList.remove('found')
  CSS.highlights?.delete('current')
  prev.disabled = next.disabled = matches.length < 2
  if (!matches.length) {
    counter.textContent = query.value.trim() ? '0 / 0' : ''
    return
  }
  selected = (selected + step + matches.length) % matches.length
  counter.textContent = (selected+1)+' / '+matches.length+(matches.length===1000?'+':'')
  const {p,start,end} = matches[selected]
  p.classList.add('found')
  const range = new Range()
  const walker = document.createTreeWalker(p,NodeFilter.SHOW_TEXT)
  let offset = 0, started = false
  for (let node; (node=walker.nextNode());) {
    const limit = offset + node.length
    if (!started && limit > start) {
      range.setStart(node,start-offset)
      started = true
    }
    if (limit >= end) {
      range.setEnd(node,end-offset)
      break
    }
    offset = limit
  }
  if (CSS.highlights && window.Highlight) CSS.highlights.set('current',new Highlight(range))
  const rect = range.getBoundingClientRect()
  const box = paper.getBoundingClientRect()
  paper.scrollTop += rect.top - box.top - box.height/2
  const grid = p.closest('.grid')
  if (grid) grid.scrollLeft += rect.left - grid.getBoundingClientRect().left - grid.clientWidth/2
}
function findText() {
  clearTimeout(searchTimer)
  selected = 0
  matches = []
  const value = query.value.trim()
  if (value) {
    const pattern = new RegExp(value.replace(/[.*+?^${}()|[\]\\]/g,'\\$&'),'giu')
    outer: for (const p of paper.querySelectorAll('p')) {
      for (const m of p.textContent.matchAll(pattern)) {
        matches.push({p,start:m.index,end:m.index+m[0].length})
        if (matches.length === 1000) break outer
      }
    }
  }
  chooseMatch(0)
  searchTimer = null
}
query.oninput = () => {
  clearTimeout(searchTimer)
  searchTimer = setTimeout(findText,140)
}
query.onkeydown = e => {
  if (e.key === 'Enter') {
    e.preventDefault()
    if (searchTimer) findText()
    else chooseMatch(e.shiftKey ? -1 : 1)
  }
  if (e.key === 'Escape') { query.value = ''; findText() }
}
prev.onclick = () => searchTimer ? findText() : chooseMatch(-1)
next.onclick = () => searchTimer ? findText() : chooseMatch(1)
function resizeText(delta) {
  const anchor = paper.querySelector('.found') || document.elementFromPoint(paper.clientWidth/2,paper.getBoundingClientRect().top+24)?.closest('p')
  const before = anchor?.getBoundingClientRect().top
  fontSize = Math.min(30,Math.max(14,fontSize + delta))
  paper.style.fontSize = fontSize+'px'
  smaller.disabled = fontSize <= 14
  larger.disabled = fontSize >= 30
  if (anchor) paper.scrollTop += anchor.getBoundingClientRect().top - before
}
smaller.onclick = () => resizeText(-2)
larger.onclick = () => resizeText(2)
let readToken = 0
function closeReading(){
 ++readToken
 tools.hidden = true
 query.value = ''
 findText()
 paper.hidden = true
 paper.replaceChildren()
 document.querySelector('#host').inert = !ready
 toggle.hidden = false
 read.textContent = 'Text'
 read.setAttribute('aria-pressed','false')
 if (ready && !editing) show('View only')
}
read.onclick = async () => {
 if (!paper.hidden) return closeReading()
 if (editing || !ready || type !== 'docx') return
 const token = ++readToken
 document.querySelector('#host').inert = true
 toggle.hidden = true
 read.textContent = 'Pages'
 read.setAttribute('aria-pressed','true')
 paper.hidden = false
 paper.textContent = 'Opening text…'
 show('Text only · No images')
 try {
   const response = await fetch('/reading-part',{cache:'no-store'})
   if (!response.ok) throw Error('No preview')
   const xml = await response.text()
   if (token !== readToken) return
   paper.replaceChildren(readingContent(xml))
   tools.hidden = false
   paper.scrollTop = 0
   paper.focus()
 } catch {
   if (token === readToken) paper.textContent = 'Text preview unavailable. Tap Pages to return to the document.'
 }
}
window.leave=()=>{
 if(!paper.hidden)return closeReading()
 if(busy){leaving=true;show('Saving…');return}
 if(failed){Office.confirmExit();return}
 if(dirty)save('leave')
 else if(editing&&ready)openMode(false)
 else Office.exitEditor()
}
const toggle=document.querySelector('#edit')
document.querySelector('#name').textContent=Office.filename()
let sdk,editing=false,ready=false,url,session=0,editor
function position(){
 if(!sdk)return
 const control=sdk.WordControl
 return {sheet:sdk.asc_getActiveWorksheetIndex?.(),scale:sdk.asc_getZoom?.(),
    page:sdk.getCurrentPage?.()??control?.m_oDrawingDocument?.m_lCurrentPage,
    zoom:control?.m_nZoomValue,y:control?.m_dScrollY}
}
async function openMode(edit){
 if(legacy&&edit)return
 slides.hidden=true
 slides.onclick=null
 toggle.hidden=legacy
 read.hidden=true
 const token=++session
 const fail=e=>{
  if(token!==session)return
  console.error(e?.message||'Viewer error')
  show('Error opening file')
  if(token===1&&!legacy&&!edit&&!ready&&!dirty){
   ++session // Ignore duplicate errors and late ready callbacks.
   Office.previewFailed()
  }
 }
 ready=false
 const host=document.querySelector('#host')
 host.inert=true
 clearTimeout(timer)
 edited=dirty=failed=leaving=false
 toggle.disabled=button.disabled=true
 button.hidden=!edit
 toggle.textContent=edit?'Done':'Edit'
 show('Opening…')
 try{
  const previous=position()
  sdk=null
  editing=edit
  Office.setEditing(false)
  editor?.destroy()
  if(url)URL.revokeObjectURL(url)
  const r=await fetch('/input.'+type+(!edit&&type==='docx'?'?view=1':''),{cache:'no-store'})
  if(!r.ok)throw Error('No document')
  url=URL.createObjectURL(await r.blob())
  const options={baseUrl:location.origin+'/',document:{fileType:type,title:Office.filename()||('Document.'+type),url},lang:'en',user:{id:'1',name:'Local'}}
  const events={onDocumentReady(){
   setTimeout(()=>{
    if(token!==session)return
    fitPage(previous)
    ready=true
    host.inert=false
    console.info("Document ready")
    Office.setEditing(edit)
    show(edit?'Editing':'View only')
    read.hidden=edit||type!=='docx'
    toggle.disabled=legacy
    button.disabled=!edit
   },500)
  },onError:fail}
  if(edit){
   editor=await createEditor({...options,container:'host',mode:'edit',...events,
    onStateChange:modified=>{if(token===session&&modified&&!busy)changed()}})
  }else{
   // The convenience factory grants edit permission even with mode=view.
   await loadApi(options.baseUrl)
   const config=buildDocsConfig({...options,mode:'view',events})
   Object.assign(config.document.permissions,{edit:false,review:false,comment:false,fillForms:false,modifyFilter:false,download:false})
   Object.assign(config.editorConfig.customization,{macros:false,plugins:false,compactHeader:true,toolbarHideFileName:true,help:false,feedback:false,about:false,logo:{visible:false}})
   document.querySelector('#host').innerHTML='<div id="viewer"></div>'
   const viewer=new window.DocsAPI.DocEditor('viewer',config)
   editor={destroy:()=>viewer.destroyEditor()}
  }
 }catch(e){fail(e)}
}
toggle.onclick=()=>editing?window.leave():openMode(true)
const hasSource=Office.hasOriginal()
button.textContent=hasSource?'Save…':'Save copy'
button.onclick=()=>save(hasSource?'choose':'copy')
async function save(mode){
 if(!editing||!ready||busy||(!dirty&&mode==='draft'))return
 busy=true
 clearTimeout(timer)
 dirty=false
 button.disabled=true
 show('Saving…')
 try{
  const {buffer}=await editor.save(type)
  if(!buffer.byteLength||buffer.byteLength>25165824)throw Error('Invalid copy size')
  const data=new Uint8Array(buffer)
  for(let i=0;i<data.length;i+=49152){
   if(!Office.chunk(i,btoa(String.fromCharCode(...data.subarray(i,i+49152)))))throw Error('Transfer failed')
  }
  Office.finish(mode)
 }catch(e){window.saved('Save failed',false)}
}
window.saved=(msg,ok=true)=>{
 busy=false
 failed=!ok
 button.disabled=false
 show(msg)
 if(!ok){dirty=true;leaving=false}
 else if(leaving){leaving=false;window.leave()}
 else if(dirty)changed()
}
window.draftReady=()=>{
 busy=false
 if(dirty)save('leave')
 else openMode(false)
}
window.flushDraft=()=>save('draft')
openMode(false)
