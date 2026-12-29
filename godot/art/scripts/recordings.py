"""Cuts the game's sounds out of public-domain (CC0) recordings. Run: blender -b --factory-startup -P recordings.py
Originals are downloaded once into dist/recordings (not committed). ffmpeg has to be installed. Sources and licences: art/LICENSES.csv.
sounds.py and ambience.py leave every sound listed in TABLE alone. Remove a line here and run them to get the generated sound back."""
import numpy as np, wave, os, re, subprocess, sys, urllib.request, urllib.parse
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.abspath(HERE + '/../..'); SR = 44100
OUT = os.environ.get('AUDIO_OUT', ROOT + '/game/content/audio'); CACHE = os.environ.get('RECORDINGS', ROOT + '/dist/recordings')
IA = 'https://archive.org/download/'; DC = IA + 'Designers-Choice-Collection-'; RED = IA + 'Red_Library_'; GOLD = IA + 'GOLD_TAPE_'; SSE = IA + 'SSE_Library_'
LIB = 'https://raw.githubusercontent.com/Robj1925/free-sfx-library/813cc8a0956de622a273504a2d173e1462894e3b/sounds/'; KEN = LIB + 'lavender-cc0-sounds/kenney_'; RUB = LIB + 'lavender-cc0-sounds/100-'
AR = 'https://raw.githubusercontent.com/buddingmonkey/FreeFirearmsSFXLibrary/beb2f4041f3d6740fa0aeaf0e71159bd65a78c1b/Master Tracks/AR-15/D_'
FAN = 'https://raw.githubusercontent.com/petroulacl/fps-asset-kit/a19b7458a593598211c95ec46ef4eb4b6d1f94d7/sfx/footsteps_flac/Fantozzi-'
NJ = '_Nicholas Judy_TDC.flac'; BLUE = '-Blue Snowball Microphone'; SAM = '-Samsung Galaxy Smartphone'
CLANG = DC + 'Metal/METAL/IMPACT/METLImpt' + BLUE + '_Metal, Clang'
TIN = DC + 'Metal/METAL/IMPACT/METLImpt' + BLUE + ', CU_Small, Tin, Drop' + NJ
HARD = RED + 'Footsteps_4/R27-45-Footsteps on Hard Surface.flac'; GRAVEL = RED + 'Footsteps_4/R17-11-Walking on Gravel.flac'
PADDED = RED + 'Fights/R17-40-Padded Punches.flac'; COO = RED + 'Animals_Birds/R01-28-Pigeon Coos.flac'; WINGS = RED + 'Animals_Birds/R21-40b-Bird Wings Flapping.flac'
CROW = DC + 'Birds/BIRDS/CROW/BIRDCrow' + SAM + ', CU and Distant_American, Cawing, Faint Cicada Hiss_The Designer\'s Choice_GNRL1.flac'
DOGS = SSE + 'ANIMALS/DOG/ANMLDog_Distant dogs barking; growling; whimpering_CS_USC.flac'
RIFLES = GOLD + '35_Gun_Shots/G35-01-Distant Rifle Shots.flac'; FLAG = DC + 'Cloth/CLOTH/FLAP/CLOTHFlp' + BLUE + ', CU_Flag, Large, Flapping' + NJ
STATION = RED + 'Voices_Men_1/R21-29-Train Station Announcements.flac'; NARRATOR = RED + 'Guns_Artillery/R12-40-Safety Narrator and Explosion.flac'
CREAK = GOLD + '27_Creaks/G27-09-Old Time Creaks.flac'; DROPS = LIB + 'redeclipse-ambience/water_drops.ogg'; RATTLE = RED + 'Foley_Props_2/R17-42-Paper Rattling.flac'

