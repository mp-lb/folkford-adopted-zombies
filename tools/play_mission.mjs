// Plays the whole mission in the browser. Without OUT it takes no screenshots, which stall the game, so the speed it reports is real.
// Use tools/play_mission.sh, which plays it in three stages.
const OUT = process.env.OUT
const FROM = +process.env.FROM || 0, TO = +process.env.TO || 4   // which stages to play; pass leg=FROM in the URL too
export default async ({ js, sleep, snap, cdp }) => {
  let bad = 0; const ok = (what, pass, got) => { if (!pass) bad++; console.log(pass ? 'ok   ' : 'FAIL ', what, pass ? '' : JSON.stringify(got)) }
  const inp = o => js(`window.__in=${JSON.stringify(o)}`), tap = k => js(`window.__tap='${k}'`), shots = new Set(), once = async n => { if (OUT && !shots.has(n)) { shots.add(n); await snap(`${OUT}/mission_${n}.png`) } }, stats = () => js('window.__stats')
  let rest = 0; const trail = []; let mark = 0
  const click = async (x, y, button = 'left') => { for (const type of ['mousePressed', 'mouseReleased']) await cdp('Input.dispatchMouseEvent', { type, x, y, button, buttons: button === 'left' ? 1 : 2, clickCount: 1 }); await sleep(450) }
  let s = await stats(); const [W, H] = s.size.match(/\d+/g).map(Number), row = i => [W - 260, H / 2 - 190 + 39 + 27 + i * 62]
  if (!FROM) { await once('loadout'); ok('waits in the menu', !s.playing); ok('six points are spent on last time’s choice', s.fight.points === 0 && s.fight.have.vest === 1, s.fight)
  await click(...row(0)); s = await stats(); ok('putting the vest back returns 3 points', s.fight.points === 3, s.fight); await click(...row(1)); s = await stats(); ok('the suppressor can be taken', s.fight.have.quiet === 1 && s.fight.points === 0, s.fight)
  await once('loadout2') } await click(500, H - 60); await sleep(700); s = await stats(); ok('a click deploys', s.playing, s.playing); await once('start')
  const t0 = Date.now(), legs = {}, frames = [], lows = [], when = []; let shop = false, mine = 0, asked = 0, n = 0, stuck = 0, last = '', gun = false, cut = false, legWas = 0, same = '', since = Date.now(), froze = null
  while (Date.now() - t0 < (+process.env.SECS || 105) * 1000) {
    s = await stats(); const f = s.fight, m = s.mission; if (!m) break; const now_ = JSON.stringify([m.secs, s.script_ms, s.max_ms, s.p95_ms]); if (now_ !== same) { same = now_; since = Date.now() } else if (Date.now() - since > 5000) { const a = await js('__beat.frames'); await sleep(1000); froze = { at: m.secs, frames_in_a_second: await js('__beat.frames') - a, graphics_lost: await js('__beat.lost'), hidden: await js('document.hidden') }; break } frames.push(s.max_ms); lows.push(s.fps); if (s.max_ms > 45) when.push(`${((Date.now() - t0) / 1000).toFixed(0)}s ${s.max_ms}ms leg ${m.leg} foes ${f.foes.length}`)
    if (m.leg !== legWas) { legWas = m.leg; await once('leg' + m.leg) }
    legs[m.leg] ??= ((Date.now() - t0) / 1000) | 0; if (m.finished || m.leg >= TO) break
    if (!s.playing) { if (m.leg >= 1 && !shop) { shop = true; await once('supplies'); await click(500, H - 60); continue } break }
    const [px, py, pz] = s.pos.match(/-?[\d.]+/g).map(Number), dist = q => Math.hypot(q[0] - px, q.at(-1) - pz), aim = (x, y, z) => ({ yaw: Math.atan2(-(x - px), -(z - pz)), pitch: Math.atan2(y - (py + s.eye), Math.hypot(x - px, z - pz)) })
    if (Date.now() - mark > 4000) { mark = Date.now(); trail.push(`${((mark - t0) / 1000) | 0}s ${px.toFixed(0)},${pz.toFixed(0)} k${f.kills}${s.way?.length ? ' w' + s.way.length : ''} h${m.held}`) }
    if (s.gun.mag < 5 && !s.gun.action) { await inp({}); await tap('reload'); await sleep(2300); continue }
    const seen = [...f.foes.filter(q => q[4]).map(q => [q[0], q[1], q[2]]), ...m.sentries.filter(q => q[3]).map(q => [q[0], q[1], q[2]])].sort((a, b) => Math.hypot(a[0] - px, a[2] - pz) - Math.hypot(b[0] - px, b[2] - pz)), near = seen[0] && Math.hypot(seen[0][0] - px, seen[0][2] - pz)
    if (m.sentries.some(q => q[3])) { if (!gun) { gun = true; await inp(aim(...m.sentries.find(q => q[3]))); await sleep(200); await once('sentry') } }
    if (near < 32 && Date.now() > rest) { if (++mine % 5 === 0) rest = Date.now() + 6000; const a = aim(...seen[0]); await inp({ ...a, aim: true }); await sleep(300); await once('contact'); await inp({ ...a, aim: true, trigger: true }); await sleep(180); await inp({ aim: true }); await sleep(60); continue }
    let to = m.target ?? [-14, -99]; const box = m.junctions[0]
    if (m.leg === 0 && !m.cut[0]) to = box; else if (m.leg === 1 && !shop) to = m.crate
    const d = dist(to)
    if (m.target && to === m.target && d < 4.2 && m.leg !== 2 || to === box && d < 1.7) { await inp({ use: true }); await sleep(600); s = await stats(); if (s.mission.held > .3) { await once('work' + m.leg); await sleep(500); continue } }
    if (to === m.crate && d < 1.8) { await inp({}); await tap('refill'); await sleep(600); if ((await stats()).playing) shop = true; continue }
    if (Date.now() - asked > 1500) { asked = Date.now(); await js(`window.__want=[${to[0]},${to[1]}]`); stuck = s.pos === last ? stuck + 1 : 0; last = s.pos }
    await inp({ follow: true, shift: m.leg !== 2 || d > 3 }); if (++n === 30) await once('lane'); await sleep(120)
  }
  s = await stats(); frames.sort((a, b) => a - b); const m = s.mission
  console.log(JSON.stringify({ legs, secs: m.secs, kills: s.fight.kills, counters: m.counters, closed: m.closed, pos: s.pos, stuck, low: Math.min(...lows), dips: lows.filter(v => v < 55).length + ' of ' + lows.length, worst_ms: frames.at(-1), p95_ms: frames[(frames.length * .95) | 0], slow: s.fight.slow, draws: s.draws, tris: s.tris, vram: s.vram_mb, script_ms: s.script_ms, physics_ms: s.physics_ms }))
  if (process.env.TRAIL || !m.finished) console.log('trail', trail.join(' | '))
  if (when.length) console.log('slow frames', [...new Set(when)].slice(0, 12).join(' | '))
  if (froze?.hidden) console.log('RUN VOID: the browser hid the page and stopped drawing (display off, or lid closed). Run it again.')
  ok('the game never froze', !froze, froze)
  if (!FROM) ok('a junction box can be cut', m.cut[0], m.cut); ok('the relay can be cut', m.leg >= 1); if (FROM < 2 && TO > 1) { ok('supplies open at the crate', shop); ok('the charge can be planted', m.leg >= 2) } if (TO > 3) { ok('the core can be destroyed', m.leg >= 3); ok('the player can get out', m.finished, m); ok('the network answered twice', m.counters.length === 2 && m.counters.flat().length >= 3, m.counters) }
  if (m.finished) { await sleep(2000); await once('report'); s = await stats(); ok('a report follows', !s.playing); await click(500, H - 60); await sleep(1200); s = await stats(); ok('a click starts a new district', s.playing && s.mission.leg === 0 && s.fight.hp === 100, s.mission) }
  const dips = lows.filter(v => v < 55).length / lows.length; if (!OUT) ok('runs at 60 fps: under 3% of moments dip, none past 50 ms', dips < .03 && frames.at(-1) < 50, [dips, frames.at(-1)])
  console.log(bad ? `FAILED ${bad}` : 'ALL PASSED')
}
