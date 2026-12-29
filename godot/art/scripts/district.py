"""Builds the district's art kit: models that match the mission's collision boxes, with close-range shadow (AO) baked in.
Run: blender -b --factory-startup -P district.py -- [preview|bake]
Each model stands at the origin with the ground at Z = 0. Blender (x, y, z) becomes Godot (x, z, -y), so -Y is Godot's +Z.
The game lights the kit itself, because the district is rearranged every time."""
import bpy, numpy as np, math, os, sys
from mathutils import Vector, Matrix
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import street as st, sandbags
from street import Chunk, WHITE
MODE = sys.argv[sys.argv.index('--') + 1] if '--' in sys.argv else 'preview'
ONLY = sys.argv[-1] if sys.argv[-1].startswith('ao_') else ''   # bake one sheet again: -- bake ao_kit
OUT = os.path.abspath(st.HERE + '/../../game/content/district'); BUILD = st.BUILD
R = st.R = np.random.default_rng(21); W = (.86, .88, .90)
full_window = st.window
def window(c, x0, x1, z0, z1, style, trim, frame):
    """Windows from the third storey up are never seen close, so they are built from far fewer faces."""
    if z0 < 7.2: return full_window(c, x0, x1, z0, z1, style, trim, frame)
    d = .2; q = c.quad
    q((x0, 0, z0), (x0, 0, z1), (x0, d, z1), (x0, d, z0), 'plaster', trim); q((x1, 0, z1), (x1, 0, z0), (x1, d, z0), (x1, d, z1), 'plaster', trim); q((x0, 0, z1), (x1, 0, z1), (x1, d, z1), (x0, d, z1), 'plaster', trim)
    q((x0, d, z0), (x1, d, z0), (x1, d, z1), (x0, d, z1), 'glass', WHITE if R.random() < .75 else (.73, .67, .57)); m = (x0 + x1) / 2; t = z0 + (z1 - z0) * .68
    for a, b, u, v in ((x0, x0 + .055, z0, z1), (x1 - .055, x1, z0, z1), (m - .04, m + .04, z0, z1), (x0, x1, t - .03, t + .03), (x0, x1, z1 - .055, z1)): q((a, d - .02, u), (b, d - .02, u), (b, d - .02, v), (a, d - .02, v), 'wood', frame)
    c.box((x0 - .14, -.13, z0 - .11), (x1 + .14, .06, z0), 'concrete', (.95, .93, .9), skip='Y')
    if style: [q((a, -.03, u), (b, -.03, u), (b, -.03, v), (a, -.03, v), 'plaster', trim) for a, b, u, v in ((x0 - .16, x0, z0, z1 + .2), (x1, x1 + .16, z0, z1 + .2), (x0, x1, z1, z1 + .2))]
    if R.random() < .12: st.ac(c, m + .1, z0 - .62)
st.window = window
def shallow(c, k=.5): c.M = c.M @ Matrix.Diagonal((1, k, 1, 1))   # flatter facades keep the wall close to its collision box

# ---------------------------------------------------------------- buildings
L = 12.2
def strip(name, floors, **k):
    """A 12.2 m stretch of terrace for the edge of the map. Front at Y = 0, body behind it."""
    c = Chunk(name); c.at(); H = st.facade(c, L, floors, **k); D = 5
    c.box((.05, .45, .02), (L - .05, .5, H - .1), 'dark', (.25,) * 3, skip='zZxXY')
    c.quad((0, 0, H), (L, 0, H), (L, D, H), (0, D, H), 'concrete', (.6,) * 3)
    c.quad((0, D, 0), (0, 0, 0), (0, 0, H + .4), (0, D, H + .4), 'brick', (.85,) * 3); c.quad((L, 0, 0), (L, D, 0), (L, D, H + .4), (L, 0, H + .4), 'brick', (.85,) * 3)
    for x in (.35, L - .95): c.box((x, 2.0, H), (x + .6, 3.2, H + 1.5), 'brick', WHITE, .03); c.box((x - .06, 1.94, H + 1.5), (x + .66, 3.26, H + 1.6), 'concrete', WHITE, .02)
    print('height', name, round(H, 2)); return c
def terraces():
    strip('tall0', 5, wall='brick', tint=WHITE, trim=(.80, .76, .68), style=1, bay=3.05, ground='wsdw', shop_tint=(.34, .22, .17), sign=1, fh=3.3)
    strip('tall1', 4, wall='plaster', tint=(.86, .70, .46), trim=(.90, .86, .76), style=2, bay=3.05, ground='swds', balc=.1, sign=0)
    strip('tall2', 4, wall='plaster', tint=(.60, .68, .62), trim=(.84, .83, .77), style=1, bay=2.44, ground='wdwws', balc=.3, shop_tint=(.25, .32, .40), sign=2)
    strip('low0', 3, wall='plaster', tint=(.78, .66, .58), trim=(.86, .82, .74), style=1, bay=3.05, ground='wwdw', sign=0)
    strip('low1', 3, wall='brick', tint=WHITE, trim=(.72, .70, .64), style=2, bay=2.44, ground='wswdw', shop_tint=(.38, .33, .22), sign=3, fh=3.3)
U, D = 34 / 3, 11.   # one building of a row: along the street, and from main street to the back street
def row(name, floors, front, back, end, sign_=0, lo=0., ad=0, **k):
    """A building in a row. Main street is on its +X side, the back street on -X. lo cuts away the ground floor for a walk-in shop.
    NAME_end closes the last building of a row; NAME_party is the bare side wall that shows above or beside a neighbour."""
    k.setdefault('fh', 3.5); s_ = dict(k, pipes=not lo)
    c = Chunk(name); c.at(D / 2, -U / 2, 0, 90); H = st.facade(c, U, floors, ground=front, sign=sign_, **s_); c.at(-D / 2, U / 2, 0, -90); st.facade(c, U, floors, ground=back, sign=sign_ + 1, **dict(s_, balc=0.)); c.at()
    e = .3; c.box((-D / 2 + e, -U / 2 + e, max(lo, .02)), (D / 2 - e, U / 2 - e, H - .02), 'dark', (.25,) * 3, skip='zZ' if not lo else 'Z'); c.quad((-D / 2, -U / 2, H), (D / 2, -U / 2, H), (D / 2, U / 2, H), (-D / 2, U / 2, H), 'concrete', (.6,) * 3)
    c.box((-1.6, U / 2 - 1.2, H), (-.4, U / 2 - .5, H + 1.6), 'brick', WHITE, .03); c.box((1.2, -U / 2 + .6, H), (2.4, -U / 2 + 1.3, H + 1.6), 'brick', WHITE, .03); [c.tube([(x, y, H + 1.6), (x, y, H + 2.0)], .11, 'brick', (.9, .8, .7), 8) for x, y in ((-1.3, U / 2 - .85), (-.7, U / 2 - .85), (1.5, -U / 2 + .95), (2.1, -U / 2 + .95))]; c.box((-3.6, -1.2, H), (-2.4, 0, H + .5), 'metal', (.6, .62, .6), .03); c.tube([(3.2, 1.4, H), (3.2, 1.4, H + 2.6)], .025, 'dark', (.3,) * 3, 5)
    if lo:   # name board and awning over the shop front, a small hood over the back door
        c.at(D / 2, -U / 2, 0, 90); T = k.get('shop_tint', (.3, .42, .38)); c.box((.35, -.16, 2.84), (U - .35, 0, 3.46), 'wood', T, .02, 'Y'); w = 2.3; u, v = [(0, .5), (.5, .5), (0, .375), (.5, .375)][sign_ % 4]
        for mx in (U * .3, U * .7): c.face([(mx - w / 2, -.165, 2.88), (mx + w / 2, -.165, 2.88), (mx + w / 2, -.165, 3.42), (mx - w / 2, -.165, 3.42)], 'signs', WHITE, [(u + .004, v + .004), (u + .496, v + .004), (u + .496, v + .121), (u + .004, v + .121)])
        n = 18   # striped cloth
        for i in range(n): a, b = .4 + (U - .8) * i / n, .4 + (U - .8) * (i + 1) / n; t = (.62, .24, .18) if i % 2 else (.80, .76, .66); q = [(a, -1.25, 2.42), (b, -1.25, 2.42), (b, -.16, 2.86), (a, -.16, 2.86)]; c.face(q, 'cloth', t); c.face([(x, y, z - .012) for x, y, z in q[::-1]], 'cloth', t); c.face([(a, -1.25, 2.26), (b, -1.25, 2.26), (b, -1.25, 2.42), (a, -1.25, 2.42)], 'cloth', t); c.face([(b, -1.245, 2.26), (a, -1.245, 2.26), (a, -1.245, 2.42), (b, -1.245, 2.42)], 'cloth', t)
        for x in (.45, U / 2, U - .45): c.tube([(x, -.1, 2.5), (x, -1.2, 2.4)], .015, 'metal', (.3,) * 3, 5)
        c.at(-D / 2, U / 2, 0, -90); c.box((U * .3 - 1.6, -.7, 2.62), (U * .3 + 1.6, 0, 2.70), 'metal', (.45, .43, .4), .01); c.at()
    e_ = Chunk(name + '_end'); e_.at(-D / 2, 0, 0); st.facade(e_, D, floors, ground=end, sign=sign_ + 2, **dict(s_, balc=0.))
    p = Chunk(name + '_party'); p.at(); p.quad((-D / 2, 0, lo), (D / 2, 0, lo), (D / 2, 0, H + .35), (-D / 2, 0, H + .35), 'brick', (.86, .84, .82)); p.box((-D / 2, .0, H + .3), (D / 2, .3, H + .4), 'concrete', (.8,) * 3)
    for x in (-2.6, 1.8): p.box((x, -.1, lo), (x + .9, 0, H + .35), 'brick', (.8, .78, .76), skip='Yz')
    if floors > 2: p.face([(-1.5, -.02, 4.4), (1.6, -.02, 4.4), (1.6, -.02, 9.05), (-1.5, -.02, 9.05)], 'signs', (.8, .78, .74), [(ad / 4 + .003, .628), (ad / 4 + .247, .628), (ad / 4 + .247, .997), (ad / 4 + .003, .997)])
    if lo:
        for q in (c, e_, p): clip(q, lo)
    print('height', name, round(H, 2))
def clip(c, lo):
    """Drops everything below a height, and shortens walls that reach down past it."""
    keep = lambda r: max(c.v[i].z for i in r) > lo + .02; v, f, m, uv, col_, sm = [], [], [], [], [], []
    for r, a, b in zip(c.f, c.m, c.sm):
        if not keep(r) and min(c.v[i].z for i in r) < lo - .6: continue
        f.append(range(len(v), len(v) + len(r))); m.append(a); sm.append(b); flat = max(abs(c.v[i].z - c.v[r[0]].z) for i in r) < .001
        for i in r:
            p = c.v[i].copy(); u = c.uv[i]
            if p.z < lo - .6 and not flat: u = (u[0], u[1] + (lo - p.z) / st.TILE[st.MATS[a]]); p.z = lo
            v.append(p); uv.append(u); col_.append(c.c[i])
    c.v, c.f, c.m, c.uv, c.c, c.sm = v, f, m, uv, col_, sm
def towers():
    row('row0', 3, 'wsd', 'wdw', 'wws', 0, wall='plaster', tint=(.80, .74, .60), trim=(.88, .85, .78), style=1, bay=3.8, shop_tint=(.3, .42, .38))
    row('row1', 4, 'swds', 'wwdw', 'wsw', 1, ad=2, wall='plaster', tint=(.62, .66, .72), trim=(.85, .83, .78), style=2, bay=2.85, balc=.25, shop_tint=(.38, .33, .22))
    row('row2', 5, 'wdws', 'wdww', 'www', 2, ad=0, fh=3.3, wall='brick', tint=WHITE, trim=(.80, .76, .68), style=1, bay=2.85, balc=.2, shop_tint=(.25, .32, .40))
    row('row3', 3, 'sdw', 'wwd', 'wdw', 3, fh=3.3, wall='brick', tint=WHITE, trim=(.72, .70, .64), style=2, bay=3.8, shop_tint=(.34, .22, .17))
    row('shop0', 3, 'x', 'x', 'x', 0, lo=2.8, wall='plaster', tint=(.86, .70, .46), trim=(.90, .86, .76), style=1, bay=2.85, shop_tint=(.38, .20, .15))
    row('shop1', 4, 'x', 'x', 'x', 2, lo=2.8, ad=1, fh=3.3, wall='plaster', tint=(.60, .68, .62), trim=(.84, .83, .77), style=2, bay=2.85, balc=.25, shop_tint=(.20, .28, .36))
