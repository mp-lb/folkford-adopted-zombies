// Injected by play_life.mjs: listens to everything the game sends to the speakers.
(() => {
  const was = AudioNode.prototype.connect
  AudioNode.prototype.connect = function (to, ...rest) {
    if (to instanceof AudioDestinationNode) {
      if (!window.__ear) { window.__ear = this.context.createAnalyser(); window.__ear.fftSize = 32768; window.__ear.smoothingTimeConstant = 0 }
      was.call(this, window.__ear)
    }
    return was.call(this, to, ...rest)
  }
  const db = x => +(10 * Math.log10(x + 1e-12)).toFixed(1)
  window.__hear = () => {
    const e = window.__ear; if (!e) return null
    const t = new Float32Array(e.fftSize), f = new Float32Array(e.frequencyBinCount), hz = e.context.sampleRate / e.fftSize; e.getFloatTimeDomainData(t); e.getFloatFrequencyData(f)
    const band = (a, b) => { let s = 0; for (let i = Math.round(a / hz); i < b / hz; i++) s += 10 ** (f[i] / 10); return db(s) }
    return { state: e.context.state, level: db(t.reduce((s, v) => s + v * v, 0) / t.length), peak: +Math.max(...t.map(Math.abs)).toFixed(3), low: band(30, 250), mid: band(250, 2000), high: band(2000, 9000) }
  }
})()
