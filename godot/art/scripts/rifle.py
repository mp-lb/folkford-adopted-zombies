"""Builds the first-person rifle, with separate moving parts, and two gloved hands. Run: blender -b --factory-startup -P rifle.py [-- FOLDER for a quick look]
Bore along +Y at the origin, grip at the origin, metres. The game animates these positions (viewmodel.gd): keep the bore, sight line, magazine and hands where they are."""
import math, os, sys
from mathutils import Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import street as st, actor as ac
st.MATS += [m for m in ('gunmetal', 'polymer', 'cloth', 'lens') if m not in st.MATS]; st.TILE.update(gunmetal=.25, polymer=.25, cloth=.30, lens=1.)
OUT = ac.ROOT + '/game/content/rifle'; ac.fresh()
STEEL, POLY, BRASS, GLOVE, PALM, SLEEVE = (.315, .32, .325), (.29, .295, .275), (.80, .62, .30), (.40, .375, .32), (.255, .245, .225), (.36, .375, .295)
def B(c, lo, hi, mat, t, ch=.003, wear=1.): c.box(lo, hi, mat, t, ch)   # worn edges are painted on
def mirror(f):
    for s in (-1, 1): f(s)

c = st.Chunk('body')
# Receivers
B(c, (-.0165, -.055, -.012), (.0165, .165, .021), 'gunmetal', STEEL, .004); B(c, (-.0145, -.055, -.040), (.0145, .150, -.012), 'gunmetal', STEEL, .004)
B(c, (-.0185, .068, -.068), (.0185, .145, -.034), 'gunmetal', STEEL, .005)                       # magazine well
B(c, (-.0175, .0755, -.004), (.0182, .137, .0125), 'dark', (.03,) * 3, .001)                      # ejection port
B(c, (.0165, .060, -.006), (.0225, .074, .013), 'gunmetal', STEEL, .003)                          # case deflector
for y in (-.030, .010, .150): mirror(lambda s: c.tube([(s * .014, y, -.026), (s * .0165, y, -.026)], .0036, 'gunmetal', (.42, .43, .44), 10))
c.tube([(.0165, .040, .004), (.026, .036, .004)], [.0068, .0058], 'gunmetal', STEEL, 12)           # forward assist
B(c, (-.0205, .020, -.030), (-.0145, .046, -.021), 'gunmetal', (.36, .37, .38), .002)              # selector
B(c, (-.0205, .058, -.026), (-.0145, .070, -.006), 'gunmetal', (.36, .37, .38), .002)              # bolt release
# Top rail: receiver and handguard as one line of teeth
B(c, (-.0095, -.050, .020), (.0095, .470, .0265), 'gunmetal', STEEL, .001)
y = -.048
while y < .464: B(c, (-.0105, y, .0262), (.0105, y + .0056, .0305), 'gunmetal', STEEL, .0012, 2.0); y += .0100
# Handguard: octagonal tube with slots
def oct(y0, y1, r, mat, t, rr=None):
    p = lambda k, y, q: (q * math.cos(math.radians(22.5 + 45 * k)), y, q * math.sin(math.radians(22.5 + 45 * k)) - .001)
    for k in range(8):
        c.core = (0, (y0 + y1) / 2, 0); c.quad(p(k, y0, r), p(k + 1, y0, r), p(k + 1, y1, r), p(k, y1, r), mat, t); c.core = None
    q = rr or r - .004; ed = t
    for yy, s in ((y0, -1), (y1, 1)):
        for k in range(8):
            f = [p(k, yy, r), p(k + 1, yy, r), p(k + 1, yy, q), p(k, yy, q)]; c.quad(*(f if s < 0 else f[::-1]), mat, ed)
