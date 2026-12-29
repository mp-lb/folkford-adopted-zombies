"""Synthesises the street's and shops' own sounds. Run: blender -b --factory-startup -P ambience.py
Kept apart from sounds.py, so that the weapons never change when the street does. Beds and hums are built to loop without a seam."""
import numpy as np, wave, os
OUT = os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + '/../../game/content/audio'); R = np.random.default_rng(11); SR = 44100
def T(s): return np.arange(int(s * SR)) / SR
def env(x, L, lo, hi, soft=.3):
    f = np.fft.rfftfreq(len(x), 1 / SR); g = 1 / (1 + (f / hi) ** (2 / soft)) / (1 + (lo / np.maximum(f, 1e-3)) ** (2 / soft)); return np.fft.irfft(np.fft.rfft(x) * g, len(x))
def hiss(s, lo, hi, soft=.3): x = env(R.standard_normal(int(s * SR)), s, lo, hi, soft); return x / x.std()   # its ends meet, because the filter works on a circle
def slow(s, n, lo, hi, p=1.):
    """A wandering level that also ends where it began."""
    t = T(s) / s; x = sum(np.sin(2 * np.pi * k * t + R.random() * 6.28) / k ** .5 for k in range(1, n + 1)); x = (x - x.min()) / (x.max() - x.min()); return lo + (hi - lo) * x ** p
def noise(s, lo, hi, dec, att=.0005): t = T(s); x = hiss(s, lo, hi); return x / np.abs(x).max() * np.exp(-t / dec) * np.minimum(1, t / att)
def ring(s, fs, dec): t = T(s); return sum(a * np.sin(2 * np.pi * f * t + R.random() * 6) * np.exp(-t / (dec * d)) for f, a, d in fs)
def add(o, x, at=0., g=1.): i = int(at * SR); n = min(len(x), len(o) - i); o[i:i + n] += x[:n] * g
def bump(s, p=2.): return np.sin(np.linspace(0, np.pi, int(s * SR))) ** p
def far(x, L, hi, wet=1.):
    """Heard from streets away: dull, and smeared by the houses between."""
    n = int(L * SR); t = np.arange(n) / SR; ir = R.standard_normal(n) * np.exp(-t / (L / 5)) * np.minimum(1, t / .02); m = len(x) + n; y = np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir, m), m); y /= np.abs(y).max(); d = np.zeros(m); d[:len(x)] = x / np.abs(x).max(); y = y * wet + d * (1 - wet); f = np.fft.rfftfreq(m, 1 / SR); return np.fft.irfft(np.fft.rfft(y) / (1 + (f / hi) ** 4), m)
import sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from recordings import TABLE as RECORDED   # these are real recordings now
def save(name, x, peak, loop=False, sr=22050):
    if name in RECORDED: return
    if not loop: x = x.copy(); n = int(.03 * SR); x[-n:] *= np.linspace(1, 0, n)
    if sr != SR:   # halve the rate by cutting the spectrum, which keeps loops seamless
        m = len(x) // 2 * 2; X = np.fft.rfft(x[:m]); x = np.fft.irfft(X[:m // 4 + 1], m // 2)
    x = x / np.abs(x).max() * peak
    with wave.open(f'{OUT}/{name}.wav', 'wb') as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr); w.writeframes((x * 32767).astype('<i2').tobytes())