def house_parts():
    # The walls themselves are cut to fit in the game. These dress them.
    def frame(name, w, z0, z1):
        c = Chunk(name); t = .09; T = (.62, .58, .50)
        for y in (-1, 1):
            a, b = sorted((y * .13, y * .185))
            c.box((-w / 2 - t, a, z0), (-w / 2 + .02, b, z1 + t), 'wood', T, .008); c.box((w / 2 - .02, a, z0), (w / 2 + t, b, z1 + t), 'wood', T, .008); c.box((-w / 2, a, z1 - .02), (w / 2, b, z1 + t), 'wood', T, .008)
        if z0: c.box((-w / 2 - .1, -.21, z0 - .06), (w / 2 + .1, .21, z0 + .012), 'concrete', (.95, .93, .9), .012)
        return c
    c = frame('window_frame', 1.5, 1.05, 2.1); c.box((-.75, -.03, 1.06), (-.70, .03, 2.1), 'wood', (.7, .68, .6)); c.box((.70, -.03, 1.06), (.75, .03, 2.1), 'wood', (.7, .68, .6))
    frame('door_frame', 1.3, 0, 2.1)

# ---------------------------------------------------------------- cover pieces (x, y here are the piece's own; Godot z = -y)
def coping(c, x0, x1, y0, y1, z):
    n = max(1, round(max(x1 - x0, y1 - y0) / .8)); lon = x1 - x0 > y1 - y0
    for i in range(n):
        a, b = i / n, (i + 1) / n; g = .004; lo, hi = ((x0 + (x1 - x0) * a + g, y0), (x0 + (x1 - x0) * b - g, y1)) if lon else ((x0, y0 + (y1 - y0) * a + g), (x1, y0 + (y1 - y0) * b - g)); k = .86 + .14 * R.random(); c.box((*lo, z - .09), (*hi, z), 'concrete', (k,) * 3, .015)
def car():
    """A tired saloon. White here, painted in the game."""
    c = Chunk('car'); c.at(); T = (1, 1, 1); WX = (-1.28, 1.26); RA = .37
    top = lambda x: float(np.interp(x, (-2.03, -1.98, -1.86, -1.1, .8, 1.45, 1.85, 1.98, 2.03), (.76, .87, .93, .965, .955, .90, .82, .75, .66)))
    hw = lambda x: float(np.interp(x, (-2.03, -1.94, -1.7, 0, 1.6, 1.92, 2.03), (.66, .74, .785, .80, .785, .73, .62)))
    def low(x):
        for w in WX:
            if abs(x - w) < RA: return .27 + math.sqrt(RA * RA - (x - w) ** 2)
        return .25
    xs = {-2.03, -1.98, -1.9, -1.78, -.6, -.2, .2, .6, 1.75, 1.86, 1.94, 1.99, 2.03}
    for w in WX: xs |= {round(w + RA * math.cos(k * math.pi / 8), 4) for k in range(9)} | {w - RA - .012, w + RA + .012}
    xs = sorted(xs)
    def ring(x): b, t, h = low(x), top(x), hw(x); m = max(.67, b + .02); return [(h - .05, b), (h - .008, b + (m - b) * .45), (h, m), (h - .012, m + (t - m) * .55), (h - .05, t - .02), (h - .13, t), (h * .45, t + .016), (0, t + .02)]
    for x0, x1 in zip(xs, xs[1:]):
        A, B = ring(x0), ring(x1)
        for k in range(len(A) - 1):
            for sd in (-1, 1):
                q = [(x0, sd * A[k][0], A[k][1]), (x1, sd * B[k][0], B[k][1]), (x1, sd * B[k + 1][0], B[k + 1][1]), (x0, sd * A[k + 1][0], A[k + 1][1])]; c.face(q if sd < 0 else q[::-1], 'metal', T, smooth=True)
    for x, e in ((-2.03, -1), (2.03, 1)): r = ring(x); q = [(x, -y, z) for y, z in r] + [(x, y, z) for y, z in r[-2::-1]]; c.face(q[::-1] if e > 0 else q, 'metal', T)
    c.box((-2.0, -.6, .22), (2.0, .6, .5), 'dark', (.12,) * 3)
    # Cabin: four leaning sides and a soft-edged roof, with the glass set in dark rubber
    lo = [(-1.66, .955), (.93, .945)]; hi = [(-1.24, 1.36), (.12, 1.37)]; yl, yh = .735, .575
    c.core = (-.4, 0, 1.0); V = Vector
    sides = [[V((lo[0][0], s_ * yl, lo[0][1])), V((lo[1][0], s_ * yl, lo[1][1])), V((hi[1][0], s_ * yh, hi[1][1])), V((hi[0][0], s_ * yh, hi[0][1]))] for s_ in (-1, 1)]
    ends = [[V((lo[k][0], -yl, lo[k][1])), V((lo[k][0], yl, lo[k][1])), V((hi[k][0], yh, hi[k][1])), V((hi[k][0], -yh, hi[k][1]))] for k in (0, 1)]
    def pane(q, u0, u1, v0, v1, mat, out, tint=WHITE):
        n = (q[1] - q[0]).cross(q[3] - q[0]).normalized(); n = n if n.dot(q[0] - V((-.4, 0, 1.0))) > 0 else -n; g = lambda u, v: q[0].lerp(q[1], u).lerp(q[3].lerp(q[2], u), v) + n * out; c.face([g(u0, v0), g(u1, v0), g(u1, v1), g(u0, v1)], mat, tint)
    for q in sides + ends: c.face(q, 'metal', T)
    for q in sides:
        for u0, u1 in ((.075, .455), (.505, .90)): pane(q, u0 - .012, u1 + .012, .07, .93, 'dark', .003, (.15,) * 3); pane(q, u0, u1, .11, .89, 'glass', .007)
    for q in ends: pane(q, .05, .95, .06, .95, 'dark', .003, (.15,) * 3); pane(q, .07, .93, .10, .91, 'glass', .007)
    e0 = [(hi[0][0], -yh, hi[0][1]), (hi[1][0], -yh, hi[1][1]), (hi[1][0], yh, hi[1][1]), (hi[0][0], yh, hi[0][1])]; e1 = [(-1.13, -yh + .09, 1.405), (.0, -yh + .09, 1.41), (.0, yh - .09, 1.41), (-1.13, yh - .09, 1.405)]
    for k in range(4): j = (k + 1) % 4; c.face([e0[k], e0[j], e1[j], e1[k]], 'metal', T, smooth=True)
    c.face(e1, 'metal', T, smooth=True); c.core = None
    for sd in (-1, 1):
        for x in (-.86, -.05, .80): z0 = .3 if x > -.8 else .68; c.box((x - .004, sd * .795 - .008, z0), (x + .004, sd * .795 + .008, .93), 'dark', (.12,) * 3)
        c.box((-.88, sd * .80 - .018, .52), (.86, sd * .80 + .014, .56), 'dark', (.3,) * 3, .008); c.box((-.9, sd * .77 - .03, .22), (.88, sd * .77 + .01, .29), 'dark', (.25,) * 3, .01)
        for x in (-.26, .56) : c.box((x - .08, sd * .80 - .02, .80), (x + .08, sd * .80 + .018, .826), 'metal', (.55,) * 3, .006)
        c.box((.62, sd * .80 - .05, .97), (.74, sd * .80 + .05, 1.07), 'dark', (.3,) * 3, .02)   # mirror
        for w in WX:
            c.tube([(w, sd * .50, .3), (w, sd * .755, .3)], .365, 'dark', (.05,) * 3, 18)
            c.tube([(w, sd * .58, .28), (w, sd * .62, .28), (w, sd * .765, .28), (w, sd * .79, .28)], [.27, .29, .29, .255], 'dark', (.24,) * 3, 20); c.tube([(w, sd * .77, .28), (w, sd * .797, .28), (w, sd * .785, .28)], [.19, .18, .12], 'metal', (.55,) * 3, 16); c.tube([(w, sd * .77, .28), (w, sd * .80, .28)], .05, 'metal', (.4,) * 3, 10)
            for k in range(6): a = k * math.pi / 3; c.box((w + .125 * math.cos(a) - .018, sd * .792 - .006, .28 + .125 * math.sin(a) - .018), (w + .125 * math.cos(a) + .018, sd * .792 + .006, .28 + .125 * math.sin(a) + .018), 'dark', (.1,) * 3)
    for e in (-1, 1):
        x = e * 2.0; c.box((min(x, x + e * .06), -.74, .37), (max(x, x + e * .06), .74, .50), 'metal', (.5,) * 3, .025); c.box((min(x, x + e * .067), -.70, .425), (max(x, x + e * .067), .70, .45), 'dark', (.2,) * 3)
        for y in (-.5, .5): c.box((e * 2.035 - .025, y - .15, .55), (e * 2.035 + .025, y + .15, .67 if e > 0 else .72), 'metal', (.92, .90, .82) if e > 0 else (.55, .10, .07), .012)
        c.box((e * 2.04 - .012, -.2, .56), (e * 2.04 + .012, .2, .65), 'metal' if e < 0 else 'dark', (.75, .73, .62) if e < 0 else (.12,) * 3, .004)
    for i in range(4): c.box((2.045, -.33, .565 + i * .024), (2.056, .33, .573 + i * .024), 'metal', (.5,) * 3)
