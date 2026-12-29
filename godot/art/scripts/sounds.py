"""Synthesises every sound effect. Run: blender -b --factory-startup -P sounds.py"""
import numpy as np, wave, os
OUT = os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + '/../../game/content/audio'); SR = 44100; R = np.random.default_rng(5)
T = lambda s: np.arange(int(s * SR)) / SR
def band(x, lo=0, hi=22050, soft=.3):
    f = np.fft.rfftfreq(len(x), 1 / SR); g = 1 / (1 + (f / max(hi, 1)) ** (2 / soft)); g *= 1 / (1 + (max(lo, 1e-3) / np.maximum(f, 1e-3)) ** (2 / soft)); return np.fft.irfft(np.fft.rfft(x) * g, len(x))
def noise(s, lo, hi, dec, att=.0003): t = T(s); x = band(R.standard_normal(len(t)), lo, hi); return x / np.abs(x).max() * np.exp(-t / dec) * np.minimum(1, t / att)
def ring(s, fs, dec): t = T(s); return sum(a * np.sin(2 * np.pi * f * t + R.random() * 6) * np.exp(-t / (dec * d)) for f, a, d in fs)
def add(o, x, at=0., g=1.): i = int(at * SR); n = min(len(x), len(o) - i); o[i:i + n] += x[:n] * g
def conv(x, ir): n = len(x) + len(ir); return np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)[:len(x)]
import sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from recordings import TABLE as RECORDED   # these are real recordings now
def save(name, x, peak=.9, fade=.02):
    if name in RECORDED: return
    n = int(fade * SR); x = x.copy(); x[-n:] *= np.linspace(1, 0, n); x = x / np.abs(x).max() * peak
    with wave.open(f'{OUT}/{name}.wav', 'wb') as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x * 32767).astype('<i2').tobytes())
def outdoor(L=1.5):   # walls on both sides: slaps, then a tail that loses its highs
    t = T(L); ir = np.zeros(len(t))
    for d, g in ((.045, .5), (.083, .42), (.131, .32), (.197, .26), (.290, .18), (.41, .12)): i = int(d * SR * R.uniform(.96, 1.04)); ir[i:i + 90] += R.standard_normal(90) * g * .22
    for lo, hi, dec, g in ((90, 500, .42, .020), (500, 2200, .26, .012), (2200, 7000, .11, .008)): x = band(R.standard_normal(len(t)), lo, hi); ir += x / x.std() * np.exp(-t / dec) * np.minimum(1, t / .05) * g
    return ir
# The rifle: a hard, dry crack with a short punch under it. Long or loud bass turns it into a cannon.
R = np.random.default_rng(11)   # numbers of its own, so that changing the shot changes no other sound
def street():   # the shot between walls: quick slaps, then a thin hiss without rumble
    L = .9; t = T(L); ir = np.zeros(len(t))
    for d, g in ((.031, .5), (.058, .40), (.094, .30), (.150, .20), (.235, .12)): i = int(d * SR * R.uniform(.96, 1.04)); ir[i:i + 60] += R.standard_normal(60) * g * .22
    for lo, hi, dec, g in ((300, 1000, .13, .008), (1000, 3500, .17, .012), (3500, 9000, .09, .009)): x = band(R.standard_normal(len(t)), lo, hi); ir += x / x.std() * np.exp(-t / dec) * np.minimum(1, t / .03) * g
    return ir
for v in range(4):
    o = np.zeros(int(1.1 * SR)); p = R.uniform(.96, 1.05); add(o, noise(.05, 2500, 16000, .0035, .00005), 0, 1.7); add(o, noise(.2, 800, 6000 * p, .013), .0003, 1.4); add(o, noise(.2, 220, 1300 * p, .018), .0008, 1.15)
    t = T(.12); add(o, np.sin(2 * np.pi * np.cumsum((105 + 120 * np.exp(-t / .008)) * p) / SR) * np.exp(-t / .014), .0005, .55)
    o = np.tanh(o * 1.9) * .85; add(o, ring(.12, [(2140, .5, 1), (3370, .4, .7), (5210, .3, .5)], .014) + noise(.12, 1800, 9000, .007) * .6, .034, .10); save(f'shot{v}', np.tanh(band(o + conv(o, street()) * .75, 95) * 1.1), .95, .25)