# name: length, then layers of (original, start, length, gain dB, and when it comes in). kind: hit, loop, talk. lo and hi cut the bottom and top off; slow .5 plays the original at half speed,
# which makes a small machine sound like a big one. How loud each one is stands in LOUD.
def S(sec, layers, **k): return dict(dict(sec=sec, layers=layers, kind='hit', lo=70, hi=20000, clean=True, sr=SR), **k)
TABLE = {
    # The rifle in the hands: an AR-15 recorded up close
    'dry': S(.2, [(AR + '16.wav', .365, .2, 0)]), 'selector': S(.15, [(AR + '20.wav', .355, .15, 0)]),
    'mag_out': S(.5, [(AR + '5.wav', 1.205, .5, 0)]), 'mag_in': S(.45, [(AR + '4.wav', 1.145, .45, 0)]), 'bolt': S(.4, [(AR + '13.wav', 1.195, .4, 0)]),
    # Cloth, straps and pouches
    'cloth': S(.45, [(KEN + 'rpgaudio/Audio/cloth4.ogg', .02, .4, 0)]), 'pouch': S(.62, [(KEN + 'rpgaudio/Audio/clothBelt.ogg', .04, .62, 0)]),
    'raise': S(.35, [(KEN + 'rpgaudio/Audio/dropLeather.ogg', .005, .35, 0)]),
    'bandage': S(1.2, [(DC + 'Cloth/CLOTH/RIP/CLOTHRip' + BLUE + ', CU_Baseball Mitt, Velcro, Slow' + NJ, 2.40, 1.05, 0)]),
    'breath': S(1.1, [(RED + 'Voices_Men_1/R15-33-Man Out of Breath.flac', 4.90, 1.1, 0)], lo=150),
    # Steps. All three grounds share one loudness, so that no floor gives a soldier away more than another
    **{f'step{i}': S(.32, [(FAN + f'Stone{n}.flac', 0, .32, 0)], loud='step', lo=60) for i, n in enumerate(('L1', 'R1', 'L2', 'R2'))},
    **{f'tile{i}': S(.36, [(HARD, t, .36, 0)], loud='step', lo=60) for i, t in enumerate((.69, 3.71, 7.28, 10.45))},
    **{f'grit{i}': S(.29, [(GRAVEL, t, .29, 0)], loud='step', lo=60) for i, t in enumerate((14.75, 22.03, 34.53, 36.74))},
    # What bullets do
    **{f'casing{i}': S(.6, [(TIN, t, .6, 0)], lo=900) for i, t in enumerate((4.37, 8.49, 14.75))},
    **{f'steel{i}': S(1.1, [(CLANG + n + NJ, t, 1.1, 0)], lo=90) for i, (n, t) in enumerate(((', Thin 01', .035), (', Thin 02', .065), (' 05', .035)))},
    **{f'impact{i}': S(.5, [(KEN + f'impactsounds/Audio/impactMining_00{m}.ogg', 0, .07, -9), (RUB + f'cc0-sfx-2/sfx100v2_stones_0{n}.ogg', t, .45, 0)]) for i, (m, n, t) in enumerate(((0, 2, .015), (1, 3, 0), (3, 1, .005)))},
    **{f'flesh{i}': S(.24, [(PADDED, t, .24, 0), (DC + 'Gore/GORE/BLOOD/GOREBlood_Water Bottle Spilling Hard, Bloody, Splash, Splat_Nicholas Judy_TDC.flac', u, .2, -15)]) for i, (t, u) in enumerate(((1.445, .07), (12.365, 2.10), (18.545, 4.12)))},
    'hurt': S(.4, [(RED + 'Fights/R15-03-Boxing Punches.flac', 1.68, .4, 0)], lo=40), 'fall': S(1.2, [(RED + 'Fights/R09-79-Fall on Gravel.flac', 1.41, 1.2, 0)], lo=40),
    'boom': S(3.3, [(SSE + 'EXPLOSIONS/REAL/EXPLReal_Grenade explodes_CHS_USC.flac', .03, 3.3, 0), (SSE + 'EXPLOSIONS/REAL/EXPLReal_Explosion; good_CS_USC.flac', .11, 2.8, -5)], lo=28, clean=False),
    # Machines
    'popup': S(.42, [(RUB + 'CC0-wood-metal-SFX/metal_slam_01.ogg', .025, .4, 0), (RUB + 'CC0-wood-metal-SFX/metal_spring_01.ogg', .025, .35, -9)]),
    'sparks': S(1., [(DC + 'Electricity/ELECTRICITY/ARC/ELECArc' + SAM + ', CU_Tesla Coil, Sparking, Bursts' + NJ, 23.95, 1., 0)]),
    'servo': S(.6, [(DC + 'Robots/ROBOTS/MOVEMENT/ROBTMvmt-CU_Robot Servo Motors' + NJ, 39.66, .36, 0)], lo=90, slow=.6),
    'barrier': S(2.4, [(RED + 'Doors/R18-37-Sliding Metal Door Closes.flac', .55, 2.4, 0), (RED + 'Doors/R09-01-Metal Door Slam.flac', .99, .7, -3, 1.6)], lo=35),
    'drone': S(3., [(DC + 'Aircraft/AIRCRAFT/RADIO CONTROLLED/AERORadio' + SAM + ', CU_Drone, Flying_The Designer\'s Choice_GNRL1.flac', 3., 13., 0)], kind='loop', lo=60, hi=7000, clean=False, slow=.55),
    # The network's voices. Real speech, cut into syllables and shuffled, so that nobody ever says a word
    **{f'radio{i}': S(s, [(NARRATOR, a, 3.9, 0)], kind='talk', lo=450, hi=2900) for i, (s, a) in enumerate(((.95, 2.52), (1.1, 2.52), (.85, 5.05), (1.2, 5.05), (1., 2.52), (1.15, 5.05)))},
    **{f'speaker{i}': S(6.3, [(STATION, a, s, 0)], kind='talk', lo=300, hi=1500, sr=22050) for i, (a, s) in enumerate(((3.6, 9.6), (20.16, 7.2)))},
    # The street and the shops. Always there, so they stay quiet and must not tick when they come round
    'bed_wind': S(16., [(GOLD + '55_56_Weather-Wind/G56-25-Low Wind.flac', 11., 31., 0)], kind='loop', sr=22050, lo=50, clean=False),
    'bed_city': S(20., [(RED + 'Ambience_2/R20-05-Distant Traffic in City.flac', 2., 98., 0)], kind='loop', sr=22050, lo=30, hi=200, clean=False),
    'bed_room': S(12., [(DC + 'Ambiences/AMBIENCES/ROOM TONE/AMBRoom' + SAM + ', CU_Tone, Faint Fan Running_The Designer\'s Choice_GNRL2.flac', 2., 72., 0)], kind='loop', sr=22050, lo=45, hi=170, clean=False),
    'hum_net': S(6., [(GOLD + '32_Electricity/G32-04-Electric Buzzing.flac', 8.8, 14.5, 0)], kind='loop', sr=22050, lo=60, clean=False),
    'hum_box': S(6., [(GOLD + '32_Electricity/G32-02-Electrical Buzzing.flac', 6., 90., 0)], kind='loop', sr=22050, lo=60, hi=1800, clean=False),
    'hum_lamp': S(6., [(DC + 'Electricity/ELECTRICITY/BUZZ & HUM/ELECBuzz' + SAM + ', CU_Ballast, Hum' + NJ, 1., 19., 0)], kind='loop', sr=22050, lo=60, clean=False),
    'clock': S(2., [(DC + 'Clocks/CLOCKS/TICK/CLOCKTick' + BLUE + ', MCU_Wall' + NJ, 7.6, 2.4, 0)], kind='loop', sr=22050, lo=120),
    'coo0': S(2.1, [(COO, .80, 2.1, 0)], sr=22050, lo=200), 'coo1': S(2., [(COO, 3.46, 2., 0)], sr=22050, lo=200),
    'wings0': S(1.5, [(WINGS, 8.70, 1.5, 0)], sr=22050, lo=150), 'wings1': S(1.5, [(WINGS, 12.94, 1.5, 0)], sr=22050, lo=150),
    'crow0': S(2.1, [(CROW, 0, 2.1, 0)], sr=22050, lo=700, hi=2800), 'crow1': S(1.8, [(CROW, 31.75, 1.8, 0)], sr=22050, lo=700, hi=2800),
    'dog0': S(4., [(DOGS, 1.35, 4., 0)], sr=22050, lo=150, hi=2200), 'dog1': S(4., [(DOGS, 59.35, 4., 0)], sr=22050, lo=150, hi=2200),
    'faraway0': S(5.4, [(RIFLES, 10.50, 1.9, 0), (RIFLES, 14.32, 1.7, -4, 1.7), (RIFLES, 19.91, 2., -2, 3.3)], sr=22050, lo=60, hi=700),
    'faraway1': S(5.4, [(SSE + 'EXPLOSIONS/REAL/EXPLReal_Medium distant explosions; cluster_CS_USC.flac', .05, 4.4, 0), (RIFLES, 7.0, 2., -5, 2.9)], sr=22050, lo=40, hi=700),
    **{f'creak{i}': S(s, [(CREAK, t, s, 0)], sr=22050, lo=120) for i, (t, s) in enumerate(((16.42, .7), (17.15, .8), (25.24, .9)))},
    **{f'flap{i}': S(1.3, [(FLAG, t, 1.3, 0)], sr=22050, lo=60) for i, t in enumerate((12.8, 32.8, 75.85))},
    **{f'drip{i}': S(.45, [(DROPS, t, .45, 0)], sr=22050, lo=200) for i, t in enumerate((.70, 2.88, 10.43))},
    **{f'paper{i}': S(.9, [(RATTLE, t, .9, 0)], lo=150) for i, t in enumerate((2.2, 5.2))},
}
# How loud each sound is in the mix (see loud()). Taken from the generated sounds these replaced, so the balance of the game did not move.
LOUD = {'dry': -24.1, 'selector': -25.2, 'mag_out': -20.1, 'mag_in': -15.4, 'bolt': -18.5, 'cloth': -26.9, 'pouch': -20.5, 'raise': -22.6, 'bandage': -21.9, 'breath': -30.8, 'step': -32.1, 'casing': -27.3, 'steel': -11.4, 'impact': -19.8, 'flesh': -21.8, 'hurt': -21.3, 'fall': -22.0, 'boom': -10.9, 'popup': -20.9, 'sparks': -27.0, 'servo': -20.6, 'barrier': -15.3, 'drone': -22.9, 'radio': -11.5, 'speaker': -17.9, 'bed_wind': -24.0, 'bed_city': -35.5, 'bed_room': -34.0, 'hum_net': -26.3, 'hum_box': -23.7, 'hum_lamp': -28.5, 'clock': -34.3, 'coo': -18.5, 'wings': -18.1, 'crow': -15.0, 'dog': -17.9, 'faraway': -26.8, 'creak': -17.5, 'flap': -21.0, 'drip': -17.9, 'paper': -22.1}

