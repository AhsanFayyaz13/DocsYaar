// Local opt-in build. Never package owner files or the prototype directory.
const fs = require('node:fs')
const path = require('node:path')
process.chdir(path.resolve(__dirname,'..'))
const output = '.tools/office-assets/office'
const src = '.tools/zen/public'
fs.mkdirSync(output,{recursive:true})
for (const name of ['vendor','assets','LICENSE.txt']) {
  fs.cpSync(path.join(src,name), path.join(output,name), {
    recursive:true,force:false,errorOnExist:false,
    filter: p => !['openmarkdown','sdkjs-plugins'].includes(path.basename(p)) && !p.includes('.bak')
  })
}
fs.copyFileSync('docs_yaar/office/index.html',path.join(output,'index.html'))
require('../.tools/oo-dev/node_modules/esbuild').buildSync({
  entryPoints:['docs_yaar/office/entry.js'],bundle:true,external:['xlsx'],
  outfile:path.join(output,'app.js'),platform:'browser',target:'chrome110'
})
