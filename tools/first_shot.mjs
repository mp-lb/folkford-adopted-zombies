// Longest frame during the very first burst, when any missing shaders would have to compile. Use with SCRIPT= and ?test
export default async ({ js, sleep }) => {
  let worst = 0, calm = 0; const watch = async ms => { let w = 0; const t = Date.now(); while (Date.now() - t < ms) { w = Math.max(w, await js('window.__stats.max_ms')); await sleep(60) } return w }
  await js('window.__in={yaw:0,pitch:0}'); await sleep(800); calm = await watch(800)
  await js('window.__in={yaw:0,pitch:0,trigger:true}'); worst = await watch(700); await js('window.__in={yaw:0,pitch:0}'); worst = Math.max(worst, await watch(900))
  console.log(`first burst: longest frame ${worst} ms (${calm} ms before firing), ${await js('window.__stats.gun.shots')} shots`)
}
