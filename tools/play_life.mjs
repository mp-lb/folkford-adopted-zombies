// Checks the things that make the street feel alive: listens in several places, frightens the pigeons, cuts nothing. Run through play_life.sh.
export default async ({ js, sleep, snap, cdp }) => {
  let bad = 0; const ok = (what, good, info = '') => { if (!good) bad++; console.log(good ? 'ok   ' : 'FAIL ', what, good ? '' : JSON.stringify(info)) }
  const life = async () => (await js('__stats')).mission.life, mid = a => a.slice().sort((x, y) => x - y)[a.length >> 1]
  const mouse = type => cdp('Input.dispatchMouseEvent', { type, x: 600, y: 500, button: 'right', buttons: type === 'mousePressed' ? 2 : 0, clickCount: 1 })
  // A click lets the browser play sound. The right button, because the left one can fire the rifle.
  await mouse('mousePressed'); await mouse('mouseReleased'); await sleep(1500)
  const at = async (name, eye, n = 6) => {
    await js(`window.__eye=${JSON.stringify(eye)}`); await sleep(1600); const got = []
    for (let i = 0; i < n; i++) { got.push(await js('__hear()')); await sleep(500) }
    const l = await life(), m = k => mid(got.map(g => g[k])); console.log(name.padEnd(10), JSON.stringify({ level: m('level'), quietest: Math.min(...got.map(g => g.level)), peak: Math.max(...got.map(g => g.peak)), low: m('low'), mid: m('mid'), high: m('high'), calm_mid: Math.min(...got.map(g => g.mid)), gust: l.gust, inside: l.inside, hums: l.hums, birds: l.birds }))
    return { level: m('level'), steady: Math.min(...got.map(g => g.level)), mid: m('mid'), calm: Math.min(...got.map(g => g.mid)), peak: Math.max(...got.map(g => g.peak)), ...l, state: got[0].state }
  }
  const first = await life(), [trade, , x, z] = first.shops.find(s => s[1]) || first.shops[0], tgt = first.relay
  const [fx, fz] = first.flocks[0]
  const start = await at('start', [0.5, 1.6, 5.4, 0, 1.6, -20]); if (process.env.OUT) { await js(`window.__eye=${JSON.stringify([fx * .5, 1.5, fz + 8.6, fx, 0.5, fz])}`); await sleep(500); await snap(process.env.OUT + '/flock.png') }
  await js(`window.__eye=null`)
  const before = await life(); await js(`window.__in={trigger:true}`); await sleep(250); await js('window.__in={}'); await sleep(900); const after = await life(); if (process.env.OUT) await snap(process.env.OUT + '/flushed.png')
  ok('a shot sends the pigeons up', before.birds[0] === 20 && after.birds[0] < 20, [before.birds, after.birds])
  const step = await (async () => { await js(`window.__eye=null`); await js(`window.__in={y:1}`); const got = []; for (let i = 0; i < 4; i++) { await sleep(700); got.push(await js('__hear()')) } await js('window.__in={}'); return Math.max(...got.map(g => g.peak)) })(), shop = await at('shop', [x, 1.6, z, x, 1.6, z + 4]), relay = await at('relay', [tgt[0] + 2, 1.6, tgt[1], ...[tgt[0], 1.2, tgt[1]]])
  await js(`window.__eye=${JSON.stringify([0.5, 1.6, 5.4, 0, 1.6, -20])}`); await sleep(800)
  ok('the browser plays sound', start.state === 'running', start.state)
  ok('the street is never silent, and never loud', start.level > -58 && start.level < -28, start.level)
  ok('between passing sounds a shop is quieter than the street', shop.inside === 1 && shop.calm < start.mid - 5, [shop.calm, start.mid])
  ok('a shop has its own sounds', shop.hums.includes('clock'), shop.hums); ok('the relay hums', relay.hums.includes('hum_net'), relay.hums); console.log('own footsteps peak', step); ok('the relay is not loud enough to hide footsteps', relay.steady < -30, relay.steady)
  ok('nothing is close to clipping', Math.max(start.peak, shop.peak, relay.peak) < .7, [start.peak, shop.peak, relay.peak])
  let gusts = [], blowing = 0; for (let i = 0; i < 20; i++) { const l = await life(); gusts.push(l.gust); blowing = Math.max(blowing, l.blowing); await sleep(600) }
  ok('the wind comes and goes', Math.max(...gusts) - Math.min(...gusts) > .15, [Math.min(...gusts), Math.max(...gusts)]); ok('paper blows about', blowing > 0, blowing)
  ok('things are heard now and then', (await life()).plays >= 3, (await life()).plays); console.log(bad ? 'FAILED ' + bad : 'ALL PASSED')
}