def fetch(url):
    p = CACHE + '/' + re.sub(r'[^A-Za-z0-9.,_-]+', '_', url.split('//')[1])
    if not os.path.exists(p):
        os.makedirs(CACHE, exist_ok=True); print('fetching', url)
        a = urllib.request.urlopen(urllib.parse.quote(url, safe=':/'), timeout=90).read(); open(p + '.part', 'wb').write(a); os.replace(p + '.part', p)
    r = subprocess.run(['ffmpeg', '-v', 'error', '-i', p, '-ac', '1', '-ar', str(SR), '-f', 'f32le', '-'], capture_output=True, check=True).stdout
    return np.frombuffer(r, '<f4').astype(float)
def curve(n, lo, hi):
    f = np.fft.rfftfreq(n, 1 / SR); return 1 / np.sqrt(1 + (lo / np.maximum(f, 1e-3)) ** 6) / np.sqrt(1 + (f / hi) ** 8)
def band(x, lo, hi):
    n = len(x) + 8192; return np.fft.irfft(np.fft.rfft(x, n) * curve(n, lo, hi), n)[:len(x)]
def loud(x, whole=False, win=.05):
    """Loudness roughly as the ear has it: A-weighted level of the loudest 50 ms (steps: 200 ms, as long as the ear adds up), or of a whole loop."""
    f2 = np.fft.rfftfreq(len(x) + 4096, 1 / SR) ** 2; a = 1.2589 * 12194 ** 2 * f2 ** 2 / ((f2 + 20.6 ** 2) * np.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2)) * (f2 + 12194 ** 2))
    p = np.fft.irfft(np.fft.rfft(x, len(x) + 4096) * a, len(x) + 4096)[:len(x)] ** 2
    if not whole: n = int(win * SR); c = np.cumsum(np.concatenate([[0], p, np.zeros(n)])); return 10 * np.log10((c[n:] - c[:-n]).max() / n + 1e-14)
    return 10 * np.log10(p.mean() + 1e-14)
