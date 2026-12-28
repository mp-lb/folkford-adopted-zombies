// Puts the magazine pouch back, stands still until killed, then tries again.
// SCRIPT=tools/play_death.mjs node tools/browser_test.mjs 'http://localhost:8060/?test&menu&leg=1&seed=4' 1
export default async ({ js, sleep, snap, cdp }) => {
  let bad = 0; const ok = (what, pass, got) => { if (!pass) bad++; console.log(pass ? 'ok   ' : 'FAIL ', what, pass ? '' : JSON.stringify(got)) }, stats = () => js('window.__stats')
  const click = async (x, y) => { for (const type of ['mousePressed', 'mouseReleased']) await cdp('Input.dispatchMouseEvent', { type, x, y, button: 'left', buttons: 1, clickCount: 1 }); await sleep(500) }
  let s = await stats(); const [W, H] = s.size.match(/\d+/g).map(Number)
  ok('a pouch means six spare magazines', s.gun.spares.length === 6, s.gun); await click(W - 260, H / 2 - 190 + 39 + 27 + 4 * 62); await click(500, H - 60); s = await stats()
  ok('putting it back means four', s.playing && s.gun.spares.length === 4 && s.fight.points === 4, [s.gun, s.fight.points])   // 1 back, and 3 for the relay
  for (let i = 0; i < 120 && !(s = await stats()).fight.dead; i++) await sleep(500)
  ok('standing still gets you killed', s.fight.dead, s.fight); await sleep(2600); s = await stats(); ok('the report opens', !s.playing); if (process.env.OUT) await snap(`${process.env.OUT}/death.png`)
  ok('the next loadout is what you started with', s.fight.points === 1 && s.fight.have.vest === 1, s.fight)
  await click(500, H - 60); await sleep(900); s = await stats(); ok('a click tries again', s.playing && s.fight.hp === 100 && s.mission.leg === 0, s.mission); ok('it remembers the way you came: a sentry waits', s.mission.sentries.length === 1, s.mission.sentries)
  console.log(bad ? `FAILED ${bad}` : 'ALL PASSED')
}
