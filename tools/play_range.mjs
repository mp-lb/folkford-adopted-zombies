// Scripted session on the firing range. SCRIPT=tools/play_range.mjs OUT=dir node tools/browser_test.mjs 'http://localhost:8060/?test&map=range' 1
const OUT = process.env.OUT || '.'
export default async ({ js, sleep, snap }) => {
  let bad = 0; const ok = (what, pass, got) => { if (!pass) bad++; console.log(pass ? 'ok   ' : 'FAIL ', what, pass ? '' : JSON.stringify(got)) }
  const inp = o => js(`window.__in=${JSON.stringify(o)}`), tap = k => js(`window.__tap='${k}'`), st = async () => { await sleep(1100); return js('window.__stats') }
  // Yaw and pitch from the eye to a point, for a player standing still
  const at = async (x, y, z) => { const s = await js('window.__stats'), [px, py, pz] = s.pos.match(/-?[\d.]+/g).map(Number); const dx = x - px, dy = y - (py + s.eye), dz = z - pz; return { yaw: Math.atan2(-dx, -dz), pitch: Math.atan2(dy, Math.hypot(dx, dz)) } }
  await inp({}); await sleep(600); await snap(`${OUT}/hip.png`)
  const steel = await at(-12 - Math.log(2.5) * 1.6, 1.12, -25); await inp({ ...steel, aim: true }); await sleep(900); await snap(`${OUT}/ads.png`)
  await inp({ ...steel, aim: true, trigger: true }); await sleep(560); await inp({ aim: true })
  let s = await st(); ok('automatic fire uses ammunition', s.gun.shots >= 5 && s.gun.mag === 30 - s.gun.shots, s.gun); ok('recoil climbs, then partly settles', s.pitch > steel.pitch + .015 && s.pitch < steel.pitch + .12, [steel.pitch, s.pitch]); 
  const used = s.gun
  await inp({}); await sleep(400); await tap('reload'); for (const [i, t] of [500, 420, 480, 350].entries()) { await sleep(t); await snap(`${OUT}/reload${i}.png`) } await sleep(700)
  s = await st(); ok('careful reload keeps the part-used magazine', s.gun.mag === 30 && s.gun.spares.includes(used.mag), s.gun)
  await tap('check'); await sleep(850); await snap(`${OUT}/check.png`); await sleep(900)
  await inp({ y: 1, shift: true, yaw: 0 }); await sleep(450); await snap(`${OUT}/sprint.png`); await inp({ yaw: 0 }); s = await st(); ok('sprinting moves you', Number(s.pos.match(/-?[\d.]+/g)[2]) < 1.2, s.pos)
  await inp({ lean: 1, aim: true }); await sleep(700); await snap(`${OUT}/lean.png`); await inp({ stance: 4 }); s = await st(); ok('prone lowers the eye', s.eye < .5, s.eye); await inp({ stance: 0 }); s = await st(); ok('stands up again', s.eye > 1.6, s.eye)
  // The drill: hit the orange plate, then shoot whatever stands up
  let tries = 0
  do {
    const plate = await at(-1.6, 1.2, -6); await inp({ ...plate, aim: true }); await sleep(700); const before = await js('window.__stats')
    await inp({ ...plate, aim: true, trigger: true }); await sleep(90); await inp({ aim: true }); s = await st(); tries++
    if (s.drill.state === 'idle') console.log('plate missed', JSON.stringify({ plate, pos: before.pos, eye: before.eye, ads: before.gun.ads, action: before.gun.action, blocked: before.gun.blocked, fired: s.gun.shots - before.gun.shots }))
  } while (s.drill.state === 'idle' && tries < 3)
  ok('orange plate starts the drill', s.drill.state !== 'idle', s.drill)
  // This player reloads mid-wave and is slow to switch, so it may lose a few. tests/sightlines.gd checks that all can be seen.
  const t0 = Date.now()
  while (Date.now() - t0 < 40000) {
    s = await js('window.__stats'); if (s.drill.state === 'idle' && s.drill.last.time) break
    if (s.gun.mag < 5 && !s.gun.action) { await inp({}); await tap('reload'); await sleep(2700); continue }
    if (!s.drill.live.length) { await sleep(60); continue }
    const a = await at(...s.drill.live[0]); await inp({ ...a, aim: true }); await sleep(330); await inp({ ...a, aim: true, trigger: true }); await sleep(230); await inp({ aim: true }); await sleep(260)
  }
  s = await st(); ok('drill finishes with a score', s.drill.state === 'idle' && s.drill.last.time > 0 && s.drill.last.missed <= 3, s.drill); console.log('drill', JSON.stringify(s.drill), 'perf', s.fps, 'fps, 95% under', s.p95_ms, 'ms,', s.tris, 'tris,', s.draws, 'draws')
  await inp(await at(-4.1, 2.85, -3.33)); if (s.gun.action) await sleep(2500); await sleep(600); await snap(`${OUT}/board.png`); await inp({ yaw: 0, trigger: true }); for (let i = 0; i < 3; i++) await snap(`${OUT}/fire${i}.png`); await inp({}); console.log(bad ? `FAILED ${bad}` : 'ALL PASSED')
}