oct(.166, .472, .0262, 'gunmetal', (.285, .29, .29), .012)
for y in (.196, .246, .296, .346, .396, .436):
    for s in (-1, 1): B(c, (s * .0245 - .0008, y, -.0062), (s * .0245 + .0008, y + .030, .0042), 'dark', (.025,) * 3, .0004)
    B(c, (-.005, y, -.0258), (.005, y + .030, -.0244), 'dark', (.025,) * 3, .0004)
    for s in (-1, 1): c.at(s * .0176, y + .015, -.0186, 0, 0, s * 45); B(c, (-.0045, -.015, -.0008), (.0045, .015, .0008), 'dark', (.025,) * 3, .0004); c.at()
# Barrel, gas block, flash hider
c.tube([(0, .46, 0), (0, .545, 0)], .0088, 'gunmetal', (.30, .305, .31), 18); c.tube([(0, .545, 0), (0, .548, 0), (0, .556, 0), (0, .559, 0)], [.0088, .0112, .0112, .0098], 'gunmetal', STEEL, 18)
c.tube([(0, .559, 0), (0, .600, 0), (0, .604, 0)], [.0110, .0110, .0098], 'gunmetal', (.28, .285, .29), 18); c.tube([(0, .6035, 0), (0, .6045, 0)], .0062, 'dark', (.01,) * 3, 14)
for k in range(5): a = math.radians(20 + 35 * k); c.at(.0106 * math.cos(a), 0, .0106 * math.sin(a), 0, 0, 90 - math.degrees(a)); B(c, (-.0011, .566, -.0009), (.0011, .592, .0009), 'dark', (.02,) * 3, .0003); c.at()
# Grip, trigger guard, trigger
c.loft([((0, .004, -.036), .0148, .024, (0, .28, 1)), ((0, -.008, -.066), .0138, .0225, (0, .28, 1)), ((0, -.016, -.094), .0142, .0235, (0, .28, 1)), ((0, -.024, -.122), .0152, .0262, (0, .28, 1)), ((0, -.026, -.130), .0135, .024, (0, .28, 1))], 'polymer', POLY, 18, 2.6)
c.tube([(0, .070, -.040), (0, .066, -.062), (0, .050, -.068), (0, .030, -.066), (0, .017, -.056)], .0032, 'gunmetal', STEEL, 8)
c.tube([(0, .036, -.036), (0, .0385, -.046), (0, .043, -.055)], [.003, .0032, .0024], 'gunmetal', (.36, .37, .38), 8)
# Buffer tube and stock
c.tube([(0, -.050, -.002), (0, -.205, -.002)], .0145, 'gunmetal', STEEL, 18); c.tube([(0, -.052, -.002), (0, -.060, -.002)], .0185, 'gunmetal', STEEL, 18)
def stock():
    prof = [(-.128, .0165), (-.245, .0165), (-.252, .010), (-.262, -.105), (-.246, -.110), (-.236, -.070), (-.150, -.034), (-.128, -.026)]; w = .0165
    for s in (-1, 1): q = [(s * w, a, b) for a, b in prof]; c.core = (0, -.2, -.03); c.face(q, 'polymer', POLY); c.core = None
    for (a, b), (p, q) in zip(prof, prof[1:] + prof[:1]):
        c.core = (0, -.205, -.02); c.quad((-w, a, b), (w, a, b), (w, p, q), (-w, p, q), 'polymer', POLY); c.core = None
    B(c, (-.0185, -.272, -.108), (.0185, -.252, .013), 'dark', (.16,) * 3, .005, 1.2); mirror(lambda s: B(c, (s * .017 - .0012, -.232, -.040), (s * .017 + .0012, -.165, -.012), 'dark', (.05,) * 3, .001))
