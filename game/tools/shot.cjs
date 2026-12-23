// Unsichtbar ausprobieren und fotografieren: startet den Export „WebDev“ in Chromium ohne Fenster.
// Aufruf: node tools/shot.cjs schritte.cjs [Ausgabeordner]
//   (module.exports.touch = true: mit Touch-Bedienung, .size = {width, height}, .query = '?…')
//   schritte.cjs: module.exports = async ({gd, shot, page, wait}) => { await gd("func run(k, root): ..."); await shot("name") }
// (Bilder der Dinge: tools/icons.cjs)
// Vorher: godot --headless --path . --export-release WebDev build/webdev/index.html
const http = require('http'), fs = require('fs'), path = require('path'), os = require('os')
const { chromium } = require(process.env.PLAYWRIGHT || path.join(os.homedir(), 'claude/tools/pw/node_modules/playwright'))
const dir = path.join(__dirname, '..', 'build', 'webdev')
const out = process.argv[3] || path.join(os.homedir(), '.cache/glossonauts-shots')
fs.mkdirSync(out, { recursive: true })
const types = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm' }
const server = http.createServer((q, r) => {
  const f = path.join(dir, path.normalize(decodeURIComponent(q.url.split('?')[0])).replace(/^\/$/, '/index.html'))
  if (!f.startsWith(dir) || !fs.existsSync(f)) { r.writeHead(404); return r.end() }
  r.writeHead(200, { 'content-type': types[path.extname(f)] || 'application/octet-stream' })
  fs.createReadStream(f).pipe(r)
})
;(async () => {
  await new Promise(r => server.listen(0, '127.0.0.1', r))
  const steps = require(path.resolve(process.argv[2]))
  const shell = process.env.CHROME || path.join(os.homedir(), '.cache/ms-playwright/chromium_headless_shell-1234/chrome-headless-shell-linux64/chrome-headless-shell')
  const browser = await chromium.launch({ executablePath: shell, args: ['--no-sandbox', '--use-angle=gl-egl', '--enable-gpu', '--ignore-gpu-blocklist'] })
  const page = await browser.newPage({ viewport: steps.size || { width: 1280, height: 720 }, hasTouch: !!steps.touch })
  page.on('console', m => { const t = m.text(); if (/error|warn|SCRIPT|at:|dbg/i.test(t) && !/GPU stall|swiftshader/i.test(t)) console.log('  [' + m.type() + ']', t.slice(0, 400)) })
  page.on('pageerror', e => console.log('  [pageerror]', String(e).slice(0, 400)))
  const wait = ms => page.waitForTimeout(ms)
  try {
    await page.goto(`http://127.0.0.1:${server.address().port}/${steps.query || ''}`)
    await page.waitForFunction('window.gdReady', null, { timeout: 90000 })
    const gd = async src => {
      await page.evaluate(s => { window.gdOut = undefined; window.gd(s) }, src)
      await page.waitForFunction('window.gdOut !== undefined', null, { timeout: 60000 })
      const o = await page.evaluate('String(window.gdOut)')
      if (o !== '<null>' && o.length < 2000) console.log('  gd:', o)
      return o
    }
    const shot = async name => { await page.screenshot({ path: path.join(out, name + '.png') }); console.log(path.join(out, name + '.png')) }
    await steps({ gd, shot, page, wait })
  } catch (e) { console.log('FEHLER', e.message.slice(0, 600)); process.exitCode = 1 }
  await browser.close(); server.close()
})()