def pieces():
    c = Chunk('low0')   # two concrete barriers
    prof = [(-.24, 0), (.24, 0), (.24, .12), (.15, .38), (.11, 1.05), (-.11, 1.05), (-.15, .38), (-.24, .12)]
    for x, r in ((-.86, .6), (.86, -.8)):
        c.at(x, 0, 0, r); c.core = (0, 0, .4); k = .84
        for (a, b), (p, q) in zip(prof, prof[1:] + prof[:1]):
            if b or q: c.quad((-k, a, b), (-k, p, q), (k, p, q), (k, a, b), 'concrete', (.95,) * 3)
        c.face([(k, a, b) for a, b in prof], 'concrete', (.9,) * 3); c.face([(-k, a, b) for a, b in prof], 'concrete', (.9,) * 3); c.core = None
        for u in (-.5, .5): c.tube([(u, 0, 1.03), (u, 0, 1.12), (u + .10, 0, 1.12), (u + .10, 0, 1.03)], .012, 'metal', (.45, .35, .3), 6, False)
        c.box((-.86, -.03, .3), (-.82, .03, .8), 'metal', (.5, .4, .35))
    c = Chunk('low1'); c.at()   # sandbags
    [R.uniform() for _ in range(4 * 46)]   # keeps every later model as it was
    sandbags.wall(c, 3, 1.69, 8, 1.05)
    c = Chunk('low2'); c.at(); c.box((-1.7, -.17, 0), (1.7, .17, .96), 'brick', WHITE, skip='zZ'); coping(c, -1.7, 1.7, -.2, .2, 1.05)
    c = Chunk('corner'); c.at(); c.box((-1.6, -.17, 0), (1.6, .17, .96), 'brick', WHITE, skip='zZ'); c.box((1.23, -2.4, 0), (1.57, -.17, .96), 'brick', WHITE, skip='zZY'); coping(c, -1.6, 1.6, -.2, .2, 1.05); coping(c, 1.2, 1.6, -2.4, -.21, 1.05)
    for i in range(9): c.at(R.uniform(-.2, 1.0), R.uniform(-.75, -.3), .04, R.uniform(0, 360), R.uniform(-20, 20)); s = R.uniform(.05, .11); c.box((-s, -s * .5, -.04), (s, s * .5, .05), 'brick', WHITE, .01)
    c = Chunk('block'); c.at()   # one of the network's service boxes
    c.box((-1.2, -1.2, 0), (1.2, 1.2, .18), 'dark', (.4, .42, .44), .03); c.box((-1.14, -1.14, .18), (1.14, 1.14, 2.36), 'panel', W, .10); c.box((-1.2, -1.2, 2.26), (1.2, 1.2, 2.5), 'panel', W, .06)
    for rz in (0, 90, 180, 270):
        c.at(rz=rz); c.box((-.86, -1.17, .5), (-.06, -1.13, 2.02), 'panel', (.80, .82, .84), .015); c.box((-.16, -1.19, 1.1), (-.11, -1.16, 1.4), 'dark', (.4,) * 3)
        for i in range(7): c.box((.12, -1.165, .55 + i * .11), (.92, -1.135, .60 + i * .11), 'dark', (.5,) * 3)
        c.box((.12, -1.16, 1.72), (.92, -1.13, 1.76), 'glow')
    c = Chunk('container'); c.at(); T = (.95, .97, 1.0)   # tinted in the game
    c.box((-2.93, -1.13, .14), (2.93, 1.13, 2.52), 'metal', T, skip='yYxXz')
    for s in (-1, 1):
        n = 34; w = 5.7 / n   # corrugated sides
        for i in range(n):
            x = -2.85 + i * w; a, b = s * 1.17, s * 1.12
            for p in (((x, a), (x + w * .3, a)), ((x + w * .3, a), (x + w * .5, b)), ((x + w * .5, b), (x + w * .8, b)), ((x + w * .8, b), (x + w, a))):
                q = [(*p[0], .2), (*p[1], .2), (*p[1], 2.42), (*p[0], 2.42)]; c.face(q if s < 0 else q[::-1], 'metal', T)
        for z0, z1 in ((.06, .22), (2.4, 2.6)): c.box((-3, s * 1.2 - (.09 if s > 0 else 0), z0), (3, s * 1.2 + (0 if s > 0 else .09), z1), 'metal', T, .01)
        for x in (-3, 2.88): c.box((x, s * 1.2 - (.14 if s > 0 else 0), .0), (x + .12, s * 1.2 + (0 if s > 0 else .14), 2.6), 'metal', T, .01)
    c.box((-2.95, -1.1, .1), (-2.9, 1.1, 2.5), 'metal', T, skip='X'); [c.box((x, -1.12, z), (x + .1, 1.12, z + .14), 'metal', T, .01) for x in (-3.0, 2.9) for z in (.06, 2.46)]
    for s in (-1, 1):
        c.box((2.9, s * .555 - .53, .22), (2.95, s * .555 + .53, 2.44), 'metal', T, .02)
        for u in (.25, .8): c.tube([(2.985, s * u, .16), (2.985, s * u, 2.5)], .022, 'metal', (.7, .7, .68), 8); c.box((2.96, s * u - .05, 1.0), (3.02, s * u + .22 * s + .02, 1.05), 'metal', (.7,) * 3) if s > 0 else c.box((2.96, s * u - .22, 1.0), (3.02, s * u + .05, 1.05), 'metal', (.7,) * 3)
    c.box((2.84, -1.1, .15), (2.9, 1.1, 2.52), 'dark', (.4,) * 3)
    c = Chunk('window'); c.at()   # what is left of a house front
    for a, b in (((-2.2, -.15, 0), (2.2, .15, 1.03)), ((-2.2, -.15, 1.03), (-1.6, .15, 2.05)), ((1.6, -.15, 1.03), (2.2, .15, 2.05)), ((-2.2, -.15, 2.05), (2.2, .15, 2.5))): c.box(a, b, 'plaster', (.80, .72, .60), skip='z')
    x = -2.2
    while x < 2.19:   # broken brickwork along the top
        w = min(R.uniform(.18, .42), 2.2 - x); c.box((x, -.13, 2.42), (x + w, .13, 2.6 + R.uniform(0, .10) + .5 * max(0, abs(x + .1) - 1.45) * R.random()), 'brick', WHITE, .01, 'z'); x += w
    c.box((-1.72, -.21, 1.0), (1.72, .21, 1.06), 'concrete', (.95, .93, .9), .012); [c.box((s * 1.56 - .05, -.05, 1.06), (s * 1.56 + .05, .05, 2.05), 'wood', (.62, .58, .50)) for s in (-1, 1)]; c.box((-1.6, -.05, 1.97), (1.6, .05, 2.05), 'wood', (.62, .58, .50))
    for i in range(14): c.at(R.uniform(-2.1, 2.1), R.choice([-1, 1]) * R.uniform(.2, .5), .03, R.uniform(0, 360), R.uniform(-20, 20)); s = R.uniform(.04, .13); c.box((-s, -s * .6, -.04), (s, s * .6, .06), 'brick' if i % 3 else 'plaster', WHITE, .012)
    c = Chunk('pillars')
    for s in (-1, 1):
        c.at(s * 1.7, -s * .8, 0); c.box((-.4, -.4, 0), (.4, .4, .3), 'concrete', (.85,) * 3, .02); c.box((-.36, -.36, .3), (.36, .36, 2.42), 'concrete', WHITE, .035)
        for i in range(5): u, v = R.uniform(-.24, .24), R.uniform(-.24, .24); c.box((u - .13, v - .13, 2.36), (u + .13, v + .13, 2.42 + R.uniform(.04, .18)), 'concrete', (.95,) * 3, .03)
        for u, v in ((-.24, -.24), (.24, -.2), (.2, .24)): c.tube([(u, v, 2.35), (u + R.uniform(-.03, .03), v, 2.72), (u + R.uniform(-.2, .2), v + R.uniform(-.2, .2), 2.98)], .011, 'metal', (.55, .3, .2), 5)
    c = Chunk('crates')
    def crate(x, y, z, sx, sz, t, rz=0):
        c.at(x, y, z, rz); h = sx / 2 - .022; c.box((-h, -h, .0), (h, h, sz), 'wood', (t, t * .97, t * .9)); e = h + .02
        for a in (-1, 1):
            for b in (0, sz - .09):
                for lo, hi in (((-e, a * h - .02, b), (e, a * h + .02, b + .09)), ((a * h - .02, -e, b), (a * h + .02, e, b + .09))): c.box(lo, hi, 'wood', (t * .85,) * 3, .008)
            for b in (-1, 1): c.box((a * h - .022, b * h - .05, .09), (a * h + .022, b * h + .05, sz - .09), 'wood', (t * .85,) * 3)
    crate(-.6, 0, 0, 1.2, 1.05, 1.); crate(.62, -.1, 0, 1.2, 1.02, .9); crate(.62, -.1, 1.02, 1.12, .88, .95, 2.5); crate(-1.3, -1.3, 0, 1.0, 1.05, .8)
    car()