stock()
# Folded front sight and a sling loop
B(c, (-.010, .440, .030), (.010, .468, .038), 'gunmetal', STEEL, .002); c.tube([(-.026, .43, -.012), (-.036, .43, -.016), (-.036, .43, -.030), (-.026, .43, -.030)], .0018, 'gunmetal', STEEL, 6)
# Red dot: mount, hood, turrets. The optical axis is .066 above the bore
Z = .066; B(c, (-.0135, .066, .029), (.0135, .112, .0425), 'gunmetal', STEEL, .003); B(c, (.0125, .074, .030), (.0185, .092, .0385), 'gunmetal', STEEL, .002)
n = 28; R0, R1, L0, L1 = .0162, .0196, .058, .120
for k in range(n):
    a, b = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n; P = lambda q, r, y: (r * math.cos(q), y, Z + r * math.sin(q))
    ew = STEEL
    c.face([P(b, R1, L0), P(a, R1, L0), P(a, R1, L1), P(b, R1, L1)], 'gunmetal', STEEL, None, True); c.face([P(a, R0, L0), P(b, R0, L0), P(b, R0, L1), P(a, R0, L1)][::-1], 'dark', (.10,) * 3, None, True)
    c.quad(P(a, R0, L0), P(a, R1, L0), P(b, R1, L0), P(b, R0, L0), 'gunmetal', ew); c.quad(P(a, R1, L1), P(a, R0, L1), P(b, R0, L1), P(b, R1, L1), 'gunmetal', ew)
c.tube([(0, .088, Z + .018), (0, .088, Z + .026)], .0072, 'gunmetal', STEEL, 16); c.tube([(.018, .088, Z), (.027, .088, Z)], .0072, 'gunmetal', STEEL, 16); c.tube([(-.018, .084, Z), (-.030, .084, Z)], .0092, 'gunmetal', STEEL, 18)
l = st.Chunk('lens'); l.face([(.0163 * math.cos(2 * math.pi * k / 24), .112, Z + .0163 * math.sin(2 * math.pi * k / 24)) for k in range(24)], 'lens')
# Moving parts
b = st.Chunk('bolt'); B(b, (-.0125, .078, -.0035), (.01835, .136, .0120), 'gunmetal', (.50, .51, .52), .001); B(b, (-.0215, -.063, .013), (.0215, -.047, .0205), 'gunmetal', STEEL, .002); B(b, (-.0065, -.052, .0145), (.0065, .02, .0195), 'gunmetal', STEEL, .001)
m = st.Chunk('mag'); p0 = Vector((0, .1065, -.036)); ang = 0.; seg = []
for i in range(9): seg.append((p0.copy(), ang)); p0 += Vector((0, math.sin(ang), -math.cos(ang))) * .0205; ang += math.radians(3.1)
m.loft([((p.x, p.y, p.z), .0118, .0315, (0, -math.sin(a), math.cos(a))) for p, a in seg], 'polymer', (.27, .27, .25), 20, 5)
for i in (3, 4, 5, 6): p, a = seg[i]; m.loft([((p.x, p.y, p.z + d), w, w + .0197, (0, -math.sin(a), math.cos(a))) for d, w in ((.004, .0118), (.0025, .0131), (-.0025, .0131), (-.004, .0118))], 'polymer', (.31, .31, .285), 20, 5)
p, a = seg[-1]; m.loft([((p.x, p.y, p.z + .004), .0135, .0335, (0, -math.sin(a), math.cos(a))), ((p.x, p.y + .002, p.z - .010), .0138, .0340, (0, -math.sin(a), math.cos(a)))], 'polymer', (.31, .31, .285), 20, 5)
m.tube([(0, .078, -.0335), (0, .118, -.0335), (0, .132, -.0330)], [.0047, .0047, .0024], 'gunmetal', BRASS, 10)
k = st.Chunk('casing'); k.tube([(0, -.0225, 0), (0, -.021, 0), (0, -.0195, 0), (0, .012, 0), (0, .017, 0), (0, .0225, 0)], [.0048, .0040, .0048, .0046, .0031, .0031], 'gunmetal', BRASS, 10)

