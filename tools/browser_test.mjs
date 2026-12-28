// Runs the web build in a throwaway headless Chrome and reports measurements. The dev server must be running.
// node tools/browser_test.mjs URL [seconds=15] [cpuSlowdown=1] [screenshot.png] [cam,cam,...]
import { spawn } from 'node:child_process'; import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path'
const [url, secs = '15', slow = '1', shot, cams] = process.argv.slice(2), W = +process.env.W || 1920, H = +process.env.H || 1080
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'zt-')), bin = process.env.CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
const p = spawn(bin, ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${dir}`, '--no-first-run', '--no-default-browser-check', '--disable-background-networking', '--disable-sync', '--use-angle=metal', '--enable-gpu', '--mute-audio', ...(process.env.FLAGS ? process.env.FLAGS.split(' ') : []), `--window-size=${W},${H}`, 'about:blank'], { stdio: 'ignore' })
// When the Mac's display switches off, Chrome hides every page and stops drawing. That looks like a frozen game, so keep the display on until this ends.
if (process.platform === 'darwin') spawn('caffeinate', ['-d', '-w', String(process.pid)], { stdio: 'ignore' }).on('error', () => {})
const sleep = ms => new Promise(r => setTimeout(r, ms)), done = async c => { p.kill(); await new Promise(r => p.exitCode !== null || p.signalCode ? r() : p.once('exit', r)); fs.rmSync(dir, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 }); process.exit(c) }
setTimeout(() => { console.error('TIMEOUT'); done(2) }, (+secs + (+process.env.LIMIT || 75)) * 1000)
try {
  let port; for (let i = 0; !port && i < 100; i++) { await sleep(100); try { port = fs.readFileSync(path.join(dir, 'DevToolsActivePort'), 'utf8').split('\n')[0] } catch {} }
  const t = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(x => x.type === 'page'), ws = new WebSocket(t.webSocketDebuggerUrl); await new Promise(r => ws.onopen = r)
  let n = 0; const wait = new Map(), logs = []
  ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id) wait.get(m.id)?.(m.result || m); else if (m.method === 'Runtime.exceptionThrown') logs.push(m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text); else if (m.method === 'Runtime.consoleAPICalled' && /error|warn/.test(m.params.type)) logs.push(m.params.args.map(a => a.value).join(' ')) }
  const cdp = (method, params = {}) => new Promise(r => { wait.set(++n, r); ws.send(JSON.stringify({ id: n, method, params })) }), js = async x => (await cdp('Runtime.evaluate', { expression: x, returnByValue: true, awaitPromise: true })).result?.value
  await cdp('Runtime.enable'); await cdp('Page.enable'); await cdp('Emulation.setDeviceMetricsOverride', { width: W, height: H, deviceScaleFactor: 1, mobile: false })
  if (process.env.INJECT) await cdp('Page.addScriptToEvaluateOnNewDocument', { source: fs.readFileSync(process.env.INJECT, 'utf8') })
  // Counts drawn frames and notices a lost graphics card, so that a frozen game can be told from a slow one.
  await cdp('Page.addScriptToEvaluateOnNewDocument', { source: `window.__beat={frames:0,lost:0};(function f(){__beat.frames++;requestAnimationFrame(f)})();document.addEventListener('webglcontextlost',()=>__beat.lost++,true)` })
  const t0 = Date.now(); await cdp('Page.navigate', { url })
  const all = `[window,...[...document.querySelectorAll('iframe')].map(f=>f.contentWindow)].map(w=>w.__stats).filter(Boolean)`, pair = url.includes('/pair')
  while (Date.now() - t0 < 25000 && !await js(pair ? `${all}.filter(s=>s.net?.connected).length>1` : `${all}.length>0`)) await sleep(200)
  console.log('ready after', ((Date.now() - t0) / 1000).toFixed(1), 's'); if (+slow > 1) await cdp('Emulation.setCPUThrottlingRate', { rate: +slow })
  await sleep(1500); const got = [], end = Date.now() + secs * 1000; while (Date.now() < end) { await sleep(600); got.push(await js(all)) }
  const last = got.at(-1); last?.forEach((s, i) => { const f = got.map(g => g[i]).filter(Boolean), v = k => f.map(x => x[k]).sort((a, b) => a - b); console.log(JSON.stringify({ median_fps: v('fps')[f.length >> 1], lowest_fps: v('fps')[0], median_p95_ms: v('p95_ms')[f.length >> 1], worst_ms: v('max_ms').at(-1), script_ms: v('script_ms')[f.length >> 1], draws: v('draws').at(-1), tris: v('tris').at(-1), vram_mb: s.vram_mb, size: s.size, pos: s.pos, net: s.net })) })
  if (shot) for (const c of (cams || '').split(',')) { if (c) { await js(`window.__cam=${c}`); await sleep(1300) } const r = await cdp('Page.captureScreenshot', { format: 'png' }); const f = c ? shot.replace('.png', `${c}.png`) : shot; fs.writeFileSync(f, Buffer.from(r.data, 'base64')); console.log('saved', f) }
  if (process.env.EYES) for (const [name, ...e] of JSON.parse(fs.readFileSync(process.env.EYES, 'utf8'))) {   // stills from chosen places in a mission (needs &test)
    await js(`window.__eye=${JSON.stringify(e)}`); await sleep(1300); const s = (await js(all))[0]; console.log(name, s.fps, 'fps', s.worst_ms ?? s.max_ms, 'ms worst', s.draws, 'draws', s.tris, 'tris', s.vram_mb, 'MB')
    fs.writeFileSync(`${process.env.OUT || '.'}/${name}.png`, Buffer.from((await cdp('Page.captureScreenshot', { format: 'png' })).data, 'base64'))
  }
  if (process.env.PLAY) {   // real mouse and keyboard events: deploy, walk, look, then press Escape
    const st = async l => console.log(l, JSON.stringify(await js('({playing:__stats.playing,pos:__stats.pos,yaw:__stats.yaw,locked:!!document.pointerLockElement})')))
    const mouse = (type, x, y, b = 'none') => cdp('Input.dispatchMouseEvent', { type, x, y, button: b, buttons: b === 'left' ? 1 : 0, clickCount: b === 'left' ? 1 : 0 }), key = (type, code, key, vk) => cdp('Input.dispatchKeyEvent', { type, code, key, windowsVirtualKeyCode: vk })
    await st('menu    '); await mouse('mousePressed', 600, 500, 'left'); await mouse('mouseReleased', 600, 500, 'left'); await sleep(1500); await st('deployed')
    await key('keyDown', 'KeyW', 'w', 87); await sleep(1500); await key('keyUp', 'KeyW', 'w', 87); await sleep(1200); await st('walked  ')
    for (let i = 0; i < 10; i++) await mouse('mouseMoved', 600 + i * 20, 500); await sleep(1200); await st('looked  ')
    await js('document.exitPointerLock()'); await sleep(1300); await st('released')
  }
  const snap = async f => { const r = await cdp('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(f, Buffer.from(r.data, 'base64')) }
  if (process.env.SCRIPT) await (await import(path.resolve(process.env.SCRIPT))).default({ js, sleep, snap, cdp })   // a scripted play session
  if (process.env.EVAL) console.log(JSON.stringify(await js(process.env.EVAL), null, 1))
  if (logs.length) console.log('LOGS', [...new Set(logs)].slice(0, 12).join('\n')); await done(0)
} catch (e) { console.error(e); await done(1) }
