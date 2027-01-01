// Native text shaping keeps joined emoji and Arabic readable when a canvas
// font lacks a glyph. Never insert document markup into the live page.
export function readingContent(xml) {
  if (/<!DOCTYPE|<!ENTITY/.test(xml)) throw Error('Unsupported XML')
  const doc = new DOMParser().parseFromString(xml, 'application/xml')
  const ns = doc.documentElement.namespaceURI
  const body = doc.getElementsByTagNameNS(ns, 'body')[0]
  if (!body || doc.getElementsByTagName('parsererror').length) throw Error('Invalid body')
  const article = document.createElement('article')
  const attr = (el, key) => el?.getAttributeNS(ns, key)
  const val = (el, name) => attr(el?.getElementsByTagNameNS(ns, name)[0], 'val')
  const enabled = (el, name) => {
    const node = el?.getElementsByTagNameNS(ns, name)[0]
    return node && !['false','0','off','none'].includes(attr(node,'val'))
  }
  const segmenter = typeof Intl.Segmenter === 'function'
    ? new Intl.Segmenter(undefined, {granularity:'grapheme'}) : null
  const highlights = {
    black:'000000', blue:'0000ff', cyan:'00ffff', green:'00ff00', magenta:'ff00ff',
    red:'ff0000', yellow:'ffff00', white:'ffffff', darkBlue:'000080',
    darkCyan:'008080', darkGreen:'008000', darkMagenta:'800080', darkRed:'800000',
    darkYellow:'808000', darkGray:'808080', lightGray:'c0c0c0',
  }
  const rgb = value => /^[a-f0-9]{6}$/i.test(value) ? value : null
  const shading = props => rgb(attr(props?.getElementsByTagNameNS(ns,'shd')[0],'fill'))
  function background(el, fill) {
    if (!fill) return
    el.style.backgroundColor = '#' + fill
    const [r,g,b] = [0,2,4].map(i => parseInt(fill.slice(i,i+2),16))
    el.style.color = (299*r + 587*g + 114*b) < 135000 ? '#fff' : '#172726'
  }
  const containers = new Map()
  function destination(para) {
    const cell = para.closest('tc')
    const row = cell?.closest('tr')
    const table = row?.closest('tbl')
    if (!table) return article
    if (!containers.has(table)) {
      const wrap = document.createElement('div')
      wrap.className = 'grid'
      const grid = document.createElement('table')
      wrap.append(grid)
      article.append(wrap)
      containers.set(table,grid)
    }
    if (!containers.has(row)) {
      const tr = containers.get(table).insertRow()
      for (const item of row.children) {
        if (item.localName !== 'tc') continue
        const td = tr.insertCell()
        if (item.firstElementChild?.localName === 'tcPr') background(td,shading(item.firstElementChild))
        const span = Number(val(item.firstElementChild,'gridSpan'))
        if (span > 1 && span <= 256) td.colSpan = span
        containers.set(item,td)
      }
      containers.set(row,tr)
    }
    return containers.get(cell) || article
  }
  // Windows emoji fonts show regional indicators as separate letters.
  // Preserve the actual flag for copying, with a readable region label.
  const regions = navigator.userAgent.includes('Windows') && typeof Intl.DisplayNames === 'function'
    ? new Intl.DisplayNames(['en'], {type:'region'}) : null
  function writeText(span,value) {
    if (!regions) { span.textContent = value; return }
    let cursor = 0
    for (const match of value.matchAll(/\p{Regional_Indicator}{2}/gu)) {
      const flag = match[0]
      const code = Array.from(flag,c=>String.fromCharCode(c.codePointAt(0)-0x1f1e6+65)).join('')
      const label = document.createElement('bdi')
      label.dataset.region = regions.of(code) || code
      label.setAttribute('aria-label',label.dataset.region)
      label.textContent = flag
      span.append(value.slice(cursor,match.index),label)
      cursor = match.index + flag.length
    }
    span.append(value.slice(cursor))
  }
  let count = 0
  for (const para of body.getElementsByTagNameNS(ns,'p')) {
    if (++count > 40000) throw Error('Preview too large')
    if (para.closest('del, moveFrom, txbxContent')) continue
    const p = document.createElement('p')
    const paraProps = para.firstElementChild?.localName === 'pPr' ? para.firstElementChild : null
    p.dir = enabled(paraProps,'bidi') ? 'rtl' : 'auto'
    const align = val(paraProps,'jc')
    if (['left','right','center','both','start','end'].includes(align)) p.style.textAlign = align === 'both' ? 'justify' : align
    const style = val(para,'pStyle') || ''
    if (/^(Title|Heading[1-6])$/i.test(style)) p.className = 'heading'
    const runs = []
    let text = ''
    for (const run of para.getElementsByTagNameNS(ns,'r')) {
      if (++count > 40000) throw Error('Preview too large')
      if (run.closest('del, moveFrom, txbxContent') || run.closest('p') !== para) continue
      const props = run.getElementsByTagNameNS(ns,'rPr')[0]
      if (enabled(props,'vanish')) continue
      const start = text.length
      for (const child of run.children) {
        if (child.namespaceURI !== ns) continue
        if (child.localName === 't') text += child.textContent
        if (child.localName === 'tab') text += '\t'
        if (child.localName === 'br' || child.localName === 'cr') text += '\n'
      }
      if (start < text.length) runs.push({start,props})
    }
    if (!text) continue
    // A glyph may cross a style boundary. Keep its first character's style.
    if (!segmenter) runs.splice(1)
    else if (runs.length > 1) {
      const segments = segmenter.segment(text)
      for (const run of runs) {
        const part = segments.containing(run.start)
        if (part.index !== run.start) run.start = part.index + part.segment.length
      }
    }
    runs.forEach(({start,props},i) => {
      const value = text.slice(start,runs[i+1]?.start)
      if (!value) return
      const span = document.createElement('span')
      writeText(span,value)
      if (enabled(props,'b') || enabled(props,'bCs')) span.style.fontWeight = 'bold'
      if (enabled(props,'i') || enabled(props,'iCs')) span.style.fontStyle = 'italic'
      const lines = []
      const underline = val(props,'u')
      if (enabled(props,'u')) lines.push('underline')
      if (enabled(props,'strike') || enabled(props,'dstrike')) lines.push('line-through')
      if (lines.length) span.style.textDecorationLine = lines.join(' ')
      if (['double','dotted','dashed','wave'].includes(underline))
        span.style.textDecorationStyle = underline === 'wave' ? 'wavy' : underline
      if (enabled(props,'caps')) span.style.textTransform = 'uppercase'
      if (enabled(props,'smallCaps')) span.style.fontVariantCaps = 'small-caps'
      const vertical = val(props,'vertAlign')
      if (vertical === 'superscript' || vertical === 'subscript') {
        span.style.verticalAlign = vertical === 'superscript' ? 'super' : 'sub'
        span.style.fontSize = '.78em'
      }
      const color = val(props,'color')
      const fill = rgb(highlights[val(props,'highlight')]) || shading(props)
      background(span,fill)

      if (/^[a-f0-9]{6}$/i.test(color)) {
        span.style.color = '#' + color
        if (!span.style.backgroundColor && [0,2,4].every(j => parseInt(color.slice(j,j+2),16)>180))
          span.style.backgroundColor = '#243b3a'
      }
      const size = Number(val(props,'sz'))
      if (size > 0 && !span.style.verticalAlign) span.style.fontSize = Math.min(2.2,Math.max(.85,size/24))+'em'
      p.append(span)
    })
    destination(para).append(p)
  }
  if (!article.childElementCount) throw Error('No readable paragraphs')
  return article
}