def clean(x, whole):
    """Takes the tape's hiss out: learns it from the quietest moments of the whole recording and turns those tones down."""
    N, H = 1024, 256; w = np.hanning(N + 1)[:N]; cut = lambda y: np.fft.rfft(np.lib.stride_tricks.sliding_window_view(np.concatenate([np.zeros(N), y, np.zeros(N + H)]), N)[::H] * w)
    W = np.abs(cut(whole[:SR * 60])[4:-8]) ** 2; e = W.sum(1); q = W[(e <= np.percentile(e[e > 1e-9], 8)) & (e > 1e-9)] if (e > 1e-9).any() else W[:1]
    X = cut(x); P = np.abs(X) ** 2; P = (P + np.roll(P, 1, 0) + np.roll(P, -1, 0)) / 3; g = np.maximum(1 - 2.5 * q.mean(0) / np.maximum(P, 1e-12), .06) ** .5
    y = np.zeros(len(x) + 2 * N + H + N); n = np.zeros_like(y)
    for i, f in enumerate(np.fft.irfft(X * g, N)): y[i * H:i * H + N] += f * w; n[i * H:i * H + N] += w * w
    return (y / np.maximum(n, 1e-3))[N:N + len(x)]
def ends(x, a=.002, b=.08): x = x.copy(); n = int(a * SR); m = min(int(b * SR), len(x) // 3); x[:n] *= np.linspace(0, 1, n); x[-m:] *= np.cos(np.linspace(0, np.pi / 2, m)) ** 2; return x
def level(x, n): c = np.cumsum(np.concatenate([[0], x ** 2])); i = np.arange(0, len(x) - n, n); return 10 * np.log10((c[i + n] - c[i]) / n + 1e-12)
def loop(x, sec, fixed):
    """The steadiest stretch, with its end melted into its beginning where the two match best."""
    L = int(sec * SR); F = int(min(1.5, sec * .25, (len(x) / SR - sec) * .8) * SR); best = 0
    if not fixed:
        v = level(x, int(.25 * SR)); k = int((L + F * 1.2) / SR / .25); r = [(np.std(v[i:i + k]) + .3 * np.ptp(v[i:i + k]), i) for i in range(len(v) - k)]; best = min(r)[1] * int(.25 * SR)
    a = x[best:best + F]; o = min(int(.02 * SR), len(x) - best - L - F - 1); c = [float(a @ x[best + L + s:best + L + s + F]) for s in range(0, max(1, o), 2)]; s = 2 * int(np.argmax(c)); b = x[best + L + s:best + L + s + F]
    r = np.clip(float(a @ b) / (np.linalg.norm(a) * np.linalg.norm(b) + 1e-9), 0, 1); t = np.linspace(0, 1, F); g = 1 / np.sqrt(t ** 2 + (1 - t) ** 2 + 2 * r * t * (1 - t)); y = x[best:best + L + s].copy()
    y[:F] = (a * t + b * (1 - t)) * g; q = np.arange(L) * (len(y) / L); return np.interp(q, np.arange(len(y) + 1), np.append(y, y[0]))
def talk(x, sec, R):
    """Cuts speech at its quiet moments and deals the pieces out in another order."""
    n = int(.02 * SR); e = np.convolve(x ** 2, np.ones(n) / n, 'same'); cuts = [0]
    while cuts[-1] < len(x) - int(.40 * SR): i = cuts[-1] + int(.13 * SR); cuts.append(i + int(np.argmin(e[i:i + int(.22 * SR)])))
    p = [x[a:b] for a, b in zip(cuts, cuts[1:])]; m = np.median([loud(q) for q in p]); p = [q for q in p if loud(q) > m - 14]; o = np.zeros(0); last = -9; order = []
    while len(o) < sec * SR:
        if not order: order = list(R.permutation(len(p)))
        i = order.pop(); f = int(.006 * SR)
        if i == last + 1: continue
        last = i; q = ends(p[i], .006, .006); o = q if not len(o) else np.concatenate([o[:-f], o[-f:] + q[:f], q[f:]])
    return o[:int(sec * SR)]
def far(x, L=1.6, wet=.75):
    R = np.random.default_rng(4); n = int(L * SR); t = np.arange(n) / SR; ir = R.standard_normal(n) * np.exp(-t / (L / 5)) * np.minimum(1, t / .02); m = len(x) + n; y = np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir, m), m)[:len(x)]; return y / np.abs(y).max() * wet + x / np.abs(x).max() * (1 - wet)