def town():
    c = Chunk('van'); c.at(); T = (1, 1, 1)
    side = [(-2.28, .34), (-2.3, 1.9), (-2.2, 2.08), (.95, 2.08), (1.25, 1.98), (1.78, 1.24), (2.2, 1.06), (2.29, .8), (2.29, .34)]
    WX = (-1.4, 1.42); RA = .39
    def low(x):
        for w in WX:
            if abs(x - w) < RA: return .30 + math.sqrt(RA * RA - (x - w) ** 2)
        return .32
    top = lambda x: float(np.interp(x, [p[0] for p in side[1:8]], [p[1] for p in side[1:8]])); hw = lambda x, z: .88 - .10 * max(0, z - 1.0) ** 1.4 - (.06 if x > 2.1 else 0)
    xs = sorted({-2.29, -2.2, -.4, .3, .95, 1.1, 1.25, 1.78, 1.95, 2.2, 2.28} | {round(w + RA * math.cos(k * math.pi / 8), 4) for w in WX for k in range(9)} | {w - RA - .012 for w in WX} | {w + RA + .012 for w in WX})
    def ring(x): b, t = low(x), top(x); zs = [b, b + (max(.8, b + .03) - b) * .5, max(.8, b + .03)]; zs += [zs[2] + (t - .1 - zs[2]) * u for u in (.35, .7, 1)] if t > 1 else [zs[2] + (t - .06 - zs[2]) * u for u in (.35, .7, 1)]; return [(hw(x, z), z) for z in zs] + [(hw(x, t) - .10, t - .01), (0, t + .02)]
    for x0, x1 in zip(xs, xs[1:]):
        A, B = ring(x0), ring(x1)
        for k in range(len(A) - 1):
            for sd in (-1, 1): q = [(x0, sd * A[k][0], A[k][1]), (x1, sd * B[k][0], B[k][1]), (x1, sd * B[k + 1][0], B[k + 1][1]), (x0, sd * A[k + 1][0], A[k + 1][1])]; c.face(q if sd < 0 else q[::-1], 'metal', T, smooth=k < 5)
    for x, e in ((-2.29, -1), (2.28, 1)): r = ring(x); q = [(x, -y, z) for y, z in r] + [(x, y, z) for y, z in r[-2::-1]]; c.face(q[::-1] if e > 0 else q, 'metal', T)
    c.box((-2.2, -.7, .26), (2.2, .7, .6), 'dark', (.12,) * 3)
    def g(u, y): x = 1.25 + .53 * u; return Vector((x + .012, y, 1.98 - .74 * u + .014))
    for a, b, m, t, o in ((.04, .96, 'dark', (.15,) * 3, 0), (.09, .91, 'glass', WHITE, .006)): c.face([g(b, -.70 + o) + Vector((o, 0, o)), g(b, .70 - o) + Vector((o, 0, o)), g(a, .66 - o) + Vector((o, 0, o)), g(a, -.66 + o) + Vector((o, 0, o))], m, t)
    for sd in (-1, 1):
        q = [(.42, 1.22), (1.60, 1.22), (1.17, 1.86), (.42, 1.86)]
        for o, m, t in ((.004, 'dark', (.15,) * 3), (.008, 'glass', WHITE)): k_ = .03 if m == 'glass' else 0; mx, mz = .95, 1.5; pts = [(x + (mx - x) * k_ * 2, sd * (hw(x, z) + o), z + (mz - z) * k_ * 2) for x, z in q]; c.face(pts if sd < 0 else pts[::-1], m, t)
        for x in (.34, -.9): c.box((x - .005, sd * .86 - .03, .45), (x + .005, sd * .86 + .012, 1.98), 'dark', (.12,) * 3)
        c.box((-2.2, sd * .87 - .02, 1.02), (.3, sd * .87 + .018, 1.05), 'dark', (.25,) * 3); c.box((.42, sd * .88 - .02, 1.06), (.56, sd * .88 + .02, 1.09), 'dark', (.3,) * 3, .006); c.box((1.5, sd * .88 - .02, 1.16), (1.62, sd * .88 + .16, 1.42), 'dark', (.25,) * 3, .03)
        for w in WX: c.tube([(w, sd * .5, .3), (w, sd * .83, .3)], .385, 'dark', (.05,) * 3, 18); c.tube([(w, sd * .64, .30), (w, sd * .68, .30), (w, sd * .85, .30), (w, sd * .87, .30)], [.28, .30, .30, .265], 'dark', (.24,) * 3, 20); c.tube([(w, sd * .85, .30), (w, sd * .88, .30), (w, sd * .865, .30)], [.19, .18, .12], 'metal', (.55,) * 3, 16)
        c.box((2.27, sd * .56 - .15, .66), (2.31, sd * .56 + .15, .84), 'metal', (.92, .9, .82), .012); c.box((-2.31, sd * .74 - .07, .8), (-2.28, sd * .74 + .07, 1.15), 'metal', (.55, .10, .07), .01)
        c.box((-2.305, sd * .36 - .26, 1.25), (-2.292, sd * .36 + .26, 1.75), 'glass')
    c.box((-2.305, -.006, .4), (-2.292, .006, 1.95), 'dark', (.12,) * 3); [c.box((min(x, x + e * .05), -.84, .36), (max(x, x + e * .05), .84, .50), 'dark', (.3,) * 3, .02) for x, e in ((2.26, 1), (-2.27, -1))]; [c.box((2.283, -.38, .66 + i * .04), (2.295, .38, .675 + i * .04), 'dark', (.2,) * 3) for i in range(5)]
    c = Chunk('box'); c.at(); c.box((-.545, -.52, 0), (.545, .52, 1.05), 'wood', (.95, .92, .86))
    for a in (-1, 1):
        for b in (0, .96): c.box((-.575, a * .53 - .02, b), (.575, a * .53 + .02, b + .09), 'wood', (.8,) * 3); c.box((a * .555 - .02, -.55, b), (a * .555 + .02, .55, b + .09), 'wood', (.8,) * 3)
        for b in (-1, 1): c.box((a * .555 - .022, b * .53 - .05, .09), (a * .555 + .022, b * .53 + .05, .96), 'wood', (.8,) * 3)
    c = Chunk('stall'); c.at()
    c.box((-1.1, -.5, .72), (1.1, .5, .78), 'wood', (.8, .72, .6), .01); [c.box((x - .03, y - .03, 0), (x + .03, y + .03, 2.3 if y > 0 else 2.05), 'wood', (.6, .54, .45)) for x in (-1.04, 1.04) for y in (-.46, .46)]
    for i in range(10): a, b = -1.2 + i * .24, -.96 + i * .24; t = (.24, .36, .34) if i % 2 else (.80, .76, .66); q = [(a, -.85, 1.95), (b, -.85, 1.95), (b, .55, 2.36), (a, .55, 2.36)]; c.face(q, 'cloth', t); c.face([(x, y, z - .012) for x, y, z in q[::-1]], 'cloth', t); c.face([(a, -.85, 1.78), (b, -.85, 1.78), (b, -.85, 1.95), (a, -.85, 1.95)], 'cloth', t)
    c.face([(-1.08, -.51, .1), (1.08, -.51, .1), (1.08, -.51, .74), (-1.08, -.51, .74)], 'cloth', (.55, .50, .42)); c.face([(1.08, .51, .1), (-1.08, .51, .1), (-1.08, .51, .74), (1.08, .51, .74)], 'cloth', (.55, .50, .42))
    for i in range(4):   # trays of beets, potatoes and cabbages
        x = -.8 + i * .53; c.box((x - .24, -.42, .78), (x + .24, .12, .90), 'wood', (.9, .82, .7)); t = [(.45, .16, .18), (.62, .50, .32), (.45, .58, .30), (.70, .42, .18)][i]
        for a in range(3):
            for b in range(3): c.at(x - .15 + a * .15, -.32 + b * .17, .93 + R.uniform(-.01, .03), R.uniform(0, 360)); c.loft([((0, 0, -.06), .03, .03), ((0, 0, 0), .085, .08), ((0, 0, .06), .03, .03)], 'cloth', t, 6, 2, False)
        c.at()
    c.box((-.95, .2, .78), (-.45, .45, 1.05), 'wood', (.7, .64, .54), .01)
    c = Chunk('dumpster'); c.at(); G = (.30, .40, .34)
    a, b = [(-.82, -.36), (.82, -.36), (.82, .36), (-.82, .36)], [(-.9, -.46), (.9, -.46), (.9, .46), (-.9, .46)]
    for i in range(4): j = (i + 1) % 4; c.quad((*a[i], .16), (*a[j], .16), (*b[j], 1.05), (*b[i], 1.05), 'metal', G)
    for s in (-1, 1): c.box((s * .45 - .44, -.49, 1.06 + (.0 if s > 0 else .0)), (s * .45 + .44, .47, 1.13), 'dark', (.55, .6, .58), .02); c.box((s * .9 - .05, -.12, .8), (s * .9 + .05, .12, .86), 'metal', G, .01); [c.tube([(s * .66, y - .03, .08), (s * .66, y + .03, .08)], .08, 'dark', (.2,) * 3, 10) for y in (-.28, .28)]
    for x in (-.5, 0, .5): c.box((x - .03, -.45, .2), (x + .03, -.36, 1.04), 'metal', G, .01)
    c.box((-.92, -.48, 1.0), (.92, .48, 1.06), 'metal', G, .01)
    c.at(1.05, .1, 0, 12); c.loft([((0, 0, 0), .24, .22), ((0, 0, .2), .30, .27), ((0, 0, .42), .2, .18), ((.02, 0, .55), .05, .05), ((.03, 0, .62), .09, .08)], 'dark', (.10, .10, .11), 9, 2)
    c = Chunk('rubble'); c.at()
    for ring_, (rx, ry, z, n) in enumerate(((1.35, .85, .12, 26), (1.05, .66, .34, 20), (.75, .46, .56, 14), (.42, .26, .76, 8), (.15, .1, .86, 3))):
        for i in range(n): an = i * 2 * math.pi / n + R.uniform(-.2, .2); c.at(rx * math.cos(an), ry * math.sin(an), z + R.uniform(-.08, .05), R.uniform(0, 360), R.uniform(-35, 35), R.uniform(-35, 35)); s = R.uniform(.10, .26); c.box((-s, -s * .6, -s * .45), (s, s * .6, s * .45), ('brick', 'brick', 'concrete', 'plaster')[int(R.integers(0, 4))], WHITE, .02)
    c.at(); c.loft([((0, 0, 0), 1.45, .92), ((0, 0, .3), 1.15, .72), ((0, 0, .62), .7, .42), ((0, 0, .84), .2, .14)], 'plaster', (.42, .38, .34), 14, 2.2)
    for x, y, rz, ry in ((-.4, .2, 25, -28), (.6, -.25, 140, -34)): c.at(x, y, .55, rz, 0, ry); c.box((-1.0, -.06, -.05), (1.0, .06, .05), 'wood', (.6, .52, .45))
    c = Chunk('hedge'); c.at(); c.box((-2, -.6, 0), (2, .6, .48), 'concrete', (.88, .87, .84), .03, 'z'); c.box((-2.05, -.65, .42), (2.05, .65, .52), 'concrete', WHITE, .02)
    c.box((-1.86, -.44, .5), (1.86, .44, .84), 'cloth', (.45, .46, .25), .12, 'z')
    for i in range(150): x, y = R.uniform(-1.8, 1.8), R.uniform(-.42, .42); h = R.uniform(.35, .55); c.at(x, y, .5, R.uniform(0, 360)); dx = R.uniform(-.14, .14); c.tube([(0, 0, 0), (dx * .4, .02, h * .5), (dx, 0, h)], [.011, .008, .004], 'wood', (.36, .33, .26), 3, False)
    for i in range(330): x, y, z = R.uniform(-1.88, 1.88), R.uniform(-.5, .5), R.uniform(.55, 1.03); c.at(x, y, z, R.uniform(0, 360), R.uniform(-60, 60), R.uniform(-60, 60)); s = R.uniform(.05, .095); t = R.uniform(.45, .8); q = [(-s, 0, 0), (0, -s * .6, .01), (s, 0, 0), (0, s * .6, .01)]; tt = (.62 * t, .78 * t, .42 * t); c.face(q, 'cloth', tt); c.face([(a_, b_, z_ - .004) for a_, b_, z_ in q[::-1]], 'cloth', tt)
    c = Chunk('bench'); c.at()
    for y in (-.2, -.07, .06): c.box((-.85, y, .40), (.85, y + .10, .45), 'wood', (.62, .5, .4), .008)
    for z in (.58, .72): c.box((-.85, .19, z), (.85, .23, z + .1), 'wood', (.62, .5, .4), .008)
    for x in (-.65, .65): c.tube([(x, -.18, 0), (x, -.16, .39), (x, .16, .40), (x, .23, .85)], .022, 'metal', (.25, .26, .25), 6); c.tube([(x, .22, 0), (x, .15, .39)], .022, 'metal', (.25, .26, .25), 6)
    for k in range(2):   # bare winter trees
        c = Chunk(f'tree{k}'); c.at(); T = (.52, .47, .40)
        def limb(a, d, L, r, lev):
            m = a + d * L * .5 + Vector((R.normal(), R.normal(), 0)) * L * .05; b = a + d * L; c.tube([a, m, b], [r, r * .78, r * .55], 'wood', T, (7, 5, 3, 3)[lev], False)
            if lev == 3: return
            for i in range((6, 4, 3)[lev]): t = R.uniform(.45, 1.) if i else 1.; p = a.lerp(b, t); ang = R.uniform(0, 2 * math.pi); tilt = R.uniform(.35, .8); w = Vector((math.cos(ang), math.sin(ang), .25)); limb(p, (d * (1 - tilt * .5) + w * tilt).normalized(), L * R.uniform(.42, .60), r * (.5 if i else .55), lev + 1)
        limb(Vector((0, 0, 0)), Vector((0, 0, 1)), 3.4, .115, 0); c.box((-.55, -.55, -.03), (.55, .55, .012), 'dark', (.35,) * 3, skip='z')
    c = Chunk('kiosk'); c.at(); G = (.22, .32, .28); c.box((-1.02, -1.02, 0), (1.02, 1.02, .14), 'concrete', (.8,) * 3, .02); c.box((-.98, -.98, .14), (.98, .98, .95), 'panel', G, .02); c.box((-.9, -.9, .95), (.9, .9, 2.3), 'dark', (.25,) * 3, skip='zZ')
    for x in (-.94, .94):
        for y in (-.94, .94): c.box((x - .05, y - .05, .95), (x + .05, y + .05, 2.32), 'panel', G)
    c.box((-1.1, -1.1, 2.3), (1.1, 1.1, 2.48), 'panel', G, .03); c.loft([((0, 0, 2.48), 1.08, 1.08), ((0, 0, 2.62), .75, .75), ((0, 0, 2.95), .08, .08)], 'panel', (.42, .45, .42), 20, 4); c.box((-1.12, -1.12, .93), (1.12, 1.12, .98), 'panel', G, .01)
    for rz, i in ((0, 3), (90, 0), (180, 1), (270, 2)):
        c.at(rz=rz); [c.box((-.88, -.92, 1.0 + j_ * .105), (.88, -.905, 1.09 + j_ * .105), 'metal', (.5, .52, .5)) for j_ in range(12)] if rz % 180 == 0 else c.face([(-.42, -.93, 1.0), (.42, -.93, 1.0), (.42, -.93, 2.26), (-.42, -.93, 2.26)], 'signs', WHITE, [(i / 4 + .003, .628), (i / 4 + .247, .628), (i / 4 + .247, .997), (i / 4 + .003, .997)])
    c = Chunk('monument'); c.at(); c.box((-2.1, -2.1, 0), (2.1, 2.1, .25), 'concrete', (.86, .85, .82), .03, 'z'); c.box((-1.75, -1.75, .25), (1.75, 1.75, .5), 'concrete', (.9, .89, .86), .03, 'z'); c.box((-1.1, -1.1, .5), (1.1, 1.1, .8), 'concrete', WHITE, .05); c.box((-.95, -.95, .8), (.95, .95, 2.9), 'concrete', (.95, .94, .9), .03); c.box((-1.1, -1.1, 2.9), (1.1, 1.1, 3.15), 'concrete', WHITE, .06); c.box((-.9, -.9, 3.15), (.9, .9, 3.35), 'concrete', (.9,) * 3, .03)
    for rz in (0, 90, 180, 270): c.at(rz=rz); c.box((-.6, -.985, 1.3), (.6, -.94, 2.3), 'dark', (.30, .26, .19), .015)
    B = (.30, .36, .31)   # only the statue's legs are left
    c.at()
    for x in (-.2, .2): c.loft([((x, -.12, 3.35), .13, .24), ((x, -.05, 3.47), .11, .16), ((x, 0, 3.9), .13, .14), ((x * .9, .02, 4.3), .15, .16), ((x * .8, .02, 4.55 + x * .5), .16, .17)], 'dark', (.20, .25, .22), 10, 2.2)
    c.tube([(-.16, .02, 4.4), (-.2, .05, 4.9), (-.05, .1, 5.05)], .018, 'metal', (.5, .3, .2), 5); c.tube([(.16, .02, 4.5), (.22, 0, 4.85)], .018, 'metal', (.5, .3, .2), 5)
    c = Chunk('counter'); c.at(); c.box((-1.36, -.24, 0), (1.36, .24, .98), 'wood', (.95, .84, .70), .01); c.box((-1.4, -.3, .98), (1.4, .3, 1.05), 'wood', (.80, .68, .56), .015); [c.box((x, -.265, .14), (x + .56, -.23, .86), 'wood', (.74, .66, .55), .012) for x in (-1.28, -.62, .06, .72)]
    c = Chunk('shelf'); c.at(); [c.box((x - .03, -.22, 0), (x + .03, .22, 2.0), 'wood', (.92, .82, .68)) for x in (-1.17, 0, 1.17)]; c.box((-1.2, .19, 0), (1.2, .22, 2.0), 'wood', (.8, .72, .6))
    for z in (.1, .55, 1.0, 1.45, 1.93):
        c.box((-1.18, -.22, z), (1.18, .2, z + .03), 'wood', (.95, .84, .7))
    c = Chunk('ceiling_lamp'); c.at(); c.tube([(0, 0, 2.8), (0, 0, 2.35)], .008, 'dark', (.2,) * 3, 4); c.loft([((0, 0, 2.35), .05, .05), ((0, 0, 2.3), .12, .12), ((0, 0, 2.2), .22, .22)], 'metal', (.35, .42, .38), 14, 2, ); c.loft([((0, 0, 2.18), .02, .02), ((0, 0, 2.21), .045, .045), ((0, 0, 2.25), .03, .03)], 'glow', WHITE, 8, 2)
    c = Chunk('fence'); c.at(); c.box((-1, -.2, 0), (1, .2, 3), 'panel', W, .04); c.box((-1, -.24, 0), (1, .24, .35), 'dark', (.45, .47, .5), .02); c.box((-.9, -.225, .6), (.9, .225, 2.5), 'panel', (.80, .82, .84), .03); c.box((-1, -.23, 2.72), (1, .23, 2.76), 'glow', skip='xXzZ')
    c = Chunk('plate'); c.at(); c.box((-.72, -.03, -.19), (.72, 0, .19), 'dark', (.16, .26, .52), .01)