# Beds
L = 11.; save('bed_wind', hiss(L, 90, 420) * slow(L, 5, .35, 1.) + hiss(L, 380, 1300) * slow(L, 7, .02, .30, 1.6) + hiss(L, 1500, 5000) * slow(L, 9, .0, .07, 2.), .6, True)
L = 13.; t = T(L); hum = sum(a * np.sin(2 * np.pi * round(f * L) / L * t) for f, a in ((50, .5), (100, .35), (149.9, .12), (200, .07))); save('bed_city', hiss(L, 35, 160) * slow(L, 4, .6, 1.) + hiss(L, 200, 700) * slow(L, 5, .05, .16) + hum * slow(L, 3, .1, .3), .6, True)
L = 9.; t = T(L); save('bed_room', hiss(L, 60, 230) * slow(L, 4, .7, 1.) + hiss(L, 900, 3500) * .03 + sum(a * np.sin(2 * np.pi * round(f * L) / L * t) for f, a in ((100, .25), (200, .12), (300, .06))), .5, True)
# Hums that belong to a thing. Whole numbers of cycles, so they loop.
L = 4.; t = T(L); C = lambda f, a: a * np.sin(2 * np.pi * round(f * L) / L * t)
save('hum_net', (C(110, .6) + C(110.5, .5) + C(220, .3) + C(329.75, .22) + C(440.5, .12) + C(659.25, .10) + C(987.75, .05)) * (1 + .15 * np.sin(2 * np.pi * t / 4)) + hiss(L, 1800, 5200) * .02, .5, True)
save('hum_box', np.tanh((C(100, .8) + C(200, .6) + C(300, .35) + C(500, .2) + C(1100, .06)) * 1.6) * (.8 + .2 * np.sin(2 * np.pi * t * 1.5)) + hiss(L, 2500, 7000) * .03, .4, True)
save('hum_lamp', C(100, .3) + C(200, .5) + C(400, .25) + C(1200, .12) + C(2400, .06) + hiss(L, 2000, 6000) * .05 * (R.random() + .5), .35, True)
L = 2.; o = np.zeros(int(L * SR)); [add(o, ring(.09, [(2300 * f, .5, 1), (3900 * f, .4, .7), (820 * f, .5, 1.2)], .011) + noise(.09, 900, 7000, .003) * .5, a, g) for a, f, g in ((.02, 1., 1.), (.52, .88, .8), (1.02, 1., .95), (1.52, .88, .8))]; save('clock', o, .4, True)
# A radio somebody left on: a slow waltz, written for this game, through a small speaker
B = .52; bars = [('A2', 'C4', 'E4'), ('D3', 'F4', 'A4'), ('E3', 'G#3', 'D4'), ('A2', 'C4', 'E4'), ('F2', 'A3', 'C4'), ('D3', 'F4', 'A4'), ('E3', 'G#3', 'B3'), ('A2', 'E3', 'C4')]
tune = [('E4', 2), ('C4', 1), ('D4', 2), ('F4', 1), ('E4', 1), ('D4', 1), ('B3', 1), ('C4', 3), ('A4', 2), ('G4', 1), ('F4', 1), ('E4', 1), ('D4', 1), ('B3', 2), ('D4', 1), ('A3', 3)]
def hz(n): return 440 * 2 ** (({'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11}[n[0]] + ('#' in n) - 9 + (int(n[-1]) - 4) * 12) / 12)
L = B * 24; o = np.zeros(int(L * SR) + 3 * SR)
for i, (b, m, h) in enumerate(bars): [add(o, ring(1.6, [(hz(n) * k, .5 / k ** 1.4, 1.2 / k) for k in range(1, 5)], .5) * np.minimum(1, T(1.6) / .006), (i * 3 + d) * B, g) for n, d, g in ((b, 0, .55), (m, 1, .26), (h, 1, .22), (m, 2, .24), (h, 2, .20))]
at = 0
for n, d in tune:   # an accordion of sorts
    t = T(d * B * .97); f = hz(n) * (1 + .003 * np.sin(2 * np.pi * 5.2 * t)); ph = np.cumsum(f) / SR; v = sum(np.sin(2 * np.pi * ph * k) / k ** 1.3 for k in (1, 2, 3, 4, 5, 6)) + .7 * np.sin(2 * np.pi * ph * 1.006); add(o, v * np.minimum(1, t / .05) * np.minimum(1, (t[-1] - t) / .07) * .24, at * B); at += d
n = int(L * SR); o[:3 * SR] += o[n:n + 3 * SR]; o = o[:n]; o = np.tanh(env(o, L, 420, 2900) * 2.2) + hiss(L, 700, 4200) * .018; k = R.integers(0, n - 200, 60); o[k] += R.uniform(-.5, .5, 60); save('radio_song', o, .5, True)
# Birds
for v in range(2):
    o = np.zeros(int(1.7 * SR)); a = 0.
    for i in range(3): s = R.uniform(.26, .34); t = T(s); f = R.uniform(560, 640) * (1 - .16 * t / s); ph = np.cumsum(f * (1 + .02 * np.sin(2 * np.pi * 38 * t))) / SR; x = np.sin(2 * np.pi * ph) + .6 * np.sin(4 * np.pi * ph) + .5 * np.sin(6 * np.pi * ph) + .35 * np.sin(8 * np.pi * ph); add(o, np.tanh((x + hiss(s, 700, 3200) * .8) * (.6 + .4 * np.sign(np.sin(2 * np.pi * 74 * t)))) * bump(s, .6), a, 1 - i * .15); a += s + R.uniform(.16, .24)
    save(f'crow{v}', far(o, .8, 3200, .35), .5)
for v in range(2):
    o = np.zeros(int(1.6 * SR)); a = 0.
    for s, f in ((.18, 330), (.42, 395), (.22, 345), (.34, 372)): t = T(s); ph = np.cumsum(f * R.uniform(.97, 1.03) * (1 + .05 * np.sin(np.pi * t / s)) * (1 + .012 * np.sin(2 * np.pi * 24 * t))) / SR; add(o, (np.sin(2 * np.pi * ph) + .12 * np.sin(4 * np.pi * ph)) * (.75 + .25 * np.sin(2 * np.pi * 24 * t)) * bump(s, .8), a, 1); a += s + R.uniform(.02, .06)
    save(f'coo{v}', o, .35)
for v in range(2):
    o = np.zeros(int(1.5 * SR)); a = 0.
    for i in range(16): add(o, hiss(.075, 350, 4200) * bump(.075, 1.6), a, (1 - i / 18) * R.uniform(.7, 1)); a += .066 + i * .0013
    save(f'wings{v}', o, .5)
# Streets away
def bark(f): s = .17; t = T(s); ph = np.cumsum(f * (1 + .5 * np.exp(-((t - .05) / .035) ** 2))) / SR; return np.tanh((sum(np.sin(2 * np.pi * ph * k) / k ** .7 for k in range(1, 9)) + hiss(s, 500, 2600) * .7) * 1.2) * bump(s, .7)
for v in range(2):
    o = np.zeros(int(2.6 * SR)); a = 0.
    for i in range(3 + v): add(o, bark(R.uniform(300, 350)), a, R.uniform(.7, 1)); a += R.uniform(.32, .62)
    save(f'dog{v}', far(o, 1.4, 1300, .55), .4)
for v in range(2):   # fighting in some other district
    o = np.zeros(int(3. * SR)); a = 0.
    for i in range((5, 8)[v]): add(o, noise(.3, 50, 700, .03) + noise(.3, 700, 2500, .008) * .4, a, R.uniform(.6, 1)); a += R.uniform(.11, .15) if R.random() < .75 else R.uniform(.4, .7)
    save(f'faraway{v}', far(o, 2.4, 420, .7), .4)
for v in range(2):   # the network speaking kindly to another street: rhythm and vowels, no words
    s = 3.4; t = T(s); n_ = 17; at_ = np.linspace(0, s, n_ + 1); k = lambda a, b: np.interp(t, at_, R.uniform(a, b, n_ + 1)); ph = np.cumsum(k(188, 226)) / SR; src = sum(np.sin(2 * np.pi * ph * j) / j for j in range(1, 14)); o = np.zeros(len(t)); f1, f2 = k(330, 760), k(1000, 2200); bl = 2048
    for i in range(0, len(t) - bl, bl // 4): x = src[i:i + bl] * np.hanning(bl); q = np.fft.rfftfreq(bl, 1 / SR); o[i:i + bl] += np.fft.irfft(np.fft.rfft(x) * (np.exp(-((q - f1[i]) / 120) ** 2) + .5 * np.exp(-((q - f2[i]) / 170) ** 2)), bl)
    g = np.interp(t, np.linspace(0, s, 2 * n_ + 1), [.12, 1.] * n_ + [0]) * np.interp(t, [0, .1, 1.5, 1.62, 1.9, 2.0, s - .1, s], [0, 1, 1, 0, 0, 1, 1, 0]); o = np.concatenate([np.zeros(int(1.1 * SR)), o * g / np.abs(o).max()]); c = lambda f, d: np.sin(2 * np.pi * f * T(1.)) * np.exp(-T(1.) / .35) * np.minimum(1, T(1.) / .01); add(o, c(523.25, 0), .0, .6); add(o, c(783.99, 0), .3, .5); save(f'speaker{v}', far(o, 1.8, 1500, .6), .4)
# Small things nearby
for v in range(3):
    s = R.uniform(.7, 1.2); t = T(s); f = np.interp(t, np.linspace(0, s, 6), R.uniform(330, 760, 6)); ph = np.cumsum(f) / SR; x = np.sign(np.sin(2 * np.pi * ph)) * .5 + np.sin(6.3 * ph * 3.1); x = env(x * (R.random(len(t)) < np.interp(t, np.linspace(0, s, 7), R.uniform(.3, 1, 7))), s, 500, 3000); save(f'creak{v}', x * bump(s, 1.), .3)
for v in range(3):
    o = np.zeros(int(1.3 * SR)); a = 0.
    for i in range(int(R.integers(3, 6))): d = R.uniform(.05, .11); add(o, hiss(d, 180, 1700) * bump(d, 1.2), a, R.uniform(.4, 1)); a += d * R.uniform(.9, 2.2)
    save(f'flap{v}', o, .35)
for v in range(3): f = R.uniform(900, 1500); t = T(.4); save(f'drip{v}', np.sin(2 * np.pi * np.cumsum(f * (1 + .8 * np.minimum(t / .04, 1))) / SR) * np.exp(-t / .03) + far(noise(.05, 900, 4000, .004), .5, 3500, .9)[:len(t)] * .4, .3)
for v in range(2): o = hiss(.8, 2200, 7500) * slow(.8, 9, .0, 1., 2.2) * bump(.8, .8); save(f'paper{v}', o, .25, sr=44100)
# Footsteps on other ground. They are saved as loud as the ones on cobbles, because hearing a soldier must not depend on taste.
def rms(x): n = int(.12 * SR); return max(float(np.sqrt(np.mean(x[i:i + n] ** 2))) for i in range(0, max(1, len(x) - n), n // 4))
def like_step(name, x):
    with wave.open(f'{OUT}/step0.wav') as w: ref = np.frombuffer(w.readframes(w.getnframes()), '<i2') / 32768
    x = x * rms(ref) / rms(x); save(name, x, min(float(np.abs(x).max()), .9), sr=44100)
for v in range(4):
    room = lambda x: x + far(x, .4, 2600, 1.)[:len(x)] * .22 * np.abs(x).max()
    o = np.zeros(int(.4 * SR)); add(o, noise(.3, 80, 500, .022), 0, 1.); add(o, noise(.3, 1100, 6000, .007), .002, .6); add(o, hiss(.06, 1800, 6500) * bump(.06) / 5, .03, .16); like_step(f'tile{v}', room(o))
    o = np.zeros(int(.4 * SR)); add(o, noise(.3, 70, 420, .025), 0, .9); [add(o, noise(.05, 900 * R.uniform(.7, 1.6), 7500, R.uniform(.002, .008)), R.uniform(0, .13), R.uniform(.12, .5)) for i in range(14)]; like_step(f'grit{v}', o)
print('AMBIENCE')
