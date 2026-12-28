// Scripted fight. Without OUT it takes no screenshots, which stall the game, so the speed it reports is real.
// SCRIPT=tools/play_yard.mjs OUT=dir node tools/browser_test.mjs 'http://localhost:8060/?test&map=yard&seed=3' 1
const OUT = process.env.OUT
export default async ({ js, sleep, snap, cdp }) => {
  let bad = 0; const ok = (what, pass, got) => { if (!pass) bad++; console.log(pass ? 'ok   ' : 'FAIL ', what, pass ? '' : JSON.stringify(got)) }
  const inp = o => js(`window.__in=${JSON.stringify(o)}`), tap = k => js(`window.__tap='${k}'`), shots = new Set(), once = async n => { if (OUT && !shots.has(n)) { shots.add(n); await snap(`${OUT}/yard_${n}.png`) } }
  const t0 = Date.now(), when = []; let s, top = 0, low = 99, frames = [], lows = [], fired = 0, seen = 0, drone = false, patrol = 0, kills = 0
  await once('start')
  while (Date.now() - t0 < 50000) {
    s = await js('window.__stats'); const f = s.fight; frames.push(s.max_ms); lows.push(s.fps); if (s.max_ms > 40) when.push(`${((Date.now() - t0) / 1000).toFixed(1)}s ${s.max_ms}ms patrol ${f.patrol} shots ${s.gun.shots} kills ${f.kills}`); low = Math.min(low, s.fps); top = Math.max(top, f.pressure); patrol = Math.max(patrol, f.patrol); kills = Math.max(kills, f.kills)
    if (f.dead) {
      await sleep(700); await once('killed'); await sleep(2200); await inp({}); const m = await js('window.__stats'); ok('death opens the menu', m.playing === false, m.playing)
      for (const type of ['mousePressed', 'mouseReleased']) await cdp('Input.dispatchMouseEvent', { type, x: 600, y: 200, button: 'left', buttons: 1, clickCount: 1 })
      await sleep(1500); const n = await js('window.__stats'); ok('a click starts again, healthy', n.playing && !n.fight.dead && n.fight.hp === 100 && n.gun.mag === 30, n.fight); break
    }
    if (f.pressure > .5) await once('pressed'); if (f.hp < 100) await once('wounded')
    if (s.gun.mag < 4 && !s.gun.action) { await inp({ stance: 2 }); await tap('reload'); await sleep(2700); continue }
    const [px, py, pz] = s.pos.match(/-?[\d.]+/g).map(Number), aim = (x, y, z) => { const dx = x - px, dy = y - (py + s.eye), dz = z - pz; return { yaw: Math.atan2(-dx, -dz), pitch: Math.atan2(dy, Math.hypot(dx, dz)) } }
    const near = f.foes.filter(q => q[4]).sort((a, b) => Math.hypot(a[0] - px, a[2] - pz) - Math.hypot(b[0] - px, b[2] - pz))[0]; let a
    if (near) { a = aim(near[0], near[1], near[2]); seen++ } else if (f.drone) { a = aim(...f.drone); drone = true }
    if (!a) { await inp({ stance: 0 }); await sleep(150); continue }
    if (near && Math.hypot(near[0] - px, near[2] - pz) < 16) await once('close')
    await inp({ ...a, aim: true, stance: 0 }); await sleep(420); if (near) await once('contact'); else await once('drone')
    await inp({ ...a, aim: true, stance: 0, trigger: true }); fired++; await sleep(170); await inp({ aim: true, stance: 0 }); await sleep(120)
  }
  frames.sort((a, b) => a - b); console.log(JSON.stringify({ patrol, kills, secs: ((Date.now() - t0) / 1000) | 0, top_pressure: top, lowest_fps: low, dips: lows.filter(v => v < 55).length + ' of ' + lows.length, worst_ms: frames.at(-1), p95_ms: frames[(frames.length * .95) | 0], slow: s.fight.slow, draws: s.draws, tris: s.tris, script_ms: s.script_ms, physics_ms: s.physics_ms, plans: s.fight.plans, dead: s.fight.dead }))
  if (when.length) console.log('slow frames', [...new Set(when)].join(' | '))
  ok('a patrol arrives', patrol >= 1); ok('soldiers come into view', seen > 0); ok('soldiers can be killed', kills > 0, kills); ok('their fire suppresses you', top > .02, top); const dips = lows.filter(v => v < 55).length / lows.length; if (!OUT) ok('runs at 60 fps: under 3% of moments dip, none past 50 ms', dips < .03 && frames.at(-1) < 50, [dips, frames.at(-1)])
  console.log(bad ? `FAILED ${bad}` : 'ALL PASSED')
}