def build(name, k):
    whole = k['kind'] == 'loop'; o = np.zeros(int(k['sec'] * SR)); R = np.random.default_rng(sum(map(ord, name)))
    for l in k['layers']:
        src = SOURCES[l[0]]; i = int(l[1] * SR); x = src[i:i + int(l[2] * SR)]
        if k['clean']: x = clean(x, src)
        if 'slow' in k: x = np.interp(np.arange(0, len(x) - 1, k['slow']), np.arange(len(x)), x)
        if whole: x = loop(band(x, k['lo'], k['hi']), k['sec'], l[2] < k['sec'] * 1.5)
        elif k['kind'] == 'talk': x = talk(band(x, 200, 6000), k['sec'], R)
        else: x = ends(x, .002, max(.08, .25 * len(x) / SR))
        x = x / np.abs(x).max() * 10 ** (l[3] / 20); at = int(l[4] * SR) if len(l) > 4 else 0; n = min(len(x), len(o) - at); o[at:at + n] += x[:n]
    if name.startswith('radio'):   # through a mask and a bad transmitter
        t = np.arange(len(o)) / SR; o = np.tanh(band(o / np.abs(o).max(), k['lo'], k['hi']) * 5) * (.72 + .28 * np.sign(np.sin(2 * np.pi * 62 * t))); h = band(R.standard_normal(len(o)), 900, 5000); h /= np.abs(h).max(); o = band(o, 400, 3600); o /= np.abs(o).max()
        o += h * .05; j = int(.045 * SR); o[:j] = h[:j] * .7; o[-2 * j:] = h[-2 * j:] * np.linspace(.8, 0, 2 * j)
    if name.startswith(('speaker', 'faraway')): o = far(o)
    if not whole: o = ends(band(o, k['lo'], k['hi']), .001 if k['kind'] == 'hit' else .02, .3 if k['sec'] > 2 else .08)
    want = LOUD[k.get('loud') or (name if name in LOUD else name[:-1])]; o *= 10 ** ((want - loud(o, whole, .2 if k.get('loud') else .05)) / 20); top = np.abs(o).max()
    if top > .97: o = np.where(np.abs(o) > .7, np.sign(o) * (.7 + .27 * np.tanh((np.abs(o) - .7) / .27)), o)
    if k['sr'] != SR: m = len(o) // 2 * 2; o = np.fft.irfft(np.fft.rfft(o[:m])[:m // 4 + 1], m // 2) / 2
    with wave.open(f'{OUT}/{name}.wav', 'wb') as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(k['sr']); w.writeframes((np.clip(o, -1, 1) * 32767).astype('<i2').tobytes())
    return f'{name} {want:.1f} dB' + (f' (peak {top:.2f}, rounded off)' if top > .97 else '')
if __name__ == '__main__' and 'recordings.py' in ' '.join(sys.argv):
    from concurrent.futures import ThreadPoolExecutor
    only = os.environ.get('ONLY', ''); T = {n: k for n, k in TABLE.items() if re.match(only, n)}
    need = sorted({l[0] for k in T.values() for l in k['layers']})
    with ThreadPoolExecutor(6) as ex: SOURCES = dict(zip(need, ex.map(fetch, need)))
    for n, k in T.items(): print(build(n, k))
    print('RECORDINGS', len(T))