# Hands: palm, wrapped fingers, thumb, cuff and sleeve
def finger(h, pts, r, t=GLOVE):
    P = [Vector(p) for p in pts]; out = []; rr = []
    for i in range((len(P) - 1) * 4 + 1):   # Catmull-Rom through the joints
        s, u = min(i // 4, len(P) - 2), 0; u = i / 4 - s; a, b_, c_, d = P[max(s - 1, 0)], P[s], P[s + 1], P[min(s + 2, len(P) - 1)]
        out.append(.5 * ((2 * b_) + (c_ - a) * u + (2 * a - 5 * b_ + 4 * c_ - d) * u * u + (3 * b_ - a - 3 * c_ + d) * u ** 3)); f = i / ((len(P) - 1) * 4); rr.append(r * (1.06 - .20 * f + .05 * math.cos(f * 6.28 * (len(P) - 1))))
    e = (out[-1] - out[-2]).normalized(); out += [out[-1] + e * r * .5, out[-1] + e * r * .8]; rr += [r * .62, r * .2]; h.tube(out, rr, 'cloth', t, 12)
def sleeve(h, wrist, elbow):
    w, e = Vector(wrist), Vector(elbow); d = (e - w).normalized(); P = lambda t: tuple(w + d * t)
    h.loft([(P(-.012), .026, .031, d), (P(.01), .028, .032, d), (P(.035), .031, .034, d), (P(.042), .029, .032, d)], 'cloth', GLOVE, 18, 2.3)
    L = (e - w).length; h.loft([(P(.034), .031, .033, d), (P(.040), .036, .038, d), (P(.062), .037, .039, d), (P(.085), .0395, .0405, d), (P(.12), .040, .043, d), (P(.17), .046, .047, d), (P(.24), .049, .052, d), (P(L), .057, .058, d)], 'cloth', SLEEVE, 20, 2.15)
r = st.Chunk('hand_r')
r.loft([((.004, -.040, -.036), .012, .010, (0, .45, 1)), ((.006, -.034, -.050), .021, .019, (0, .35, 1)), ((.010, -.036, -.075), .023, .024, (0, .3, 1)), ((.010, -.042, -.100), .021, .025, (0, .3, 1)), ((.008, -.050, -.118), .015, .018, (0, .3, 1))], 'cloth', PALM, 18, 2.3)
finger(r, [(.022, -.024, -.046), (.0265, .008, -.041), (.0215, .034, -.043), (.010, .0445, -.0465)], .0088)                          # trigger finger
for i, (z, y) in enumerate(((-.070, .0), (-.089, -.005), (-.107, -.011))): finger(r, [(.026, -.030 + y, z + .004), (.0275, .004 + y, z), (.012, .0265 + y, z - .002), (-.010, .023 + y, z - .002), (-.0215, .004 + y, z)], .0093 - i * .0005)
finger(r, [(-.002, -.046, -.046), (-.019, -.024, -.038), (-.0235, .004, -.040), (-.020, .026, -.047)], .0098)
sleeve(r, (.018, -.072, -.098), (.13, -.36, -.27))
h = st.Chunk('hand_l')
h.loft([((-.010, .262, -.052), .020, .012, (0, 1, .1)), ((-.010, .285, -.047), .032, .0165, (0, 1, .1)), ((-.008, .325, -.045), .036, .0165, (0, 1, .05)), ((-.004, .356, -.044), .033, .014, (0, 1, 0)), ((-.002, .366, -.043), .025, .009, (0, 1, 0))], 'cloth', PALM, 20, 2.5)
for i, y in enumerate((.360, .340, .320, .301)): finger(h, [(.016, y - .004, -.045), (.034, y, -.030), (.0375, y + .003, -.008), (.029, y + .005, .012)], .0095 - i * .0004)
finger(h, [(-.030, .290, -.044), (-.040, .312, -.026), (-.0385, .338, -.006), (-.030, .358, .010)], .0102)
sleeve(h, (-.016, .240, -.060), (-.20, -.02, -.25))
# What its owner added: cloth tape on the stock and the magazine, a sling end, stitched pads on the gloves
TAPE = (.43, .40, .33)
for y in (-.150, -.166, -.181): c.at(0, y, -.004 - (abs(y) - .15) * .25); c.loft([((0, .0085, 0), .0178, .026 + (abs(y) - .15) * .35, (0, 1, 0)), ((0, -.0085, 0), .0180, .028 + (abs(y) - .15) * .35, (0, 1, 0))], 'cloth', TAPE, 16, 4.); c.at()
c.loft([((-.036, .428, -.020), .0040, .010, (0, -.35, -1)), ((-.039, .400, -.055), .0035, .011, (0, -.5, -1)), ((-.040, .360, -.082), .0035, .011, (0, -1, -.4)), ((-.038, .300, -.094), .0030, .011, (0, -1, 0))], 'cloth', (.24, .245, .20), 8, 4.)
for i in (1, 2): p, a = seg[i]; m.loft([((p.x, p.y, p.z + d), .0127, .0328, (0, -math.sin(a), math.cos(a))) for d in (.0092, -.0092)], 'cloth', TAPE, 20, 5)
for q, P in ((h, ((.0352, .357, -.014), (.0362, .337, -.013), (.0368, .317, -.012), (.0368, .299, -.011))), (r, ((.0305, .010, -.070), (.0300, .004, -.089), (.0290, -.003, -.107)))):
    for x, y, z in P: q.at(x + .0045, y, z); q.box((-.0035, -.0072, -.0088), (.0038, .0072, .0088), 'dark', (.20, .195, .185), .0022); q.at()
def strap(q, wrist, elbow, t, w):
    a, b_ = Vector(wrist), Vector(elbow); d = (b_ - a).normalized(); q.loft([(tuple(a + d * (t + k)), rx, ry, d) for k, rx, ry in ((0, .0325, .0355), (.001, .0345, .0375), (w, .0350, .0380), (w + .001, .0330, .0360))], 'dark', (.19, .185, .175), 18, 2.3)
strap(r, (.018, -.072, -.098), (.13, -.36, -.27), .010, .016); strap(h, (-.016, .240, -.060), (-.20, -.02, -.25), .010, .016)
def paint(s, kind, col, rough, height):
    """Machining on the steel, stitching and weave on cloth, texture on the grip."""
    if kind == 'cloth':
        wave = lambda v, n: s.m('SINE', s.mul(v, 6.2832 * n)); weave = s.mul(wave(s.add(s.x, s.mul(s.z, .6)), 640), wave(s.add(s.y, s.mul(s.z, -.6)), 640)); return s.scale(col, s.add(1., s.mul(weave, .10))), rough, s.add(height, s.mul(weave, .00022))
    if kind == 'polymer': stip = s.ss(.48, .62, s.noise(.0060, 1)); return col, s.add(rough, s.mul(stip, .10)), s.add(height, s.mul(stip, .00016))
    return col, rough, height
glass = st.CHUNKS.pop('lens'); obs = [ac.mesh(q, n) for n, q in st.CHUNKS.items()]; print('RIFLE TRIS', ac.tris(obs), sum(ac.tris(obs).values()))
ac.bake(obs, OUT, 2048, apart=True, lossy='an', half='o', round_=.0011, ao=.045, grain=.30, extra=paint)
if '--' in sys.argv: ac.show([o for o in obs if o.name != 'casing'], OUT, [((-.62, -.05, .22), (0, .14, -.03), 38), ((-.10, -.30, .12), (0, .3, -.02), 24), ((.55, .05, .16), (0, .14, -.03), 38)], sys.argv[-1] + '/rifle', (1400, 800))
ac.one_material(obs, 'rifle'); lens = ac.mesh(glass, 'lens'); ac.export(OUT + '/rifle.glb', export_animations=False)