# ---------------------------------------------------------------- the network's hardware, and what hangs on walls
def network():
    c = Chunk('relay'); c.at(); c.box((-.75, -.55, 0), (.75, .55, .14), 'dark', (.4, .42, .44), .02); c.box((-.71, -.51, .14), (.71, .51, 1.98), 'panel', W, .07); c.box((-.75, -.55, 1.9), (.75, .55, 2.0), 'panel', W, .03)
    for s in (-1, 1):
        c.at(rz=0 if s < 0 else 180); c.box((-.45, -.55, 1.58), (.45, -.5, 1.65), 'glow'); c.box((-.58, -.535, .3), (-.04, -.5, 1.42), 'panel', (.80, .82, .84), .012)
        for i in range(8): c.box((.08, -.53, .34 + i * .13), (.58, -.5, .40 + i * .13), 'dark', (.5,) * 3)
    c.at(); c.tube([(0, 0, 2.0), (0, 0, 2.5), (0, 0, 9.0)], [.16, .11, .045], 'panel', W, 14); c.box((-.11, -.11, 9.0), (.11, .11, 9.22), 'glow')
    for z, r in ((5.6, .62), (6.9, .5)):
        for rz in (20, 140, 260): c.at(0, 0, z, rz); c.box((-.17, -r + .12, -.48), (.17, -r + .24, .48), 'panel', W, .05); c.box((-.03, -r + .2, -.05), (.03, 0, .05), 'dark', (.4,) * 3)
    for rz in (45, 135, 225, 315): c.at(rz=rz); c.tube([(.5, 0, 2.0), (.09, 0, 3.4)], .025, 'dark', (.35,) * 3, 6)
    c = Chunk('core'); c.at(); c.box((-2.5, -1.5, 0), (2.5, 1.5, .3), 'dark', (.4, .42, .44), .04); c.box((-2.42, -1.42, .3), (2.42, 1.42, 3.3), 'panel', W, .16); c.box((-2.5, -1.5, 3.1), (2.5, 1.5, 3.4), 'panel', W, .08)
    for z in (.75, 1.7, 2.65): c.box((-2.44, -1.44, z), (2.44, 1.44, z + .07), 'glow', skip='zZ')
    for rz, n, h in ((0, 5, 1.42), (180, 5, 1.42), (90, 3, 2.42), (270, 3, 2.42)):
        c.at(rz=rz)
        for i in range(n): x = (i - (n - 1) / 2) * .9; c.box((x - .36, -h - .05, .95), (x + .36, -h + .02, 1.55), 'panel', (.80, .82, .84), .03); c.box((x - .36, -h - .05, 1.92), (x + .36, -h + .02, 2.5), 'dark', (.5,) * 3, .03)
    c.at(); c.loft([((0, 0, 3.4), 1.15, 1.15), ((0, 0, 4.2), .85, .85), ((0, 0, 7.6), .72, .72), ((0, 0, 8.1), .95, .95), ((0, 0, 8.5), .95, .95), ((0, 0, 8.7), .7, .7)], 'panel', W, 24, 2); [c.tube([(0, 0, z), (0, 0, z + .08)], .80, 'glow', n=24, caps=False) for z in (5.0, 6.2)]
    for rz in (30, 150, 210, 330): c.at(rz=rz); c.tube([(.8, 0, 7.2), (2.0, 0, 6.6), (2.6, 0, 3.0), (2.7, 0, 0)], .07, 'dark', (.3,) * 3, 8)
    c = Chunk('junction'); c.at(); c.box((-.35, -.13, .0), (.35, .15, 1.4), 'panel', W, .03); c.box((-.29, -.15, .1), (.29, -.12, .92), 'panel', (.80, .82, .84), .012); c.box((-.17, -.15, 1.05), (.17, -.12, 1.15), 'glow'); [c.tube([(x, .05, 1.4), (x, .05, 2.78)], .022, 'dark', (.35,) * 3, 6) for x in (-.18, 0, .18)]
    c = Chunk('gantry'); c.at(); c.box((-4.2, -.08, 4.05), (4.2, .08, 4.95), 'panel', W, .03); c.box((-4.1, -.095, 4.09), (4.1, .095, 4.12), 'glow', skip='zZ')
    for s in (-1, 1): c.box((s * 4.1 - .09, -.09, 0), (s * 4.1 + .09, .09, 4.05), 'panel', W, .03); c.box((s * 4.1 - .17, -.17, 0), (s * 4.1 + .17, .17, .1), 'dark', (.4,) * 3, .02)
    c = Chunk('barrier'); c.at(); c.box((-1, -.17, -.14), (1, .17, 3), 'panel', W, .05); c.box((-.94, -.25, -.14), (.94, .25, .42), 'panel', (.80, .82, .84), .06); c.box((-.94, -.25, 2.62), (.94, .25, 2.95), 'panel', (.80, .82, .84), .06); c.box((-1, -.18, .56), (1, .18, .60), 'glow', skip='xXzZ')   # 2 m, repeated
    c = Chunk('supply'); c.at(); G = (.42, .47, .34); c.box((-.72, -.37, .06), (.72, .37, .6), 'metal', G, .02); c.box((-.75, -.4, .6), (.75, .4, .88), 'metal', G, .03)
    for x in (-.5, .5): c.box((x - .04, -.42, .05), (x + .04, .42, .9), 'metal', (.25, .27, .22), .01); c.box((x - .06, -.43, .5), (x + .06, -.38, .7), 'metal', (.6,) * 3, .01)
    [c.tube([(s * .76, -.14, .5), (s * .82, -.12, .42), (s * .82, .12, .42), (s * .76, .14, .5)], .018, 'metal', (.5,) * 3, 6) for s in (-1, 1)]; c.box((-.7, -.3, 0), (-.5, .3, .06), 'wood', (.6,) * 3); c.box((.5, -.3, 0), (.7, .3, .06), 'wood', (.6,) * 3)
    c = Chunk('hatch'); c.at(); c.box((-.75, -.75, 0), (.75, .75, .1), 'concrete', (.8,) * 3, .03); c.tube([(0, 0, .1), (0, 0, .15)], .6, 'metal', (.55, .42, .32), 28); c.tube([(0, 0, .15), (0, 0, .165)], [.5, .48], 'metal', (.45, .36, .3), 28); [c.box((s * .3 - .09, -.02, .16), (s * .3 + .09, .02, .2), 'metal', (.6,) * 3, .008) for s in (-1, 1)]; c.tube([(0, 0, .155), (0, 0, .160)], [.60, .56], 'glow', n=28, caps=False)
    c = Chunk('pod'); c.at()   # the network's hardware, clamped over old windows. Wall at Y = 0, middle at Z = 0
    c.box((-.95, -.12, -1.25), (.95, 0, 1.25), 'dark', (.4, .42, .44), .03); c.box((-.88, -.72, -1.15), (.88, -.1, 1.15), 'panel', W, .13); c.box((-.72, -.77, -.95), (-.12, -.68, .95), 'panel', (.80, .82, .84), .03); c.box((.26, -.74, -.9), (.31, -.71, .9), 'glow')
    for i in range(5): c.box((.44, -.735, -.8 + i * .1), (.74, -.71, -.75 + i * .1), 'dark', (.5,) * 3)
    for x, dx, dz in ((-.6, -1.5, -1.9), (-.3, -1.3, -2.2), (.5, 1.7, -1.7), (.7, 1.9, -1.5)): c.tube([(x, -.3, -1.1), (x, -.22, -1.45), (x + dx * .4, -.13, dz), (x + dx, -.10, dz + .1), (x + dx * 1.7, -.06, dz + .35)], .035, 'dark', (.22,) * 3, 6)
    for z in (-.9, .9): c.box((-1.2, -.08, z - .06), (1.2, 0, z + .06), 'metal', (.5,) * 3, .01)
    c = Chunk('lamp'); c.at(); T = (.24, .27, .26); c.box((-.09, -.05, -.25), (.09, 0, .25), 'metal', T, .01); c.tube([(0, 0, .1), (0, -.5, .32), (0, -1.25, .36)], .032, 'metal', T, 8); c.box((-.13, -1.75, .28), (.13, -1.1, .38), 'metal', T, .03); c.box((-.09, -1.68, .262), (.09, -1.18, .285), 'dark', (.8,) * 3)
    for i in range(4): c = Chunk(f'poster{i}'); c.at(); c.face([(-.43, -.02, 0), (.43, -.02, 0), (.43, -.02, 1.29), (-.43, -.02, 1.29)], 'signs', WHITE, [(i / 4 + .003, .628), (i / 4 + .247, .628), (i / 4 + .247, .997), (i / 4 + .003, .997)])
    c = Chunk('graffiti'); c.at(); c.face([(-1.7, -.03, 0), (1.7, -.03, 0), (1.7, -.03, .85), (-1.7, -.03, .85)], 'graffiti', WHITE, [(0, 0), (1, 0), (1, 1), (0, 1)])
    c = Chunk('wires')   # spans 12 m, drawn between rooftops
    for y, z, sag in ((-.6, 0, .7), (.1, .3, .9), (.7, -.1, .6)): c.at(); c.tube([Vector((-6 + 12 * t, y + .4 * t, z - sag * 4 * t * (1 - t))) for t in np.linspace(0, 1, 11)], .014, 'dark', (.12,) * 3, 4, False)
    for k in range(3):
        c = Chunk(f'debris{k}')
        for i in range(16): c.at(R.normal(0, .5), R.normal(0, .3), .02, R.uniform(0, 360), R.uniform(-25, 25), R.uniform(-25, 25)); s = R.uniform(.02, .09); c.box((-s, -s * .7, -s * .5), (s, s * .6, s * .5), ('concrete', 'brick', 'plaster')[(i + k) % 3], WHITE, s * .2)
        for i in range(2): c.at(R.uniform(-1, 1), R.uniform(-.7, .7), .012, R.uniform(0, 360)); a = R.uniform(.09, .16); c.face([(-a, -a * 1.35, 0), (a, -a * 1.35, .02), (a, a * 1.35, 0), (-a, a * 1.35, .025)], 'plaster', (.85, .83, .76))

