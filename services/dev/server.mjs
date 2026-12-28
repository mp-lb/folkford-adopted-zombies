// Local test server: serves the web export and passes WebRTC signalling between two browsers. No dependencies.
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import { fileURLToPath } from 'node:url'
const here = path.dirname(fileURLToPath(import.meta.url)), root = path.resolve(here, '../../dist', process.env.WEB || 'web'), port = +process.env.PORT || 8060
const types = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png' }
const rooms = new Map()
const room = id => { const now = Date.now(); for (const [k, r] of rooms) if (now - r.at > 36e5) rooms.delete(k); if (!rooms.has(id)) rooms.set(id, { n: 0, host: [], client: [] }); const r = rooms.get(id); r.at = now; return r }
http.createServer((q, s) => {
  const u = new URL(q.url, 'http://x'), id = u.searchParams.get('room') || ''
  const send = (c, b, t = 'text/plain') => { s.writeHead(c, { 'Content-Type': t, 'Cache-Control': 'no-store' }); s.end(b) }
  if (u.pathname === '/join' || u.pathname === '/signal') {
    if (!/^[\w-]{1,32}$/.test(id)) return send(400, 'bad room')
    const r = room(id)
    if (u.pathname === '/join') return send(200, ['host', 'client'][r.n++] || 'full')
    const who = u.searchParams.get(q.method === 'POST' ? 'to' : 'me'); if (who !== 'host' && who !== 'client') return send(400, 'bad role')
    if (q.method !== 'POST') return send(200, JSON.stringify(r[who].splice(0)), 'application/json')
    let b = ''; q.on('data', d => { b += d; if (b.length > 65536) q.destroy() }); q.on('end', () => { try { const m = JSON.parse(b)
      // Browsers hide local addresses behind .local names, which do not always resolve. This server only accepts
      // connections from this machine, so both players are here and loopback is always right.
      if (m.cand) m.cand = m.cand.replace(/\S+\.local\b/, '127.0.0.1')
      r[who].push(m); send(200, 'ok') } catch { send(400, 'bad json') } }); return
  }
  if (u.pathname === '/pair') return send(200, fs.readFileSync(path.join(here, 'pair.html')), 'text/html')
  const f = path.join(root, path.normalize(decodeURIComponent(u.pathname === '/' ? '/index.html' : u.pathname)))
  if (!f.startsWith(root + path.sep) || !fs.existsSync(f) || !fs.statSync(f).isFile()) return send(404, 'not found')
  const h = { 'Content-Type': types[path.extname(f)] || 'application/octet-stream', 'Cache-Control': 'no-cache' }, br = /\bbr\b/.test(q.headers['accept-encoding'] || '') && fs.existsSync(f + '.br')
  if (br) h['Content-Encoding'] = 'br'
  h['Content-Length'] = fs.statSync(br ? f + '.br' : f).size; s.writeHead(200, h); fs.createReadStream(br ? f + '.br' : f).pipe(s)
}).listen(port, '127.0.0.1', () => console.log(`http://localhost:${port}`))