R = np.random.default_rng(5); R.bit_generator.state = R.bit_generator.state | {'state': {'state': 288415815017226837424782479200639085413, 'inc': 233193750087604940414945475171846202189}}   # where the numbers stood before the shot had its own
def click(fs, dec, n=.4, lo=1200, hi=9000, s=.16): return ring(s, fs, dec) + noise(s, lo, hi, .006) * n * 3
M1, M2, M3 = [(1830, .6, 1), (2960, .5, .8), (4410, .4, .6), (6900, .2, .4)], [(940, .7, 1), (1720, .5, .8), (3150, .4, .6)], [(2650, .6, 1), (4180, .5, .7), (7300, .3, .5)]
def seq(L, parts): o = np.zeros(int(L * SR)); [add(o, x, a, g) for a, x, g in parts]; return o
scrape = lambda s, lo, hi: band(R.standard_normal(int(s * SR)), lo, hi) * np.sin(np.linspace(0, np.pi, int(s * SR))) ** 2
save('dry', seq(.2, [(0, click(M3, .008), 1)]), .5); save('selector', seq(.15, [(0, click(M3, .006), .8), (.012, click(M1, .006), .5)]), .35)
save('mag_out', seq(.45, [(0, click(M3, .009), .7), (.03, scrape(.22, 700, 4200), .35), (.06, click(M2, .014, .8), .5)]), .55)
save('mag_in', seq(.45, [(0, scrape(.10, 700, 4500), .35), (.095, click(M2, .024, 1., 300, 6000, .25), 1.), (.108, click(M1, .014), .7)]), .8)
save('bolt', seq(.4, [(0, click(M3, .008), .5), (.045, click(M1, .022, 1., 500, 9000, .25), 1.), (.050, noise(.2, 120, 900, .022), 1.4)]), .85)
save('cloth', seq(.4, [(0, scrape(.34, 500, 5200), 1)]), .16); save('pouch', seq(.4, [(0, scrape(.2, 400, 4000), .6), (.16, noise(.15, 150, 1400, .02), .9)]), .3); save('raise', seq(.3, [(0, scrape(.2, 500, 4500), .7), (.07, click(M2, .008), .16)]), .22)
for v in range(4): o = np.zeros(int(.3 * SR)); add(o, noise(.25, 60, 420, .028), 0, 1.3); add(o, noise(.25, 900, 6500, .016), .004, .5); add(o, scrape(.09, 1500, 7000), .02, .16); save(f'step{v}', o, .42)
for v in range(3): f = R.uniform(.93, 1.08); save(f'steel{v}', seq(1.1, [(0, noise(.1, 1500, 12000, .004), 1.2), (0, ring(1.1, [(1240 * f, .8, 1), (2075 * f, .6, .8), (3310 * f, .5, .55), (4890 * f, .35, .35), (710 * f, .4, .6)], .26), .8)]), .75, .2)
for v in range(3): save(f'impact{v}', seq(.4, [(0, noise(.3, 200, 2600, .022), 1.2), (.002, noise(.3, 2500, 11000, .010), .8), (.03, scrape(.25, 1500, 8000), .12)]), .55)
for v in range(3):
    f = R.uniform(.9, 1.12); o = np.zeros(int(.6 * SR)); a, g, d = 0., 1., .13
    while a < .45: add(o, ring(.12, [(4300 * f, .6, 1), (6850 * f, .5, .8), (9400 * f, .3, .6)], .020), a, g); a += d; d *= .62; g *= .5; a += .001; 
    save(f'casing{v}', o, .22)