# ---------------------------------------------------------------- ground and skyline, in map coordinates (Y = -Godot z)
K = .12   # roads lie this far below the pavement
PAVED = ((-27, -8, 27, -6.2), (3.5, 4.4, 18.3, 40.8), (-18.3, 4.4, -3.5, 40.8), (3.5, 59.2, 18.3, 94.8), (-18.3, 59.2, -3.5, 94.8), (-18.3, 44.4, 18.3, 55.6), (25, 4.4, 27, 94.8), (-27, 4.4, -25, 94.8), (-27, 97.4, 27, 114))   # x0, y0, x1, y1
def ground():
    c = Chunk('ground'); c.at(); s_ = lambda a, b: [a + (b - a) * i / max(1, round((b - a) / 4)) for i in range(max(1, round((b - a) / 4)) + 1)]
    def area(x0, x1, y0, y1, m, t=WHITE, z=0.):
        xs, ys = s_(x0, x1), s_(y0, y1); [c.quad((a, p, z), (b, p, z), (b, q, z), (a, q, z), m, t) for a, b in zip(xs, xs[1:]) for p, q in zip(ys, ys[1:])]
    area(-27, 27, -6.2, 4.4, 'setts', z=-K); area(-3.5, 3.5, 4.4, 40.8, 'setts', z=-K); area(-3.5, 3.5, 59.2, 94.8, 'setts', z=-K); area(-27, 27, 94.8, 97.4, 'setts', z=-K)
    for y0, y1 in ((40.8, 44.4), (55.6, 59.2)): area(-18.3, 18.3, y0, y1, 'setts', z=-K)
    for k in (-1, 1): area(*sorted((k * 18.3, k * 25)), 4.4, 94.8, 'setts', z=-K)
    for i, (x0, y0, x1, y1) in enumerate(PAVED):
        e = .28   # kerb stones round every pavement
        if 1 <= i <= 4:
            b0, b1 = (6, 40) if y0 < 50 else (60, 94); s1 = 1 if x0 > 0 else -1; f = lambda a, b, *r_: area(*sorted((s1 * a, s1 * b)), *r_)
            f(3.5 + e, 6.2, b0, b1, 'slabs'); f(6.2, 16.9, b0, b1, 'concrete', (.95, .90, .84)); f(16.9, 18.3 - e, b0, b1, 'slabs'); f(3.5 + e, 18.3 - e, y0 + e, b0, 'slabs'); f(3.5 + e, 18.3 - e, b1, y1 - e, 'slabs')
        elif i == 8: area(x0, x1, y0, y1, 'concrete', (.95, .97, 1.))
        else: area(max(x0 + e, -27) if x0 > -26 else x0, x1 - e if x1 < 26 else x1, y0 + e if i not in (0,) else y0, y1 - e if i != 8 else y1, 'slabs', (.96, .95, .92) if i == 5 else WHITE)
        for lon, a, b, o in ((1, x0, x1, y0), (1, x0, x1, y1 - e), (0, y0 + e, y1 - e, x0), (0, y0 + e, y1 - e, x1 - e)):
            if i == 8 or (not lon and abs(o) > 26) or (i == 0 and o < -7): continue
            p = a
            while p < b - .1: q = min(p + 1.1, b); t = .84 + .16 * R.random(); c.box((p + .005, o, -K - .02) if lon else (o, p + .005, -K - .02), (q - .005, o + e, .006) if lon else (o + e, q - .005, .006), 'concrete', (t,) * 3, 0, 'z'); p = q
    for y0, y1, x0, x1 in ((97.4, 97.4, -27, 27),): c.quad((x0, y0, -K), (x1, y0, -K), (x1, y1, 0), (x0, y1, 0), 'concrete')
    for x in (-13, -6.5, 6.5, 13): c.box((x - .05, 98.5, -.05), (x + .05, 112, .012), 'panel', W, skip='z')
    for x, y in ((1.0, 13), (-21, 24), (21.5, 33), (-.6, 71), (21, 84), (-21.4, 66), (5, 42.5)): c.tube([(x, y, -K - .05), (x, y, -K + .012)], .36, 'metal', (.3, .29, .28), 24)
    for k in (-1, 1):
        for y in (9, 21, 33, 63, 75, 87): c.box((k * 3.2 - .15, y, -K - .05), (k * 3.2 + .15, y + .5, -K + .010), 'dark', (.3,) * 3); c.box((k * 18.6 - .15, y + 2, -K - .05), (k * 18.6 + .15, y + 2.5, -K + .010), 'dark', (.3,) * 3)
    for k in (-1, 1):   # the streets that lead on out of the district
        for y0, y1 in ((-6.2, 4.4), (43.6, 54.2)): area(*sorted((k * 27, k * 66)), y0 + 1.6, y1 - 1.6, 'setts', z=-K); area(*sorted((k * 26, k * 66)), y0 - .8, y0 + 1.6, 'slabs'); area(*sorted((k * 26, k * 66)), y1 - 1.6, y1 + .8, 'slabs')
        area(*sorted((k * 25, k * 27)), 43.6, 54.2, 'slabs', z=.004)
def skyline():
    c = Chunk('machine'); y = 113.6
    def fin(x0, x1, b0, b1, y0, y1, h):
        a = [(x0, y0, 0), (x1, y0, 0), (x1, y1, 0), (x0, y1, 0)]; b = [(b0, y0 + 1.1, h), (b1, y0 + 1.1, h * .94), (b1, y1, h * .94), (b0, y1, h)]
        for i in range(4): j = (i + 1) % 4; c.quad(a[i], a[j], b[j], b[i], 'panel', W)
        c.quad(*b, 'panel', W)
    fin(-10.5, -4.4, -9.4, -6.4, y, y + 5, 36); fin(4.4, 10.5, 6.0, 9.4, y, y + 5, 30); fin(-20, -14.5, -19, -16.5, y + .4, y + 5, 24); fin(14.5, 20, 16.0, 19, y + .4, y + 5, 27)
    c.box((-27, y - .55, 0), (27, y + 1.5, 7.6), 'panel', W, .2)
    for i in range(27): x = -26.5 + i * 2; c.box((x - .9, y - .62, .1), (x + .9, y - .5, 5.2), 'panel', (.80, .82, .84), .05)
    c.box((-26.5, y - .60, 5.6), (26.5, y - .53, 5.7), 'glow'); c.box((-.9, y - .8, 5.9), (.9, y - .5, 7.3), 'dark', (.3,) * 3, .16); c.tube([(0, y - .84, 6.6), (0, y - .78, 6.6)], .38, 'glow', n=24)
    for x, h, k in ((-4.42, 27, -6.0), (4.42, 23, 5.66)): a, b = Vector((x - .06, y - .012, 7.7)), Vector((k, y + .8, h)); c.quad(a, a + Vector((.12, 0, 0)), b + Vector((.12, 0, 0)), b, 'glow')
    s = Chunk('far'); cx, cy = -7, 420; rings = [(0, 30), (60, 20), (150, 13), (240, 9), (330, 3), (380, .5)]
    for (h0, r0), (h1, r1) in zip(rings, rings[1:]):
        for k in range(6): a, b = k * math.pi / 3 + .3, (k + 1) * math.pi / 3 + .3; s.quad((cx + r0 * math.cos(a), cy + r0 * math.sin(a) * .5, h0), (cx + r0 * math.cos(b), cy + r0 * math.sin(b) * .5, h0), (cx + r1 * math.cos(b), cy + r1 * math.sin(b) * .5, h1), (cx + r1 * math.cos(a), cy + r1 * math.sin(a) * .5, h1), 'panel', W)
    def flats(x, y, w, d, h, tint, fh=3.):
        """A distant block of flats. Only the sides that face the district have windows."""
        s.at(); s.box((x - w, y - d, 0), (x + w, y + d, h), 'plaster', tint, skip='z'); s.box((x - w - .3, y - d - .3, h), (x + w + .3, y + d + .3, h + .7), 'concrete', (.7,) * 3, skip='z'); s.box((x - 2, y - 1.5, h + .7), (x + 2, y + 1.5, h + 3), 'brick', (.8,) * 3, skip='z')
        for ax in (0, 1):
            L_, o = (d, (x - w - .04) if x > 0 else (x + w + .04)) if ax == 0 else (w, (y - d - .04) if y > 53 else (y + d + .04)); n = int(L_ * 2 / 3.1); sg = (-1 if x > 0 else 1) if ax == 0 else (-1 if y > 53 else 1)
            for i in range(n):
                u = (y if ax == 0 else x) - L_ + (i + .5) * 2 * L_ / n
                for j in range(int(9 / fh), int(h / fh)):
                    z = j * fh + .9; q = [(u - .75, z), (u + .75, z), (u + .75, z + 1.5), (u - .75, z + 1.5)]; q = [(o, a_, b_) if ax == 0 else (a_, o, b_) for a_, b_ in q]; rev = (ax == 0 and sg < 0) or (ax == 1 and sg > 0); s.face(q[::-1] if rev else q, 'dark', (.45, .5, .55) if R.random() < .85 else (1.3, 1.1, .8))
    T = ((.62, .60, .57), (.70, .62, .50), (.56, .60, .60), (.66, .56, .50))
    for i, (x, y_, w, d, h) in enumerate(((-52, 26, 6, 12, 27), (-60, 70, 7, 15, 33), (-48, 98, 6, 9, 24), (54, 30, 6, 13, 30), (62, 74, 8, 12, 39), (50, 100, 6, 10, 27), (-24, -34, 13, 6, 30), (16, -40, 15, 6, 24), (48, -28, 7, 10, 33), (-56, -24, 8, 10, 24), (-88, 48, 8, 18, 42), (92, 50, 8, 18, 45), (-40, 150, 12, 7, 33), (44, 156, 14, 7, 36))): flats(x, y_, w, d, h, T[i % 4])
    for i in range(34): a = R.uniform(0, math.pi * 2); d = R.uniform(120, 230); x, yy = math.cos(a) * d * .9, 53 + math.sin(a) * d; w = R.uniform(8, 18); h = R.uniform(12, 24) + (d - 95) * .06; s.box((x - w, yy - w * .7, -1), (x + w, yy + w * .7, h), 'plaster', T[i % 4], skip='z')
    # An old church the network has not bothered to remove
    x, y_ = -46, 124; s.at(); s.box((x - 4, y_ - 4, 0), (x + 4, y_ + 4, 34), 'brick', (.9, .86, .8), skip='z'); s.box((x - 4.5, y_ - 4.5, 26), (x + 4.5, y_ + 4.5, 27), 'concrete', (.8,) * 3); s.loft([((x, y_, 34), 4.4, 4.4), ((x, y_, 37), 3.4, 3.4), ((x, y_, 41), 1.2, 1.2), ((x, y_, 52), .1, .1)], 'metal', (.36, .48, .42), 8, 2)
    # A tower crane, still working for someone
    x, y_ = 70, 128; s.box((x - .8, y_ - .8, 0), (x + .8, y_ + .8, 52), 'metal', (.62, .50, .24), skip='z'); s.box((x - 38, y_ - .6, 50), (x + 13, y_ + .6, 51.4), 'metal', (.62, .50, .24)); s.box((x + 9, y_ - 1, 47.5), (x + 12.5, y_ + 1, 50), 'concrete', (.6,) * 3); s.box((x - 27.05, y_ - .05, 26), (x - 26.95, y_ + .05, 50), 'dark', (.2,) * 3)

# ---------------------------------------------------------------- what fills the shops, and small things that move
# Shop pieces are laid out for a whole room: X runs from the front window (-5.2) to the back wall (5.2), and Y is along the street with the front door at -Y.
# Nothing here stands on the floor, so nobody can walk through it. It hangs on walls or lies on the counter and shelf, which are solid in the game.
def loaf(c, x, y, z, rz, L=.15, t=1.):
    c.at(x, y, z, rz); T = (.66 * t, .43 * t, .22 * t); c.loft([((0, 0, 0), L * .9, .05), ((0, 0, .04), L, .068), ((0, 0, .085), L * .82, .05), ((0, 0, .105), L * .4, .015)], 'cloth', T, 8, 2.2, False); c.at()
def tins(c, x, y0, y1, z, kinds, fill, h=1.):
    """A row of goods along Y, with gaps where things were taken."""
    y = y0
    while y < y1 - .08:
        t = kinds[int(R.integers(0, len(kinds)))]; w = R.uniform(.05, .085)
        if R.random() < fill:
            if R.random() < .55: c.tube([(x, y + w / 2, z), (x, y + w / 2, z + h * R.uniform(.10, .17))], w * .46, 'plaster', t, 7)
            else: c.box((x - .05, y, z), (x + .05, y + w, z + h * R.uniform(.09, .2)), 'plaster', t)
        y += w + R.uniform(.005, .05)
def till(c, y):
    c.box((-1.36, y - .21, 1.05), (-1.0, y + .21, 1.2), 'metal', (.52, .54, .50), .025); c.box((-1.2, y - .19, 1.2), (-1.0, y + .19, 1.42), 'metal', (.46, .48, .45), .03); c.box((-1.215, y - .13, 1.31), (-1.19, y + .13, 1.38), 'dark', (.2,) * 3)
    for i in range(3):
        for j in range(5): c.box((-1.33 + i * .04, y - .12 + j * .05, 1.2), (-1.305 + i * .04, y - .09 + j * .05, 1.215), 'plaster', (.85, .82, .74))
def scales(c, y):
    c.box((-1.34, y - .16, 1.05), (-1.06, y + .16, 1.12), 'metal', (.7, .68, .62), .02); c.tube([(-1.2, y, 1.12), (-1.2, y, 1.18)], .03, 'metal', (.6,) * 3, 8); c.tube([(-1.2, y, 1.18), (-1.2, y, 1.2)], [.10, .15], 'metal', (.85, .84, .8), 14); c.tube([(-1.04, y, 1.12), (-1.04, y, 1.3)], .025, 'metal', (.6,) * 3, 6); c.tube([(-1.075, y, 1.36), (-1.025, y, 1.36)], .11, 'plaster', (.88, .86, .8), 16)
def rail(c, x, ys, z):
    c.box((x, min(ys) - .15, z), (x + .03, max(ys) + .15, z + .1), 'wood', (.6, .54, .46)); [c.tube([(x + .03, y, z + .03), (x + .1, y, z + .03), (x + .11, y, z + .07)], .009, 'metal', (.5,) * 3, 5) for y in ys]
def coat(c, x, y, z, t, L=.95):
    c.at(x, y, z); c.loft([((.075, 0, -L), .055, .20), ((.07, 0, -L * .55), .055, .17), ((.075, 0, -.12), .06, .20), ((.06, 0, .0), .035, .06)], 'cloth', t, 10, 2.4); [c.tube([(.075, s * .17, -.1), (.08, s * .22, -.38), (.085, s * .215, -.66)], [.05, .048, .04], 'cloth', tuple(v * .93 for v in t), 7) for s in (-1, 1)]; c.at()
def shops():
    WD = (.72, .62, .50)
    def common(c, board):
        c.box((1.0, 2.75, 2.06), (1.05, 5.05, 2.68), 'panel' if board else 'wood', W if board else (.5, .42, .34), .01); c.box((.985, 2.80, 2.11), (1.0, 5.0, 2.63), 'dark', (.10, .12, .13) if board else (.13, .19, .16))
        for y in (-5.25, 5.25): c.tube([(-5.15, y, 2.7), (1.0, y, 2.7)], .022, 'metal', (.62, .6, .56), 6)
        c.tube([(-2.6, 0, 2.75), (-2.6, 5.2, 2.75)], .012, 'dark', (.35,) * 3, 5); c.tube([(-4.0, 5.33, 2.7), (-4.0, 5.33, 1.35)], .012, 'dark', (.35,) * 3, 5); c.box((-4.06, 5.32, 1.22), (-3.94, 5.36, 1.36), 'plaster', (.85, .83, .78), .008)   # wiring down to a light switch
        c.tube([(-.6, -5.36, 2.15), (-.6, -5.32, 2.15)], .17, 'dark', (.25,) * 3, 20); c.tube([(-.6, -5.325, 2.15), (-.6, -5.312, 2.15)], .15, 'plaster', (.92, .9, .84), 20)   # a clock
        for a, l in ((150, .085), (20, .125)): r_ = math.radians(a); c.face([(-.6 + math.cos(r_ + 1.57) * .008, -5.309, 2.15 + math.sin(r_ + 1.57) * .008), (-.6 - math.cos(r_ + 1.57) * .008, -5.309, 2.15 - math.sin(r_ + 1.57) * .008), (-.6 + math.cos(r_) * l, -5.309, 2.15 + math.sin(r_) * l)][::-1], 'dark', (.1,) * 3); c.face([(-.6 + math.cos(r_ + 1.57) * .008, -5.309, 2.15 + math.sin(r_ + 1.57) * .008), (-.6 - math.cos(r_ + 1.57) * .008, -5.309, 2.15 - math.sin(r_ + 1.57) * .008), (-.6 + math.cos(r_) * l, -5.309, 2.15 + math.sin(r_) * l)], 'dark', (.1,) * 3)
        till(c, 1.72)
    c = Chunk('fit0'); c.at(); common(c, False); scales(c, 2.45)
    for k, z in enumerate((.13, .58, 1.03, 1.48)):   # what is left on the shelf behind the counter
        for y in (3.0, 3.45, 4.15, 4.65):
            if R.random() < .7: c.box((.62, y - .2, z), (.98, y + .2, z + .05), 'wood', (.8, .66, .46), .01); [loaf(c, .72 + .15 * i, y + R.uniform(-.03, .03), z + .05, 90 + R.uniform(-9, 9), .15, R.uniform(.8, 1.1)) for i in range(2) if R.random() < (.35, .45, .6, .7)[k]]
    c.box((-1.4, 3.0, 1.05), (-1.02, 3.55, 1.12), 'wood', (.8, .66, .46), .012); [loaf(c, -1.3 + .1 * i, 3.28 + R.uniform(-.04, .04), 1.12, 90 + R.uniform(-12, 12), .16, R.uniform(.85, 1.1)) for i in range(3)]
    c.box((-1.3, 3.68, 1.05), (-1.1, 3.98, 1.25), 'wood', (.62, .44, .30), .02); c.tube([(-1.315, 3.77, 1.15), (-1.298, 3.77, 1.15)], .065, 'cloth', (.62, .56, .44), 12); c.box((-1.31, 3.87, 1.09), (-1.298, 3.96, 1.21), 'plaster', (.86, .78, .55)); c.tube([(-1.12, 3.95, 1.25), (-1.12, 3.8, 1.72)], .004, 'metal', (.8,) * 3, 4)   # the radio
    for y in (-1.75, -3.35, -4.95): c.box((.86, y - .02, 1.15), (1.05, y + .02, 2.3), 'wood', WD)
    for z in (1.2, 1.6, 2.0):   # bread racks on the wall
        c.box((.86, -4.95, z), (1.05, -1.75, z + .025), 'wood', WD); c.box((.855, -4.95, z + .025), (.87, -1.75, z + .07), 'wood', (.6, .5, .4))
        for i in range(9):
            if R.random() < .42: loaf(c, .965, -4.75 + i * .35, z + .025, 90, .15, R.uniform(.8, 1.1))
    for x, L in ((-.95, 1.35), (-.55, 1.2)): c.tube([(x, 5.31, 2.05), (x, 5.31, 2.05 - L)], .014, 'wood', (.8, .7, .55), 6); c.box((x - .12, 5.30, 2.05 - L - .3), (x + .12, 5.32, 2.05 - L), 'wood', (.8, .68, .5), .008)   # oven peels
    c.tube([(-.1, 5.35, 1.75), (-.1, 5.27, 1.75)], .19, 'metal', (.66, .64, .6), 18); c.at(0, -5.34, 0, 90); coat(c, 0, 0, 0, (1, 1, 1)) if 0 else None; c.at()
    c.at(0, 0, 0); c.box((.05, -5.36, 1.68), (.75, -5.33, 1.78), 'wood', (.6, .54, .46))
    for x, t in ((.2, (.86, .84, .78)), (.58, (.42, .45, .48))): c.at(x, -5.35, 1.7); c.loft([((0, .05, -.85), .19, .035), ((0, .05, -.4), .16, .035), ((0, .05, -.1), .12, .035), ((0, .04, .03), .03, .02)], 'cloth', t, 8, 2.6); c.at()
    c = Chunk('fit1'); c.at(); common(c, True); scales(c, 3.55); P = [(.92, .92, .88), (.30, .52, .40), (.55, .33, .16), (.36, .50, .62), (.92, .88, .70)]
    c.box((.98, 2.80, 2.06), (.985, 5.0, 2.075), 'glow', skip='xXyYzZ'[1:2])
    for z, f in ((.13, .35), (.58, .45), (1.03, .6), (1.48, .7)): tins(c, .74, 2.78, 5.0, z, P, f); tins(c, .88, 2.78, 5.0, z, P, f * .6)
    c.box((.84, -5.0, 1.1), (1.05, -1.7, 2.2), 'panel', (.92, .93, .9), .015, 'x'); c.quad((1.03, -5.0, 1.1), (1.03, -5.0, 2.2), (1.03, -1.7, 2.2), (1.03, -1.7, 1.1), 'panel', (.7, .72, .7))   # the medicine cabinet
    for z in (1.12, 1.47, 1.82): c.box((.85, -4.98, z), (1.04, -1.72, z + .02), 'panel', (.86, .88, .85)); tins(c, .94, -4.93, -1.78, z + .02, P, .55, .9)
    for y in (-4.98, -3.35, -1.72): c.box((.835, y - .025, 1.1), (.86, y + .025, 2.2), 'panel', W)
    c.box((.99, -3.55, 2.27), (1.05, -3.15, 2.67), 'panel', W, .01); c.box((.975, -3.40, 2.31), (1.0, -3.30, 2.63), 'plaster', (.16, .46, .28)); c.box((.975, -3.51, 2.42), (1.0, -3.19, 2.52), 'plaster', (.16, .46, .28))
    c.box((-1.02, 5.33, 1.2), (-.42, 5.36, 2.2), 'plaster', (.94, .93, .9))   # an eye chart
    for i, (n, h) in enumerate(((1, .15), (2, .11), (3, .08), (4, .06), (5, .045), (6, .032))):
        for j in range(n): x = -.72 + (j - (n - 1) / 2) * h * 1.7; z = 2.08 - [0, .22, .38, .5, .6, .68][i]; c.box((x - h / 2, 5.322, z - h), (x + h / 2, 5.331, z - h * .78), 'dark', (.12,) * 3); c.box((x - h * .11, 5.322, z - h), (x + h * .11, 5.331, z), 'dark', (.12,) * 3)
    c.box((-.2, 5.20, 1.5), (.25, 5.36, 1.95), 'panel', W, .02); c.box((-.02, 5.19, 1.6), (.07, 5.205, 1.85), 'plaster', (.16, .46, .28)); c.box((-.10, 5.19, 1.68), (.15, 5.205, 1.77), 'plaster', (.16, .46, .28))
    c.tube([(-1.2, 2.4, 1.05), (-1.2, 2.4, 1.07), (-1.2, 2.4, 1.17)], [.05, .045, .08], 'plaster', (.9, .89, .84), 12); c.tube([(-1.2, 2.4, 1.09), (-1.14, 2.46, 1.25)], [.022, .012], 'plaster', (.9, .89, .84), 7); tins(c, -1.1, 2.75, 3.25, 1.05, P, .8)
    c.box((-1.38, 2.7, 1.05), (-1.18, 3.0, 1.075), 'plaster', (.86, .84, .76)); c.box((-1.3, 3.85, 1.05), (-1.12, 3.98, 1.5), 'panel', W, .02); c.box((-1.31, 3.87, 1.30), (-1.295, 3.96, 1.42), 'glow')   # the network's ticket machine
    c = Chunk('store'); c.at(); rail(c, 1.35, (-2.4, -2.9, -3.4, -3.9), 1.7); coat(c, 1.36, -2.4, 1.74, (.34, .36, .30)); coat(c, 1.36, -3.4, 1.74, (.44, .34, .26), .8)
    c.box((1.35, 2.2, 1.5), (1.54, 4.9, 1.53), 'wood', WD); tins(c, 1.45, 2.25, 4.85, 1.53, [(.6, .56, .48), (.42, .2, .16), (.3, .38, .36)], .6, 1.2); [c.box((1.35, y - .015, 1.3), (1.5, y + .015, 1.5), 'wood', WD) for y in (2.5, 4.6)]
    for z in (1.98, 2.36):
        c.box((1.9, -5.36, z), (4.9, -5.17, z + .03), 'wood', WD); x = 1.95
        while x < 4.75: w = R.uniform(.08, .2); t = [(.72, .66, .55), (.45, .24, .18), (.34, .42, .38), (.8, .76, .68)][int(R.integers(0, 4))]; (c.box((x, -5.33, z + .03), (x + w, -5.2, z + R.uniform(.12, .26)), 'plaster', t) if R.random() < .5 else c.tube([(x + .06, -5.265, z + .03), (x + .06, -5.265, z + .2)], .055, 'metal', t, 8)) if R.random() < .7 else None; x += w + R.uniform(.02, .12)
    c.box((5.08, -2.98, 1.35), (5.2, -2.55, 1.95), 'metal', (.6, .62, .58), .015); c.box((5.065, -2.93, 1.4), (5.085, -2.6, 1.9), 'metal', (.68, .70, .66)); [c.tube([(5.17, y, 1.95), (5.17, y, 2.76)], .014, 'dark', (.35,) * 3, 5) for y in (-2.88, -2.76, -2.64)]   # the fuse box
    c.tube([(1.42, -5.0, .02), (1.38, -5.0, 1.45)], .013, 'wood', (.78, .66, .5), 6); c.box((1.37, -5.13, .0), (1.44, -4.87, .2), 'cloth', (.66, .56, .36), .02); [c.tube([(1.4, y, z), (5.15, y, z)], r, 'metal', t, 7) for y, z, r, t in ((5.28, 2.62, .035, (.55, .34, .24)), (5.29, 2.5, .022, (.6, .6, .56)))]
    for k, (A, B) in enumerate((((.86, .82, .72), (.46, .20, .16)), ((.86, .88, .84), (.36, .46, .42)))):   # shop floors
        c = Chunk(f'tiles{k}'); c.at(); nx, ny = 13, 22; dx, dy = 6.24 / nx, 10.72 / ny
        for i in range(nx):
            for j in range(ny):
                if R.random() < .035: continue
                s = R.uniform(.82, 1.02); a, b = -5.2 + i * dx, -5.36 + j * dy; c.quad((a, b, .008), (a + dx, b, .008), (a + dx, b + dy, .008), (a, b + dy, .008), 'plaster', tuple(v * s for v in (A, B)[(i + j) % 2]))
        for i in range(9): c.at(R.uniform(-4.4, .4), R.uniform(-4.6, .6), .013, R.uniform(0, 360)); a = R.uniform(.07, .14); c.face([(-a, -a * 1.35, 0), (a, -a * 1.35, .012), (a, a * 1.35, 0), (-a, a * 1.35, .016)], 'plaster', ((.62, .5, .34), (.86, .84, .78))[int(R.integers(0, 2))])
    for k in range(2):   # washing left out on a line across a back street, 9 m between the walls
        c = Chunk(f'washing{k}'); c.at(); s_ = lambda x: -.16 * (1 - (x / 4.5) ** 2); c.tube([(x, 0, s_(x)) for x in np.linspace(-4.5, 4.5, 9)], .007, 'dark', (.6,) * 3, 4, False); x = -3.6 + k * .4
        def cloth(q, t): c.face(q, 'cloth', t); c.face([(a, b + .006, d) for a, b, d in q[::-1]], 'cloth', t)
        while x < 3.0:
            t = [(.84, .82, .76), (.50, .58, .66), (.70, .36, .30), (.80, .74, .56), (.44, .48, .42)][int(R.integers(0, 5))]; kind = int(R.integers(0, 3)); w = (1.3, .5, .42)[kind]; L = (1.35, .62, .85)[kind]
            for i in range(4):
                a, b = i / 4, (i + 1) / 4; z = s_(x + w / 2)
                if kind == 2: [cloth([(x + o, 0, z - L * b), (x + o + .17, 0, z - L * b), (x + o + .17, 0, z - L * a), (x + o, 0, z - L * a)], t) for o in ((0, .2) if i else (0, .185))]   # trousers
                else: cloth([(x, 0, z - L * b), (x + w, 0, z - L * b), (x + w, 0, z - L * a), (x, 0, z - L * a)], t)
                if kind == 1 and i == 0: [cloth([(x + o, 0, z - .3), (x + o + .16, 0, z - .24), (x + o + .16, 0, z), (x + o, 0, z)] if o < 0 else [(x + o, 0, z - .24), (x + o + .16, 0, z - .3), (x + o + .16, 0, z), (x + o, 0, z)], t) for o in (-.16, w)]   # shirt sleeves
            x += w + R.uniform(.3, .9)
    c = Chunk('pigeon'); c.at(); G = (.40, .43, .48)   # flies towards +Y; wings are everything further out than 7 cm
    y_ = (0, 1, 0); c.loft([((0, -.17, .085), .035, .008, y_), ((0, -.09, .095), .045, .03, y_), ((0, 0, .10), .06, .052, y_), ((0, .07, .115), .048, .045, y_)], 'cloth', G, 8, 2, True); c.loft([((0, .07, .12), .042, .04, y_), ((0, .105, .16), .026, .028, y_), ((0, .125, .185), .026, .026, y_), ((0, .15, .185), .012, .012, y_), ((0, .172, .178), .004, .004, y_)], 'cloth', (.24, .32, .32), 7, 2, False)
    for s in (-1, 1):
        q = [(s * .05, -.09, .135), (s * .05, .07, .135), (s * .19, .085, .135), (s * .19, -.05, .135)]; c.face(q if s < 0 else q[::-1], 'cloth', (.52, .54, .58)); q = [(s * .19, -.05, .135), (s * .19, .085, .135), (s * .33, .03, .135), (s * .32, -.03, .135)]; c.face(q if s < 0 else q[::-1], 'cloth', (.24, .25, .28)); c.tube([(s * .02, -.01, .07), (s * .022, 0, 0)], .005, 'cloth', (.6, .3, .25), 3, False)