save('popup', seq(.4, [(0, scrape(.12, 400, 3000), .4), (.10, click(M2, .03, 1., 200, 4000, .28), 1)]), .5)
t = T(.5); beep = np.sin(2 * np.pi * 1760 * t) * (1 + .4 * np.sin(2 * np.pi * 3520 * t)) * np.minimum(1, t / .003) * np.minimum(1, (.45 - np.minimum(t, .45)) / .02); save('beep', beep, .4)
save('breath', band(R.standard_normal(int(1.1 * SR)), 500, 2600) * np.sin(np.linspace(0, np.pi, int(1.1 * SR))) ** 1.6, .10); print('SOUNDS', len(os.listdir(OUT)))
# Combat: near misses, hits, a scrambled radio and the drone
for v in range(3): f = R.uniform(.9, 1.15); save(f'crack{v}', seq(.25, [(0, noise(.2, 2200, 16000, .0035, .00005), 1.4), (.0004, noise(.2, 700 * f, 5000, .008), .7), (.004, scrape(.12, 1200, 6000), .10)]), .7)
for v in range(3): save(f'flesh{v}', seq(.3, [(0, noise(.25, 90, 700, .022), 1.3), (.001, noise(.2, 900, 4200, .010), .6), (.02, scrape(.12, 500, 3500), .12)]), .6)
save('hurt', seq(.5, [(0, noise(.4, 40, 260, .06), 1.5), (0, noise(.2, 400, 2500, .014), .6)]), .8); save('fall', seq(.8, [(0, scrape(.25, 300, 3000), .25), (.16, noise(.5, 45, 380, .05), 1.4), (.30, noise(.4, 60, 700, .03), .7), (.33, click(M2, .012), .3)]), .6)
for v in range(6):   # masked voices: speech rhythm and vowels, no words
    L = R.uniform(.55, 1.0); t = T(L); n_ = int(L / .13); at = np.linspace(0, L, n_ + 1); k = lambda a, b: np.interp(t, at, R.uniform(a, b, n_ + 1))
    ph = np.cumsum(k(95, 150)) / SR; src = 2 * (ph % 1) - 1 + R.standard_normal(len(t)) * .12; o = np.zeros(len(t)); f1, f2 = k(320, 820), k(900, 2300); blk = 1024
    for i in range(0, len(t) - blk, blk // 2):
        x = src[i:i + blk] * np.hanning(blk); q = np.fft.rfftfreq(blk, 1 / SR); g = np.exp(-((q - f1[i]) / 130) ** 2) + .7 * np.exp(-((q - f2[i]) / 190) ** 2) + .2 * np.exp(-((q - 2700) / 300) ** 2); o[i:i + blk] += np.fft.irfft(np.fft.rfft(x) * g, blk)
    o *= np.clip(np.interp(t, np.linspace(0, L, n_ * 2 + 1), np.tile([.15, 1.], n_ + 1)[:n_ * 2 + 1]), 0, 1); o = np.tanh(band(o / np.abs(o).max(), 420, 2900) * 5) * .8; w = np.zeros(int((L + .22) * SR)); add(w, noise(.05, 900, 5000, .02) * .5); add(w, o, .05); add(w, band(R.standard_normal(int(L * SR)), 700, 3500) * .05, .05); add(w, noise(.12, 700, 5000, .035) * .55, L + .07); save(f'radio{v}', w, .5)
t = T(1.); hum = sum(a * np.sin(2 * np.pi * f * t + p) for f, a, p in ((92, .6, 0), (97, .5, 1), (184, .8, 2), (193, .7, .5), (368, .5, 1.3), (386, .45, .2), (737, .25, 2), (771, .22, .7), (1474, .08, 1))) * (1 + .15 * np.sin(2 * np.pi * 9 * t)); n0 = np.fft.rfft(R.standard_normal(SR)); q = np.fft.rfftfreq(SR, 1 / SR); air = np.fft.irfft(n0 * np.exp(-((q - 2400) / 1500) ** 2), SR); hum += air / air.std() * .16; save('drone', hum, .6, 1 / SR)
t = T(.12); save('lock', np.sin(2 * np.pi * 2350 * t) * np.minimum(1, t / .002) * np.minimum(1, (.12 - t) / .02), .35); save('marked', np.concatenate([np.sin(2 * np.pi * f * T(.09)) * np.minimum(1, (.09 - T(.09)) / .01) for f in (2350, 1760, 2350, 1760)]), .45)
save('bandage', seq(1.2, [(0, scrape(.5, 600, 5000), .7), (.45, scrape(.45, 900, 7000), .9), (.95, click(M2, .01), .2)]), .25)
# Mission: the network's chime, charges, cutting, the sentry and a quieter rifle
def tone(L, parts, dec): t = T(L); return sum(a * np.sin(2 * np.pi * f * t) for f, a in parts) * np.exp(-t / dec) * np.minimum(1, t / .006)
save('chime', seq(1.6, [(0, tone(1.5, ((523.25, .8), (1046.5, .25), (1569.8, .08)), .5), .8), (.22, tone(1.3, ((659.26, .8), (1318.5, .22)), .5), .8), (.44, tone(1.1, ((987.77, .7), (1975.5, .15)), .6), .8)]), .38, .2)
save('boom', np.tanh(conv(seq(3., [(0, noise(1.2, 25, 160, .30), 2.4), (0, noise(1.2, 100, 900, .16), 1.5), (.0, noise(.6, 1200, 9000, .05), .8), (.15, noise(2., 200, 2500, .5), .25)]), outdoor()) * .5 + seq(3., [(0, noise(1.2, 25, 160, .30), 2.4), (0, noise(1.2, 100, 900, .16), 1.5), (.2, scrape(1.8, 300, 3500), .10)])), .95, .4)
z = np.zeros(int(1. * SR)); k = 0.
while k < .9: add(z, noise(.05, 1800, 12000, R.uniform(.003, .012)), k, R.uniform(.3, 1)); k += R.uniform(.012, .07)
save('sparks', z + band(R.standard_normal(SR), 90, 130) * .25 + np.sin(2 * np.pi * 100 * T(1.)) * .15, .4, .05); save('done', tone(.5, ((880, .7), (1760, .2)), .12), .4)
for v in range(2): save(f'hush{v}', seq(.5, [(0, noise(.3, 250, 2600, .018), 1.), (0, noise(.3, 60, 420, .03), .9), (.034, click(M1, .010), .35), (.02, scrape(.2, 2000, 8000), .08)]), .55)
save('servo', seq(.6, [(0, (2 * ((T(.55) * np.interp(T(.55), [0, .1, .45, .55], [180, 420, 420, 200])) % 1) - 1) * np.sin(np.linspace(0, np.pi, len(T(.55)))) * .5, .5), (.0, scrape(.5, 1500, 6000), .2)]), .3); save('barrier', seq(1.4, [(0, scrape(.9, 60, 900), 1.), (.85, noise(.5, 40, 500, .07), 1.6), (.86, click(M2, .05, 1., 200, 3000, .4), .5)]), .8)
# Market stalls: a bullet through a board, and the whole thing coming down. Numbers of their own again
R = np.random.default_rng(23)
def board(f, s=.3, dec=.022): return ring(s, [(f, .8, 1), (f * 2.3, .5, .6), (f * 4.1, .3, .35)], dec) + noise(s, 300, 3500, dec * .6) * .8
for v in range(3): f = R.uniform(250, 380); save(f'wood{v}', seq(.4, [(0, noise(.1, 900, 9000, .005), 1.2), (.001, board(f), 1.), (.018, noise(.15, 1500, 8000, .012), .4), (.05, scrape(.2, 1500, 7000), .08)]), .6)
save('crash', seq(1.8, [(0, noise(.2, 500, 7000, .025), 1.1), (0, scrape(.7, 300, 3000), .3)] + [(.05 + 1.25 * R.random() ** 1.7, board(R.uniform(130, 420), .35, R.uniform(.02, .04)), R.uniform(.3, 1.)) for _ in range(26)] + [(.35, noise(.5, 60, 500, .06), 1.2), (.3, scrape(1.2, 800, 5000), .12)]), .85, .3)