def mirror(name):
    """A copy flipped left to right, for pieces that are not symmetrical."""
    a = st.CHUNKS[name]; b = Chunk(name + '_m'); b.v = []; b.f = a.f; b.m = a.m; b.sm = a.sm; b.c = []; b.uv = []
    for r in a.f: q = list(r)[::-1]; b.v += [Vector((-a.v[i].x, a.v[i].y, a.v[i].z)) for i in q]; b.c += [a.c[i] for i in q]; b.uv += [a.uv[i] for i in q]

FLAT = ('ground', 'far', 'machine', 'wires', 'graffiti', 'poster0', 'poster1', 'poster2', 'poster3', 'tiles0', 'tiles1', 'washing0', 'washing1', 'pigeon')   # no baked shadow
SHOP = ('fit0', 'fit1', 'store', 'fit0_m', 'fit1_m', 'store_m')
WALLS = ('tall0', 'tall1', 'tall2', 'low0t', 'low1t', *[f'{r}{e}' for r in ('row0', 'row1', 'row2', 'row3', 'shop0', 'shop1') for e in ('', '_end', '_party')])
def main():
    for d in (OUT, BUILD): os.makedirs(d, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True); S = bpy.context.scene; st.TILE['cloth'] = .8; st.MATS.append('cloth'); st.materials()
    terraces(); st.CHUNKS['low0t'] = st.CHUNKS.pop('low0'); st.CHUNKS['low0t'].name = 'low0t'; st.CHUNKS['low1t'] = st.CHUNKS.pop('low1'); st.CHUNKS['low1t'].name = 'low1t'
    towers(); house_parts(); pieces(); town(); network(); ground(); skyline(); [mirror(n) for n in ('corner', 'pillars', 'crates')]; shops(); [mirror(n) for n in SHOP[:3]]
    obs = {n: k.build() for n, k in st.CHUNKS.items()}; tris = {n: sum(len(p.vertices) - 2 for p in o.data.polygons) for n, o in obs.items()}; print('TRIS', tris, 'SURFACES', {n: len(o.data.materials) for n, o in obs.items()})
    p = (bpy.ops.preferences.addon_enable(module='cycles'), bpy.context.preferences.addons['cycles'].preferences)[1]; p.compute_device_type = 'METAL'; p.get_devices(); [setattr(d, 'use', d.type == 'METAL') for d in p.devices]
    S.render.engine = 'CYCLES'; S.cycles.device = 'GPU'
    # Spread the models out on a floor so that each only shades itself and its own patch of ground
    me = bpy.data.meshes.new('floor'); me.from_pydata([(-400, -400, -.004), (400, -400, -.004), (400, 400, -.004), (-400, 400, -.004)], [], [(0, 1, 2, 3)]); fl = bpy.data.objects.new('floor', me); S.collection.objects.link(fl)
    kit = [n for n in obs if n not in FLAT]
    for i, n in enumerate(kit): obs[n].location = ((i % 7 - 3) * 24, (i // 7 - 3) * 24, 0)
    for n in FLAT: obs[n].hide_render = True
    if MODE == 'shops':
        fl.hide_render = True; bg = st.sky(); S.cycles.samples = 24; S.cycles.use_denoising = True; S.render.resolution_x, S.render.resolution_y = 1000, 620; S.view_settings.view_transform = 'AgX'; small = ['fit0', 'fit1', 'store', 'washing0', 'pigeon', 'tiles0', 'tiles1']
        for n in obs: obs[n].hide_render = n not in small
        for n, x in (('fit0', 0), ('tiles0', 0), ('fit1', 30), ('tiles1', 30), ('store', 60), ('washing0', 90), ('pigeon', 120)): obs[n].location = (x, 0, 0)
        d = bpy.data.cameras.new('c'); d.lens = 20; o = bpy.data.objects.new('c', d); S.collection.objects.link(o); S.camera = o
        for i, (a, b, l) in enumerate((((-5, 0, 1.7), (1, 2.2, 1.4), 20), ((-4.5, 0, 1.7), (1, -2.6, 1.5), 20), ((25, 0, 1.7), (31, 2.2, 1.4), 20), ((25.5, 0, 1.7), (31, -2.6, 1.5), 20), ((63.5, 1.5, 1.7), (61.5, -4, 1.5), 18), ((90, -8, -1.5), (90, 0, -.5), 28), ((120.7, .7, .45), (120, 0, .1), 40))): d.lens = l; o.location = a; o.rotation_euler = (Vector(b) - Vector(a)).to_track_quat('-Z', 'Y').to_euler(); S.render.filepath = f'{BUILD}/shop{i}.png'; bpy.ops.render.render(write_still=True)
        return
    if MODE == 'preview':
        bg = st.sky(); L_ = bpy.data.lights.new('sun', 'SUN'); L_.color = (1, .80, .57); L_.energy = 9; sun = bpy.data.objects.new('sun', L_); S.collection.objects.link(sun); sun.rotation_euler = st.SUN_DIR.to_track_quat('-Z', 'Y').to_euler(); S.cycles.samples = 32; S.cycles.use_denoising = True; S.render.resolution_x, S.render.resolution_y = 1600, 900; S.view_settings.view_transform = 'AgX'
        small = ['van', 'car', 'dumpster', 'rubble', 'hedge', 'bench', 'kiosk', 'monument', 'tree0', 'counter', 'shelf', 'fence', 'shop0', 'row1', 'shop0_party']
        for n in kit: obs[n].hide_render = n not in small
        for i, n in enumerate(small): obs[n].location = ((i % 6 - 2.5) * 5.4, 1 - (i // 6) * 5.0, 0) if i < 12 else ((i - 13) * 16, 20, 0)
        d = bpy.data.cameras.new('c'); d.lens = 30; o = bpy.data.objects.new('c', d); S.collection.objects.link(o); o.location = (6, -20, 9); o.rotation_euler = (Vector((0, 1, 0)) - o.location).to_track_quat('-Z', 'Y').to_euler(); S.camera = o; S.render.filepath = f'{BUILD}/kit.png'; bpy.ops.render.render(write_still=True); return
    W_ = S.world or bpy.data.worlds.new('w'); S.world = W_; W_.light_settings.distance = 1.6; S.cycles.samples = 96; S.render.bake.margin = 4
    for img, names, z in (('ao_walls', [n for n in kit if n in WALLS], 2048), ('ao_kit', [n for n in kit if n not in WALLS + SHOP], 2048), ('ao_shop', [n for n in kit if n in SHOP], 1024)):
        bpy.ops.object.select_all(action='DESELECT')
        for n in names: o = obs[n]; o.select_set(True); bpy.context.view_layer.objects.active = o; o.data.uv_layers.active = o.data.uv_layers.new(name='UV2')
        bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=.0009, area_weight=0, scale_to_bounds=False); bpy.ops.object.mode_set(mode='OBJECT'); print('uv', img, flush=True)
        if ONLY and ONLY != img: continue
        im = bpy.data.images.new(img, z, z, float_buffer=True); im.colorspace_settings.name = 'Non-Color'; nodes = []
        for m in {m for n in names for m in obs[n].data.materials}: nd = m.node_tree.nodes.new('ShaderNodeTexImage'); nd.image = im; m.node_tree.nodes.active = nd; nodes.append((m, nd))
        bpy.ops.object.bake(type='AO', margin=4, use_clear=True); a = np.zeros(z * z * 4, np.float32); im.pixels.foreach_get(a); a = a.reshape(z, z, 4)[..., 0]
        for m, nd in nodes: m.node_tree.nodes.remove(nd)
        sm = np.stack([np.roll(np.roll(a, i, 0), j, 1) for i in (-1, 0, 1) for j in (-1, 0, 1)]); a = .4 * a + .6 * np.median(sm, 0)
        g = bpy.data.images.new(img + 'g', z, z, alpha=False); g.colorspace_settings.name = 'Non-Color'; px = np.ones((z, z, 4), np.float32); px[..., :3] = np.clip(a, 0, 1)[..., None]; g.pixels.foreach_set(px.ravel()); g.filepath_raw = f'{OUT}/{img}.png'; g.file_format = 'PNG'; S.render.image_settings.color_mode = 'BW'; g.save(); print('baked', img, float(a.mean()), flush=True)
    for o in obs.values(): o.location = (0, 0, 0); o.hide_render = False
    bpy.data.objects.remove(fl); bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in obs.values()]
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/kit.glb', use_selection=True, export_image_format='NONE', export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_active_vertex_color_when_no_material=True, export_animations=False); print('EXPORTED')
if __name__ == '__main__': main()
