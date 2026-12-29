"""Builds the street corner, bakes its lighting in Cycles, and exports it for Godot.
Run: blender -b --factory-startup -P street.py -- [preview|bake] [chunk ...]
Naming chunks after "bake" re-bakes only those, which is much quicker for small changes.
Blender axes: X east, Y north, Z up. Units are metres."""
import bpy, numpy as np, math, os, sys, json
from mathutils import Vector, Matrix
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE); import sandbags; TEX = os.path.abspath(HERE + '/../../game/content/textures')
OUT = os.path.abspath(HERE + '/../../game/content/street'); BUILD = os.path.abspath(HERE + '/../build')
MODE = sys.argv[sys.argv.index('--') + 1] if '--' in sys.argv else 'preview'
ONLY = sys.argv[sys.argv.index('--') + 2:] if '--' in sys.argv else []
R = np.random.default_rng(9)
TILE = dict(brick=2., plaster=3., concrete=3., setts=2.2, slabs=2.4, metal=1.5, panel=3., wood=1.1, glass=2.5, dark=1., glow=1., signs=1., graffiti=1., sandbag=.55)
MATS = list(TILE); SUN_DIR = Vector((math.cos(math.radians(31)) * .955, math.cos(math.radians(31)) * .297, -math.sin(math.radians(31))))
SUN = 3.6; LM_MAX, PANO_MAX, SKY_MAX = 4., 8., 4.
CHUNKS, COL = {}, []
WHITE = (1, 1, 1)

class Chunk:
    def __init__(s, name): s.name, s.v, s.f, s.m, s.uv, s.c, s.sm = name, [], [], [], [], [], []; s.M = Matrix(); s.core = None; CHUNKS[name] = s
    def face(s, pts, mat, tint=WHITE, uv=None, smooth=False):
        w = [s.M @ Vector(p) for p in pts]; i = len(s.v); s.v += w; s.f.append(range(i, i + len(w))); s.m.append(MATS.index(mat)); s.sm.append(smooth); s.c += [(*tint, 1)] * len(w)
        if s.core is not None:   # turn faces of a roughly convex shape outwards
            o = s.M @ Vector(s.core); mid = sum(w, Vector()) / len(w)
            if (w[1] - w[0]).cross(w[2] - w[0]).dot(mid - o) < 0: w.reverse(); s.v[i:] = w; uv = uv[::-1] if uv else None
        if uv is None:
            n = (w[1] - w[0]).cross(w[2] - w[0]); a = [abs(x) for x in n]; t = TILE[mat]
            uv = [((p.x, p.y) if a[2] > max(a[0], a[1]) else (p.y, p.z) if a[0] > a[1] else (p.x, p.z)) for p in w]; uv = [(x / t, y / t) for x, y in uv]
        s.uv += uv
    def quad(s, a, b, c, d, mat, tint=WHITE, uv=None): s.face([a, b, c, d], mat, tint, uv)
    def box(s, lo, hi, mat, tint=WHITE, ch=0., skip=''):
        """Axis-aligned in the current frame. ch chamfers the edges. skip lists hidden faces: x X y Y z Z."""
        (x0, y0, z0), (x1, y1, z1) = lo, hi; c = min(ch, (x1 - x0) / 2.2, (y1 - y0) / 2.2, (z1 - z0) / 2.2); L, H = (x0, y0, z0), (x1, y1, z1)
        def P(sx, sy, sz, ax):
            q = []
            for i, sgn in enumerate((sx, sy, sz)): b = H[i] if sgn > 0 else L[i]; q.append(b if i == ax or not c else b - sgn * c)
            return q
        for ax, k in ((0, 'xX'), (1, 'yY'), (2, 'zZ')):
            for sg in (-1, 1):
                if k[(sg + 1) // 2] in skip: continue
                o = [(-1, -1), (1, -1), (1, 1), (-1, 1)]; o = o if sg > 0 else o[::-1]; q = []
                for a, b in o: t = [a, b]; t.insert(ax, sg); q.append(t)
                if ax == 1: q = q[::-1]
                s.face([P(*t, ax) for t in q], mat, tint)
        if c:
            for ax in range(3):
                i, j = [(1, 2), (0, 2), (0, 1)][ax]
                for a in (-1, 1):
                    for b in (-1, 1):
                        def Q(e, fa): t = [0, 0, 0]; t[ax] = e; t[i] = a; t[j] = b; return P(*t, fa)
                        def E(e, fa): p = Q(e, fa); p[ax] = (H if e > 0 else L)[ax] - e * c; return p
                        q = [E(-1, i), E(1, i), E(1, j), E(-1, j)]; n = (Vector(q[1]) - Vector(q[0])).cross(Vector(q[2]) - Vector(q[0])); d = Vector((0, 0, 0)); d[i] = a; d[j] = b
                        s.face(q if n.dot(d) > 0 else q[::-1], mat, tint)
            for a in (-1, 1):
                for b in (-1, 1):
                    for e in (-1, 1):
                        q = [P(a, b, e, 0), P(a, b, e, 1), P(a, b, e, 2)]; n = (Vector(q[1]) - Vector(q[0])).cross(Vector(q[2]) - Vector(q[0]))
                        s.face(q if n.dot(Vector((a, b, e))) > 0 else q[::-1], mat, tint)
    def tube(s, pts, r, mat, tint=WHITE, n=8, caps=True):
        """Smooth tube along points. r may be a number or a radius per point."""
        pts = [Vector(p) for p in pts]; rings = []; t0 = TILE[mat]; L = 0
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized(); u = d.cross(Vector((0, 0, 1)) if abs(d.z) < .9 else Vector((1, 0, 0))).normalized(); w = u.cross(d); q = r[i] if hasattr(r, '__len__') else r
            L += (p - pts[i - 1]).length if i else 0; rings.append(([p + (u * math.cos(k * 2 * math.pi / n) + w * math.sin(k * 2 * math.pi / n)) * q for k in range(n)], L, q))
        for (a, la, ra), (b, lb, rb) in zip(rings, rings[1:]):
            for k in range(n):
                j = (k + 1) % n; c = 2 * math.pi * max(ra, rb) / t0
                s.face([a[j], a[k], b[k], b[j]], mat, tint, [((k + 1) / n * c, la / t0), (k / n * c, la / t0), (k / n * c, lb / t0), ((k + 1) / n * c, lb / t0)], True)
        if caps: s.face(rings[0][0], mat, tint); s.face(rings[-1][0][::-1], mat, tint)
    def loft(c, rings, mat, tint, n=14, e=2.4, caps=True):
        """rings: (centre, rx, ry[, tilt axis dir]). e is the superellipse exponent."""
        P = []; t = TILE[mat]; L = 0; prev = None
        for r in rings:
            o = Vector(r[0]); d = Vector(r[3]).normalized() if len(r) > 3 else Vector((0, 0, 1)); u = Vector((1, 0, 0)); u = (u - d * u.dot(d)).normalized(); v = d.cross(u); ring = []
            for k in range(n): a = k * 2 * math.pi / n; ca, sa = math.cos(a), math.sin(a); ring.append(o + u * r[1] * math.copysign(abs(ca) ** (2 / e), ca) + v * r[2] * math.copysign(abs(sa) ** (2 / e), sa))
            L += (o - prev).length if prev else 0; prev = o; P.append((ring, L, max(r[1], r[2])))
        up = Vector(rings[-1][0]) - Vector(rings[0][0]); f0 = Vector(rings[0][3]) if len(rings[0]) > 3 else Vector((0, 0, 1)); flip = up.dot(f0) < 0
        for (a, la, ra), (b, lb, rb) in zip(P, P[1:]):
            for k in range(n):
                j = (k + 1) % n; cc = 6.28 * max(ra, rb) / t; q = [a[k], a[j], b[j], b[k]]; uv = [(k / n * cc, la / t), ((k + 1) / n * cc, la / t), ((k + 1) / n * cc, lb / t), (k / n * cc, lb / t)]
                if flip: q.reverse(); uv.reverse()
                c.face(q, mat, tint, uv, True)
        if caps:
            a, b = P[0][0], P[-1][0]; c.face(a[::-1] if not flip else a, mat, tint, None, True); c.face(b if not flip else b[::-1], mat, tint, None, True)
    def at(s, x=0, y=0, z=0, rz=0, rx=0, ry=0): s.M = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(rz), 4, 'Z') @ Matrix.Rotation(math.radians(ry), 4, 'Y') @ Matrix.Rotation(math.radians(rx), 4, 'X'); return s
    def build(s):
        me = bpy.data.meshes.new(s.name); me.from_pydata(s.v, [], s.f); o = bpy.data.objects.new(s.name, me); bpy.context.scene.collection.objects.link(o)
        used = sorted(set(s.m)); [me.materials.append(M[MATS[i]]) for i in used]
        me.polygons.foreach_set('material_index', [used.index(i) for i in s.m]); me.polygons.foreach_set('use_smooth', s.sm)
        me.uv_layers.new(name='UVMap').data.foreach_set('uv', np.array(s.uv, np.float32).ravel()); a = me.color_attributes.new('Col', 'BYTE_COLOR', 'CORNER'); a.data.foreach_set('color_srgb', np.array(s.c, np.float32).ravel()); me.color_attributes.render_color_index = 0
        import bmesh; b = bmesh.new(); b.from_mesh(me); bmesh.ops.remove_doubles(b, verts=b.verts, dist=1e-4); b.to_mesh(me); b.free(); return o
def col(c, size, rz=0): COL.append([list(c), list(size), rz])

# ---------------------------------------------------------------- facades
# Local frame: X along the wall, Y into the building, Z up. The street is at -Y.
def window(c, x0, x1, z0, z1, style, trim, frame):
    d = .24; g = .19
    c.quad((x0, 0, z0), (x0, 0, z1), (x0, d, z1), (x0, d, z0), 'plaster', trim); c.quad((x1, 0, z1), (x1, 0, z0), (x1, d, z0), (x1, d, z1), 'plaster', trim)
    c.quad((x0, 0, z1), (x1, 0, z1), (x1, d, z1), (x0, d, z1), 'plaster', trim); c.quad((x1, 0, z0), (x0, 0, z0), (x0, d, z0), (x1, d, z0), 'plaster', trim)
    c.quad((x0, g + .03, z0), (x1, g + .03, z0), (x1, g + .03, z1), (x0, g + .03, z1), 'glass', (1, 1, 1) if R.random() < .75 else (2.2 / 3, 2 / 3, 1.7 / 3))
    f = .055; mx = (x0 + x1) / 2; tz = z0 + (z1 - z0) * .68
    for a, b in (((x0, z0), (x0 + f, z1)), ((x1 - f, z0), (x1, z1)), ((x0, z0), (x1, z0 + f)), ((x0, z1 - f), (x1, z1)), ((mx - .04, z0), (mx + .04, z1)), ((x0, tz - .03), (x1, tz + .03))): c.box((a[0], g - .05, a[1]), (b[0], g + .03, b[1]), 'wood', frame, skip='Y')
    c.box((x0 - .14, -.13, z0 - .11), (x1 + .14, .06, z0), 'concrete', (.95, .93, .9), .015, 'Y')
    if style > 0:
        for a, b in ((x0 - .16, x0), (x1, x1 + .16)): c.box((a, -.05, z0), (b, .02, z1), 'plaster', trim, skip='Y')
        c.box((x0 - .16, -.05, z1), (x1 + .16, .02, z1 + .2), 'plaster', trim, skip='Y')
    if style > 1: c.box((x0 - .26, -.17, z1 + .2), (x1 + .26, .02, z1 + .3), 'plaster', trim, .02, 'Y'); c.box((mx - .11, -.1, z1 - .02), (mx + .11, .0, z1 + .2), 'plaster', trim, .015, 'Y')
    r = R.random()
    if r < .10:
        z = z0 + .1
        while z < z1 - .2: t = (R.random() - .5) * .09; c.face([(x0 - .1, -.03, z - t), (x1 + .1, -.03, z + t), (x1 + .1, -.03, z + .2 + t), (x0 - .1, -.03, z + .2 - t)], 'wood', (.95,) * 3, [(z * 3 % 1, 0), (z * 3 % 1, 1.6), (z * 3 % 1 + .16, 1.6), (z * 3 % 1 + .16, 0)]); z += .25
    elif r < .2: ac(c, mx + .1, z0 - .62)
def ac(c, x, z):
    c.box((x - .4, -.42, z), (x + .4, -.1, z + .52), 'metal', (.86, .85, .8), .02); c.tube([(x - .1, -.43, z + .26), (x - .1, -.4, z + .26)], .19, 'dark', (.3,) * 3, 14)
    for s in (-.3, .3): c.box((x + s - .02, -.4, z - .05), (x + s + .02, 0, z), 'metal', (.4,) * 3)
def shop(c, x0, x1, z1, tint, sign):
    d = .3; z0 = .0
    c.quad((x0, 0, z0), (x0, 0, z1), (x0, d, z1), (x0, d, z0), 'concrete'); c.quad((x1, 0, z1), (x1, 0, z0), (x1, d, z0), (x1, d, z1), 'concrete'); c.quad((x0, 0, z1), (x1, 0, z1), (x1, d, z1), (x0, d, z1), 'concrete')
    if R.random() < .5:
        z = z0; n = int((z1 - z0) / .09)
        for i in range(n): a = z0 + (z1 - z0) * i / n; b = z0 + (z1 - z0) * (i + 1) / n; m = (a + b) / 2; c.quad((x0, .2, a), (x1, .2, a), (x1, .165, m), (x0, .165, m), 'metal', tint); c.quad((x0, .165, m), (x1, .165, m), (x1, .2, b), (x0, .2, b), 'metal', tint)
    else:
        c.box((x0, .1, z0), (x1, .3, .55), 'wood', tint, skip='Y'); c.quad((x0, .24, .55), (x1, .24, .55), (x1, .24, z1), (x0, .24, z1), 'glass'); n = max(2, round((x1 - x0) / 1.1))
        for i in range(n + 1): x = x0 + (x1 - x0 - .08) * i / n; c.box((x, .13, .55), (x + .08, .25, z1), 'wood', tint, skip='Y')
        c.box((x0, .13, z1 - .55), (x1, .25, z1 - .47), 'wood', tint, skip='Y')
    c.box((x0 - .1, -.16, z1 + .04), (x1 + .1, .0, z1 + .62), 'wood', tint, .02, 'Y'); w = min(x1 - x0, 2.3); mx = (x0 + x1) / 2; u, v = [(0, .5), (.5, .5), (0, .375), (.5, .375)][sign % 4]
    c.face([(mx - w / 2, -.165, z1 + .06), (mx + w / 2, -.165, z1 + .06), (mx + w / 2, -.165, z1 + .06 + w * .24), (mx - w / 2, -.165, z1 + .06 + w * .24)], 'signs', WHITE, [(u + .004, v + .004), (u + .496, v + .004), (u + .496, v + .121), (u + .004, v + .121)])
def door(c, x0, x1, z1, trim, tint):
    d = .35
    c.quad((x0, 0, 0), (x0, 0, z1), (x0, d, z1), (x0, d, 0), 'plaster', trim); c.quad((x1, 0, z1), (x1, 0, 0), (x1, d, 0), (x1, d, z1), 'plaster', trim); c.quad((x0, 0, z1), (x1, 0, z1), (x1, d, z1), (x0, d, z1), 'plaster', trim)
    m = (x0 + x1) / 2
    for a, b in ((x0, m - .01), (m + .01, x1)):
        c.box((a, .27, .16), (b, .33, 2.35), 'wood', tint, skip='Y')
        for p, q in ((.3, 1.0), (1.15, 2.2)): c.box((a + .12, .245, p), (b - .12, .28, q), 'wood', tint, .015, 'Y')
    c.quad((x0, .3, 2.4), (x1, .3, 2.4), (x1, .3, z1), (x0, .3, z1), 'glass'); c.box((x0, .24, 2.33), (x1, .32, 2.42), 'wood', tint, skip='Y'); c.box((x0 - .3, -.45, 0), (x1 + .3, .35, .16), 'concrete', WHITE, .02)
    for a, b in ((x0 - .24, x0), (x1, x1 + .24)): c.box((a, -.09, .16), (b, .02, z1), 'plaster', trim, .015, 'Y')
    c.box((x0 - .36, -.24, z1), (x1 + .36, .02, z1 + .3), 'plaster', trim, .03, 'Y')
def balcony(c, x0, x1, z):
    c.box((x0, -1.0, z - .16), (x1, .02, z), 'concrete', WHITE, .02); T = (.2, .21, .21)
    for y0, y1, a, b in ((-.97, -.94, x0, x1), ): c.box((a, y0, z + .95), (b, y1 + .02, z + 1.0), 'metal', T)
    for x in (x0 + .01, x1 - .04): c.box((x, -.97, z + .95), (x + .03, 0, z + 1.), 'metal', T)
    x = x0 + .02
    while x < x1: c.box((x, -.965, z), (x + .018, -.947, z + .95), 'metal', T, skip='zZ'); x += .125
    for x in (x0 + .015, x1 - .033):
        y = -.85
        while y < 0: c.box((x, y, z), (x + .018, y + .018, z + .95), 'metal', T, skip='zZ'); y += .125
def facade(c, W, floors, wall, tint, trim, style, bay, fh=3.5, gh=4.2, ground='', frame=(.75, .73, .68), shop_tint=(.3, .42, .38), balc=0., sign=0, pipes=True):
    n = max(1, round(W / bay)); bw = W / n; H = gh + (floors - 1) * fh
    for f in range(floors):
        z = 0 if f == 0 else gh + (f - 1) * fh; h = gh if f == 0 else fh; wl = 'concrete' if f == 0 and wall != 'brick' and style < 2 else wall; tn = WHITE if wl == 'concrete' else tint
        for i in range(n):
            x = i * bw; k = ground[i % len(ground)] if f == 0 and ground else 'w'
            if k == 's': a, b, p, q = x + .35, x + bw - .35, 0, 3.05
            elif k == 'x': a = b = x + bw / 2; p = q = z   # plain wall
            elif k == 'd': a, b, p, q = x + bw / 2 - .75, x + bw / 2 + .75, 0, 3.0
            else: ww = min(1.25, bw * .52); a, b, p, q = x + bw / 2 - ww / 2, x + bw / 2 + ww / 2, z + (1.25 if f == 0 else .85), z + (3.15 if f == 0 else .85 + 1.9)
            for r in ((x, z, a, z + h), (b, z, x + bw, z + h), (a, z, b, p), (a, q, b, z + h)):
                if r[2] - r[0] > .01 and r[3] - r[1] > .01: c.quad((r[0], 0, r[1]), (r[2], 0, r[1]), (r[2], 0, r[3]), (r[0], 0, r[3]), wl, tn)
            if k == 's': shop(c, a, b, q, shop_tint, sign + i)
            elif k == 'd': door(c, a, b, q, trim, shop_tint)
            elif k == 'x': pass
            else:
                window(c, a, b, p, q, style if f else min(style, 1), trim, frame)
                if f == 0 and R.random() < .6:
                    for j in range(9): u = a + (b - a) * (j + .5) / 9; c.box((u - .009, -.07, p + .02), (u + .009, -.05, q), 'metal', (.22,) * 3, skip='zZ')
            if f and k == 'w' and R.random() < balc: balcony(c, x + .3, x + bw - .3, z + .02)
        if f == 1: c.box((-.02, -.16, z - .2), (W + .02, .02, z), 'plaster', trim, .03, 'Y'); c.box((-.02, -.09, z - .34), (W + .02, .02, z - .2), 'plaster', trim, skip='Y')
        elif f > 1 and style: c.box((0, -.06, z - .1), (W, .02, z + .02), 'plaster', trim, .015, 'Y')
    for i in range(n):
        if ground and ground[i % len(ground)] in 'sdx': continue
        c.box((i * bw, -.07, 0), ((i + 1) * bw, .02, .62), 'concrete', (.82, .8, .78), .02, 'Y')
    if style:
        for a, b, y in ((H - .55, H - .4, -.12), (H - .4, H - .16, -.3), (H - .16, H + .02, -.5)): c.box((-.02, y, a), (W + .02, .05, b), 'plaster', trim, .025, 'Y')
        x = .2
        while x < W: c.box((x, -.44, H - .4), (x + .14, -.28, H - .17), 'plaster', trim); x += .55
    else: c.box((-.02, -.1, H - .25), (W + .02, .1, H + .5), 'concrete', WHITE, .03)
    if style > 1:
        for z in np.arange(gh + .1, H - .7, .62):
            for x0, x1 in ((-.03, .52), (W - .52, W + .03)): c.box((x0, -.05, z), (x1, .02, z + .5), 'plaster', trim, .02, 'Y')
    for x in (.62, W - .62) if pipes else ():
        c.tube([(x, -.16, H - .5), (x, -.16, .5), (x, -.3, .28)], .055, 'metal', (.5, .5, .48))
        for z in np.arange(1.5, H - 1, 2.4): c.box((x - .08, -.18, z), (x + .08, 0, z + .04), 'metal', (.35,) * 3)
    return H
def block(name, x0, y0, x1, y1, sides, **k):
    """A building with street faces on some sides, plus a closed shell that blocks light."""
    c = Chunk(name); G = {a: k.pop('ground_' + a, 'w') for a in 'SNEW'}; H = 0
    for s in sides:
        L = (x1 - x0) if s in 'SN' else (y1 - y0); {'S': lambda: c.at(x0, y0), 'N': lambda: c.at(x1, y1, 0, 180), 'E': lambda: c.at(x1, y0, 0, 90), 'W': lambda: c.at(x0, y1, 0, -90)}[s](); H = facade(c, L, ground=G[s], **k)
    c.at(); e = .4; c.box((x0 + e, y0 + e, .02), (x1 - e, y1 - e, H - .02), 'dark', (.25,) * 3, skip='zZ'); c.quad((x0, y0, H), (x1, y0, H), (x1, y1, H), (x0, y1, H), 'concrete', (.6,) * 3)
    for _ in range(3): a, b = R.uniform(x0 + 1.5, x1 - 2.5), R.uniform(y0 + 1.5, y1 - 2.5); c.box((a, b, H), (a + .9, b + .7, H + R.uniform(1.2, 2.2)), 'brick', WHITE, .03)
    col(((x0 + x1) / 2, (y0 + y1) / 2, H / 2), (x1 - x0, y1 - y0, H)); return c, H

# ---------------------------------------------------------------- ground
def ground():
    c = Chunk('ground'); RW, SW, K = 4.5, 7.5, .14; E = 36; n = 36
    def gz(x, y): return -.07 * (min(1, min(abs(x), abs(y)) / RW) ** 2)
    st = 1.125; xs = np.arange(-E, E + .01, st); inside = lambda x, y: abs(x) < RW or abs(y) < RW
    for x in xs[:-1]:
        for y in xs[:-1]:
            if inside(x + st / 2, y + st / 2): p = [(x, y), (x + st, y), (x + st, y + st), (x, y + st)]; c.face([(a, b, gz(a, b)) for a, b in p], 'setts', smooth=True)
    for sx in (-1, 1):
        for sy in (-1, 1):
            def P(x, y, z): return (sx * x, sy * y, z)
            def Q(pts, m, t=WHITE): c.face([P(*p) for p in (pts if sx * sy > 0 else pts[::-1])], m, t)
            for i in range(14):
                a, b = RW + .3 + i * (E - RW - .3) / 14, RW + .3 + (i + 1) * (E - RW - .3) / 14
                Q([(a, RW + .3, K), (b, RW + .3, K), (b, SW + .3, K), (a, SW + .3, K)], 'slabs')
                if a > SW: Q([(RW + .3, a, K), (SW + .3, a, K), (SW + .3, b, K), (RW + .3, b, K)], 'slabs')
                elif b > SW: Q([(RW + .3, SW + .3, K), (SW + .3, SW + .3, K), (SW + .3, b, K), (RW + .3, b, K)], 'slabs')
            L = RW
            while L < E:
                m = min(L + 1.0, E); g = .006
                for ax in (0, 1):
                    if ax and L == RW: continue
                    lo, hi = ((L + g, RW, -.1), (m - g, RW + .3, K + .012)) if ax == 0 else ((RW, L + g, -.1), (RW + .3, m - g, K + .012))
                    lo, hi = [sx * lo[0], sy * lo[1], lo[2]], [sx * hi[0], sy * hi[1], hi[2]]
                    c.box([min(a, b) for a, b in zip(lo, hi)], [max(a, b) for a, b in zip(lo, hi)], 'concrete', (.9 + .1 * R.random(),) * 3, .02, 'z')
                L = m
            col((sx * (E + RW) / 2, sy * (E + RW) / 2, K / 2 - .25), (E - RW, E - RW, K + .5))
    for x, y in ((1.6, -9), (-1.8, 6), (9, 1.4)): c.tube([(x, y, -.05), (x, y, gz(x, y) + .012)], .36, 'metal', (.3, .29, .28), 24)
    for s in (-1, 1):
        for y in (-14, 13): c.box((s * 4.2 - .22, y, -.09), (s * 4.2 + .22, y + .5, -.052), 'dark', (.3,) * 3)
    col((0, 0, -.55), (80, 80, 1.0))

# ---------------------------------------------------------------- the machine's architecture
def machine():
    c = Chunk('machine'); y = 25; W = (.86, .88, .90)
    def fin(x0, x1, xb0, xb1, y0, y1, h):   # tapering blade
        a = [(x0, y0, 0), (x1, y0, 0), (x1, y1, 0), (x0, y1, 0)]; b = [(xb0, y0 + 1.1, h), (xb1, y0 + 1.1, h * .94), (xb1, y1, h * .94), (xb0, y1, h)]
        for i in range(4): j = (i + 1) % 4; c.quad(a[i], a[j], b[j], b[i], 'panel', W)
        c.quad(*b, 'panel', W)
    fin(-7.6, -3.1, -6.9, -4.6, y, y + 4, 27); fin(3.1, 7.6, 4.2, 6.9, y, y + 4, 21)
    c.box((-3.6, y + 1.2, 5.6), (3.6, y + 3.4, 8.4), 'panel', W, .22); c.box((-3.2, y + 1.6, 0), (3.2, y + 2.6, 5.6), 'dark', (.55, .58, .6))
    for i in range(6): c.box((-3.15 + i * 1.06, y + 1.42, .05), (-3.15 + i * 1.06 + .98, y + 1.62, 5.55), 'panel', (.80, .82, .84), .05)
    c.box((-3.0, y + 1.13, 5.95), (3.0, y + 1.22, 6.03), 'glow'); c.box((-.55, y + 1.02, 6.6), (.55, y + 1.25, 7.7), 'dark', (.3,) * 3, .16); c.tube([(0, y + .98, 7.15), (0, y + 1.03, 7.15)], .24, 'glow', n=24)
    for x, h, k in ((-3.62, 20, -4.9), (3.62, 15.5, 4.62)):
        a, b = Vector((x - .05, y - .012, .6)), Vector((k, y + 1.1 * h / 27 * (1 if x < 0 else 27 / 21) - .012, h)); c.quad(a, a + Vector((.1, 0, 0)), b + Vector((.1, 0, 0)), b, 'glow')
    for sx in (-1, 1):
        for i, (h, y2) in enumerate(((7.5, 10), (9.5, 12), (11.2, 9))): p = [Vector((sx * (4.3 + i * .5), y + .6, h - i)).lerp(Vector((sx * 7.4, y2, h + 2)), t) - Vector((0, 0, 1.3 * math.sin(math.pi * t))) for t in np.linspace(0, 1, 11)]; c.tube(p, .1 - i * .02, 'dark', (.25,) * 3, 8, False)
    # Clamp grafted onto the hero building's corner, with a sensor mast
    c.box((6.75, 6.75, 9.2), (9.4, 9.4, 13.4), 'panel', W, .3); c.box((6.70, 7.5, 9.8), (6.76, 7.58, 12.8), 'glow'); c.box((7.5, 6.70, 9.8), (7.58, 6.76, 12.8), 'glow')
    c.tube([(8, 8, 13.3), (8, 8, 19.5)], [.24, .07], 'panel', W, 12); c.box((7.7, 7.7, 16), (8.3, 8.3, 16.7), 'panel', W, .1)
    col((0, y + 2, 10), (16, 4, 20))
    # The spire, far away in the haze. It is unlit by the bake so gets its own chunk.
    s = Chunk('far'); cx, cy = -7, 330
    rings = [(0, 30), (60, 20), (150, 13), (240, 9), (330, 3), (380, .5)]
    for (h0, r0), (h1, r1) in zip(rings, rings[1:]):
        for k in range(6): a, b = k * math.pi / 3 + .3, (k + 1) * math.pi / 3 + .3; s.quad((cx + r0 * math.cos(a), cy + r0 * math.sin(a) * .5, h0), (cx + r0 * math.cos(b), cy + r0 * math.sin(b) * .5, h0), (cx + r1 * math.cos(b), cy + r1 * math.sin(b) * .5, h1), (cx + r1 * math.cos(a), cy + r1 * math.sin(a) * .5, h1), 'panel', W)
    for i in range(46):
        a = R.uniform(0, math.pi * 2); d = R.uniform(75, 190); x, yy = math.cos(a) * d, math.sin(a) * d; w = R.uniform(8, 18); h = R.uniform(9, 19) + (d - 75) * .06; s.box((x - w, yy - w * .7, -1), (x + w, yy + w * .7, h), 'plaster', (.62, .60, .57), skip='z')

# ---------------------------------------------------------------- props
def props():
    c = Chunk('props'); K = .14
    def lamp(x, y, rz):
        c.at(x, y, K, rz); T = (.24, .27, .26); c.box((-.19, -.19, 0), (.19, .19, .5), 'metal', T, .04); c.tube([(0, 0, .5), (0, 0, 5.4), (.12, 0, 5.85), (.5, 0, 6.15), (1.3, 0, 6.25)], [.085, .06, .055, .05, .045], 'metal', T, 10); c.box((.95, -.15, 6.12), (1.75, .15, 6.24), 'metal', T, .04); c.box((1.05, -.1, 6.1), (1.65, .1, 6.125), 'dark', (.8,) * 3)
        col((x, y, 3), (.36, .36, 6))
    lamp(-5.2, -18, 0); lamp(5.2, -11.5, 180); lamp(-5.2, 9.5, 0); lamp(5.2, 18, 180); lamp(-17, -5.2, 90); lamp(17, 5.2, -90)
    def jersey(x, y, rz, tint=1.):
        c.at(x, y, -.04, rz); c.core = (0, 0, .3); prof = [(-.3, 0), (.3, 0), (.3, .09), (.13, .36), (.09, .86), (-.09, .86), (-.13, .36), (-.3, .09)]; L = 1.45
        for (a, b), (p, q) in zip(prof, prof[1:] + prof[:1]):
            if b or q: c.quad((-L, a, b), (-L, p, q), (L, p, q), (L, a, b), 'concrete', (tint,) * 3)
        c.face([(L, a, b) for a, b in prof], 'concrete', (tint,) * 3); c.face([(-L, a, b) for a, b in prof[::-1]], 'concrete', (tint,) * 3)
        c.core = None; col((x, y, .4), (2.9, .5, .86), rz)
    for a in ((-3.0, 14.5, 4), (3.1, 14.9, -6), (-11.5, 2.6, 84), (-12.0, -2.2, 97), (13, -2.7, 80)): jersey(*a, .85 + .15 * R.random())
    def crate(x, y, z, s, rz, t=1.):
        c.at(x, y, z, rz); h = s / 2; c.box((-h, -h, 0), (h, h, s), 'wood', (t, t * .97, t * .9))
        for a in (-1, 1):
            for b in (0, s - .09):
                for lo, hi in (((-h - .02, a * h - .02, b), (h + .02, a * h + .02, b + .09)), ((a * h - .02, -h - .02, b), (a * h + .02, h + .02, b + .09))): c.box(lo, hi, 'wood', (t * .85,) * 3, .008)
            for b in (-1, 1): c.box((a * h - (.02 if a > 0 else .025), b * h - .05, .09), (a * h + .025, b * h + .05, s - .09), 'wood', (t * .85,) * 3)
        col((x, y, z + h), (s, s, s), rz)
    crate(6.6, -6.3, K, .95, 8); crate(6.75, -5.2, K, .75, -14, .85); crate(6.6, -6.2, K + .95, .62, 31, .9); crate(-6.4, 8.6, K, .9, 12, .8); crate(-10.6, 3.8, 0, 1.0, 20)
    def barrel(x, y, t, z=0, tip=None):
        c.at(x, y, z + (.3 if tip is not None else 0), tip or 0, 90 if tip is not None else 0); r = .29; c.tube([(0, 0, 0), (0, 0, .02), (0, 0, .29), (0, 0, .31), (0, 0, .33), (0, 0, .57), (0, 0, .59), (0, 0, .61), (0, 0, .87), (0, 0, .89)], [r * 1.03, r, r, r * 1.05, r, r, r * 1.05, r, r, r * 1.03], 'metal', t, 20)
        if tip is None: col((x, y, z + .45), (.56, .56, .9))
    barrel(-10.2, -4.0, (.62, .27, .16)); barrel(-10.9, -3.6, (.25, .38, .42)); barrel(-9.5, -3.4, (.62, .27, .16), 0, 40); barrel(5.6, 13.2, (.25, .38, .42), K); barrel(6.2, 13.5, (.5, .48, .3), K)
    # Dumpster
    c.at(-6.55, -10.5, K, 90); T = (.27, .38, .33); c.box((-.9, -.55, .15), (.9, .55, 1.15), 'metal', T, .03); c.box((-.95, -.6, 1.15), (.95, .6, 1.22), 'metal', (.2, .22, .22), .02); [c.box((x - .04, -.6, .2), (x + .04, .6, 1.12), 'metal', T) for x in (-.6, 0, .6)]; [c.tube([(x, y - .04, .08), (x, y + .04, .08)], .08, 'dark', (.3,) * 3, 12) for x in (-.7, .7) for y in (-.4, .4)]; col((-6.55, -10.5, .8), (1.1, 1.8, 1.2))
    # Abandoned cars
    def car(x, y, rz, t, z=0):
        c.at(x, y, z, rz); L = [(-2.02, .42), (-2.05, .72), (-1.95, .92), (-1.15, .98), (.75, .97), (1.75, .86), (2.0, .72), (2.03, .42), (1.9, .28), (-1.9, .28)]; roof = [(-1.72, .95), (-1.35, 1.40), (.12, 1.42), (.82, .95)]; w, wr = .80, .62
        def side(P, s, yy, m, tt): c.core = (0, 0, .75); c.face([(a, s * yy, b) for a, b in P], m, tt); c.core = None
        for s in (-1, 1):
            side([p for p in L], s, w, 'metal', t); a, b, d, e = roof; q = [(a[0], s * w * .97, a[1]), (e[0], s * w * .97, e[1]), (d[0], s * wr, d[1]), (b[0], s * wr, b[1])]; c.core = (0, 0, .75); c.face(q, 'metal', t); n = .012 * s
            for u0, u1 in ((.09, .47), (.52, .9)):
                def g(u, v): lo = Vector(q[0]).lerp(Vector(q[1]), u); hi = Vector(q[3]).lerp(Vector(q[2]), u); return lo.lerp(hi, v) + Vector((0, n, 0))
                f = [g(u0, .12), g(u1, .12), g(u1, .88), g(u0, .88)]; c.face(f, 'glass')
            c.core = None; c.box((-1.9, s * .8 - .025, .52), (1.9, s * .8 + .025, .57), 'dark', (.35,) * 3); c.box((-.35, s * .8 - .02, .78), (-.2, s * .8 + .03, .81), 'metal', (.6,) * 3)
            for wx in (-1.3, 1.28): c.tube([(wx, s * .62, .29), (wx, s * .80, .29), (wx, s * .815, .29)], [.31, .31, .27], 'dark', (.22,) * 3, 20); c.tube([(wx, s * .8, .29), (wx, s * .83, .29)], .17, 'metal', (.55,) * 3, 14); c.tube([(wx, s * .7, .3), (wx, s * .806, .3)], .36, 'dark', (.08,) * 3, 18)
        c.core = (0, 0, .75)
        for (a, b), (p, q) in zip(L, L[1:] + L[:1]): c.quad((a, w, b), (a, -w, b), (p, -w, q), (p, w, q), 'metal', t)
        a, b, d, e = roof; c.quad((b[0], wr, b[1]), (b[0], -wr, b[1]), (d[0], -wr, d[1]), (d[0], wr, d[1]), 'metal', t)
        for p, q in ((a, b), (d, e)): c.quad((p[0], (w * .97 if p[1] < 1 else wr), p[1]), (p[0], -(w * .97 if p[1] < 1 else wr), p[1]), (q[0], -(w * .97 if q[1] < 1 else wr), q[1]), (q[0], (w * .97 if q[1] < 1 else wr), q[1]), 'glass')
        c.core = None
        for sx in (-1, 1): c.box((sx * 2.08 - .07, -.8, .36), (sx * 2.08 + .07, .8, .5), 'metal', (.45,) * 3, .03); [c.box((sx * 2.03 - .03, y - .13, .62), (sx * 2.03 + .03, y + .13, .76), 'metal', (.9, .88, .8) if sx > 0 else (.6, .12, .08), .02) for y in (-.6, .6)]
        col((x, y, z + .5), (4.1, 1.6, 1.0), rz); col((x, y, z + 1.2), (1.9, 1.3, .5), rz)
    car(3.35, -15.8, 91, (.36, .47, .50)); car(-3.3, -4.2, 63, (.60, .55, .42)); car(14.5, 3.3, 176, (.47, .20, .15))
    # Sandbags, rubble, litter
    R.uniform(-9, 9, 26)   # keeps the rubble below where it was
    sandbags.wall(c.at(.1, 10.6, -.05), 5, 2.55, 4, .52, ragged=.55, warp=lambda x, y, z: (x, y + .25 * math.sin(x * 1.04 + 3.6), z))
    col((.1, 10.75, .3), (5.4, .5, .62))
    for i in range(130):
        k = R.random(); x, y, s = (R.normal(-16, 1.6), R.normal(0, 2.2), R.uniform(.08, .5)) if k < .6 else (R.uniform(-7, 7), R.uniform(-22, 20), R.uniform(.03, .1)); z = max(0, .5 - abs(x + 16) * .2) * R.random() * 1.6 if k < .6 else (.13 if abs(x) > 4.6 else -.04); c.at(x, y, z, R.uniform(0, 360), R.uniform(-30, 30), R.uniform(-30, 30)); c.box((-s, -s * .7, -s * .3), (s, s * .6, s * .45), 'concrete' if R.random() < .6 else 'brick', WHITE, s * .16)
    col((-16.2, 0, .4), (3.5, 8.8, 1.1))
    for i in range(34): x, y = R.uniform(-7, 7), R.uniform(-24, 20); c.at(x, y, .152 if abs(x) > 4.8 else .0 - .07 * min(1, min(abs(x), abs(y)) / 4.5) ** 2 + .012, R.uniform(0, 360)); a = R.uniform(.1, .2); c.face([(-a, -a * 1.35, .0), (a, -a * 1.35, .02), (a, a * 1.35, .0), (-a, a * 1.35, .025)], 'plaster', (.85, .83, .76))
    # Overhead wires
    def wire(a, b, sag, r=.014): a, b = Vector(a), Vector(b); c.at(); c.tube([a.lerp(b, t) - Vector((0, 0, sag * 4 * t * (1 - t))) for t in np.linspace(0, 1, 13)], r, 'dark', (.12,) * 3, 4, False)
    for y, z in ((-22, 9.5), (-13, 8), (-8, 10.2), (8.2, 9), (17, 8.5)): wire((-7.5, y, z), (7.5, y + R.uniform(-2, 2), z + R.uniform(-.6, .8)), .7)
    for x, z in ((-14, 8.4), (13, 9.2)): wire((x, -7.5, z), (x + 1.5, 7.5, z + .5), .6)
    for x in (-1.4, 1.4): wire((x, -34, 6.6), (x, 25, 6.4), .25)
    # Posters and graffiti, just proud of the walls
    def sheet(x, y, z, rz, w, h, m, uv): c.at(x, y, z, rz); c.face([(0, 0, 0), (w, 0, 0), (w, 0, h), (0, 0, h)], m, WHITE, [(uv[0], uv[1]), (uv[2], uv[1]), (uv[2], uv[3]), (uv[0], uv[3])])
    for x, y, rz, i in ((7.44, -9.0, -90, 0), (7.44, -10.0, -90, 1), (7.44, -11.0, -90, 0), (-7.44, -16.4, 90, 2), (-7.44, -15.4, 90, 3), (7.8, 7.44, 0, 1), (-7.44, 15.3, 90, 0)): sheet(x, y, 1.0 + R.uniform(-.04, .04), rz, .86, 1.29, 'signs', (i / 4 + .003, .628, i / 4 + .247, .997))
    sheet(-7.43, -23.0, .8, 90, 4.6, 1.15, 'graffiti', (0, 0, 1, 1)); sheet(9.2, 7.43, .75, 0, 3.4, .85, 'graffiti', (0, 0, 1, 1)); c.at()

# ---------------------------------------------------------------- materials, sky, lighting
M = {}
def materials():
    for k in MATS:
        m = M[k] = bpy.data.materials.new(k); m.use_nodes = True; t = m.node_tree; b = next(n for n in t.nodes if n.type == 'BSDF_PRINCIPLED'); b.inputs['Roughness'].default_value = .25 if k == 'glass' else .8
        f = f'{TEX}/{k}.png' if k in ('signs', 'graffiti') else f'{TEX}/{k}_a.png'
        if k == 'glow': b.inputs['Emission Color'].default_value = (.55, .85, 1, 1); b.inputs['Emission Strength'].default_value = 9; continue
        if k == 'graffiti': b.inputs['Alpha'].default_value = 0; continue
        vc = t.nodes.new('ShaderNodeVertexColor'); vc.layer_name = 'Col'; src = vc.outputs[0]
        if os.path.exists(f): im = t.nodes.new('ShaderNodeTexImage'); im.image = bpy.data.images.load(f); mx = t.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1; t.links.new(im.outputs[0], mx.inputs[6]); t.links.new(src, mx.inputs[7]); src = mx.outputs[2]
        t.links.new(src, b.inputs['Base Color'])
def save_enc(path, rgb, mx):
    """Stores HDR as sqrt(value / mx) in an 8-bit PNG. The Godot shaders square it back."""
    h, w = rgb.shape[:2]; im = bpy.data.images.new('enc', w, h, alpha=False); im.colorspace_settings.name = 'Non-Color'; p = np.ones((h, w, 4), np.float32); e = np.sqrt(np.clip(rgb / mx, 0, 1)); e += (R.random(e.shape) - .5) / 255; p[..., :3] = np.clip(e, 0, 1); im.pixels.foreach_set(p.ravel()); im.filepath_raw = path; im.file_format = 'PNG'; im.save(); bpy.data.images.remove(im)
def sky():
    w, h = 2048, 1024; v, u = np.mgrid[0:h, 0:w]; el = ((v + .5) / h - .5) * math.pi; az = (.5 - (u + .5) / w) * 2 * math.pi   # Blender equirect: centre is +X ... az measured below
    d = np.stack([np.cos(el) * np.cos(az), np.cos(el) * np.sin(az), np.sin(el)], -1); s = -np.array(SUN_DIR); cs = np.clip((d * s).sum(-1), -1, 1); z = np.clip(d[..., 2], 0, 1)
    zen, hor = np.array([.20, .33, .52]), np.array([.80, .74, .66]); t = (1 - z) ** 3.2; img = zen * (1 - t[..., None]) + hor * t[..., None]; img = img + np.array([1.0, .72, .42]) * (np.clip(cs, 0, 1) ** 6 * .55 + np.clip(cs, 0, 1) ** 60 * 1.2)[..., None]
    N = 2048; r = np.random.default_rng(4); f = np.fft.fftfreq(N) * N; F = np.hypot(f[:, None], f[None, :]); F[0, 0] = 1; n = np.fft.ifft2(np.fft.fft2(r.standard_normal((N, N))) * F ** -1.55 * (F > 2)).real; n /= n.std()
    k = 1 / np.maximum(d[..., 2] + .11, .06); a = ((d[..., 0] * k * .075 % 1) * N).astype(int); b = ((d[..., 1] * k * .15 % 1) * N).astype(int); den = np.clip((n[b, a] + .25) * .55, 0, 1) * np.clip(d[..., 2] * 7, 0, 1); lit = np.array([1.0, .93, .84]) * (.72 + .75 * np.clip(cs, 0, 1) ** 3)[..., None]; sh = np.array([.50, .52, .57]); cl = lit * (1 - den[..., None] * .55) + sh * den[..., None] * .55
    img = img * (1 - den[..., None] * .86) + cl * den[..., None] * .86; g = np.clip(-d[..., 2] * 12, 0, 1)[..., None]; img = img * (1 - g) + np.array([.30, .27, .24]) * g
    save_enc(f'{OUT}/sky.png', img, SKY_MAX); im = bpy.data.images.new('sky', w, h, float_buffer=True); p = np.ones((h, w, 4), np.float32); p[..., :3] = img; im.pixels.foreach_set(p.ravel()); im.pack()
    W = bpy.data.worlds.new('w'); bpy.context.scene.world = W; W.use_nodes = True; e = W.node_tree.nodes.new('ShaderNodeTexEnvironment'); e.image = im; bg = next(n for n in W.node_tree.nodes if n.type == 'BACKGROUND'); W.node_tree.links.new(e.outputs[0], bg.inputs[0]); return bg

def export(obs):
    bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in obs.values()]
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/street.glb', use_selection=True, export_image_format='NONE', export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_active_vertex_color_when_no_material=True, export_animations=False)
    print('EXPORTED')
def main():
    for d in (OUT, BUILD): os.makedirs(d, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True); S = bpy.context.scene; materials(); bg = sky(); ground()
    block('ne', 7.5, 7.5, 29, 32, 'SW', floors=4, wall='plaster', tint=(.86, .70, .46), trim=(.90, .86, .76), style=2, bay=3.05, ground_S='swdsw', ground_W='sdwws', sign=0)
    block('nw', -29, 7.5, -7.5, 32, 'SE', floors=5, wall='brick', tint=WHITE, trim=(.80, .76, .68), style=1, bay=2.9, ground_S='wdws', ground_E='wswdw', shop_tint=(.34, .22, .17), sign=1, fh=3.3)
    block('sw', -29, -33, -7.5, -7.5, 'NE', floors=4, wall='plaster', tint=(.60, .68, .62), trim=(.84, .83, .77), style=1, bay=3.2, ground_N='wdww', ground_E='wwdww', balc=.35, shop_tint=(.25, .32, .40), sign=2)
    block('se', 7.5, -33, 29, -7.5, 'NW', floors=5, wall='brick', tint=WHITE, trim=(.72, .70, .64), style=2, bay=3.1, ground_N='sdsw', ground_W='wdwsw', balc=.15, shop_tint=(.38, .33, .22), sign=3, fh=3.3)
    c, _ = block('ends', -7.5, -44, 7.5, -34, 'N', floors=4, wall='plaster', tint=(.78, .66, .58), trim=(.86, .82, .74), style=1, bay=3., ground_N='wdw')
    c.at(33, 7.5, 0, -90); facade(c, 15, 4, 'plaster', (.62, .62, .66), (.85, .83, .78), 1, 3., ground='wsdsw'); c.at(); c.box((33.4, -7.4, .02), (42, 7.4, 14.6), 'dark', (.25,) * 3); col((38, 0, 7), (10, 16, 14)); col((-35, 0, 5), (1, 16, 10))
    machine(); props(); obs = {n: k.build() for n, k in CHUNKS.items()}
    print('TRIS', {n: sum(len(p.vertices) - 2 for p in o.data.polygons) for n, o in obs.items()})
    L = bpy.data.lights.new('sun', 'SUN'); L.color = (1, .80, .57); L.energy = SUN * math.pi; L.angle = .012; sun = bpy.data.objects.new('sun', L); S.collection.objects.link(sun); sun.rotation_euler = SUN_DIR.to_track_quat('-Z', 'Y').to_euler()
    json.dump(dict(boxes=COL, sun=list(SUN_DIR), sun_color=list(L.color), sun_energy=SUN, lm_max=LM_MAX, pano_max=PANO_MAX, sky_max=SKY_MAX), open(f'{OUT}/street.json', 'w'))
    p = bpy.context.preferences.addons['cycles'].preferences if 'cycles' in bpy.context.preferences.addons else (bpy.ops.preferences.addon_enable(module='cycles'), bpy.context.preferences.addons['cycles'].preferences)[1]
    p.compute_device_type = 'METAL'; p.get_devices(); [setattr(d, 'use', d.type == 'METAL') for d in p.devices]; S.render.engine = 'CYCLES'; S.cycles.device = 'GPU'; S.cycles.use_denoising = True; S.cycles.sample_clamp_indirect = 6; S.cycles.max_bounces = 6
    def cam(loc, tgt, lens=22): d = bpy.data.cameras.new('c'); d.lens = lens; o = bpy.data.objects.new('c', d); S.collection.objects.link(o); o.location = loc; o.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); S.camera = o; return o
    if MODE == 'preview':
        S.cycles.samples = 48; S.render.resolution_x, S.render.resolution_y = 1280, 720; S.view_settings.view_transform = 'AgX'
        for i, (a, b) in enumerate((((1.5, -23, 1.7), (.6, 0, 3.2)), ((-5.5, -7, 1.7), (9, 9, 4.5)))): cam(a, b); S.render.filepath = f'{BUILD}/prev{i}.png'; bpy.ops.render.render(write_still=True)
        return
    # Lightmap UVs
    me = bpy.data.meshes.new('probe'); me.from_pydata([(-36, -36, 1.1), (36, -36, 1.1), (36, 36, 1.1), (-36, 36, 1.1)], [], [(0, 1, 2, 3)]); me.uv_layers.new(name='UV2').data.foreach_set('uv', [0, 0, 1, 0, 1, 1, 0, 1]); pr = bpy.data.objects.new('probe', me); S.collection.objects.link(pr); me.materials.append(bpy.data.materials.new('probe')); me.materials[0].use_nodes = True
    for a in ('camera', 'diffuse', 'glossy', 'transmission', 'shadow'): setattr(pr, 'visible_' + a, False)
    size = dict(ground=2048, machine=1024, props=2048, ends=1024, probe=128)
    todo = {n: o for n, o in obs.items() if n != 'far'}
    for n, o in todo.items():
        bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o; l = o.data.uv_layers.new(name='UV2'); o.data.uv_layers.active = l
        bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=.0012, area_weight=0, scale_to_bounds=False); bpy.ops.object.mode_set(mode='OBJECT'); print('uv', n, flush=True)
    todo['probe'] = pr; todo = {n: o for n, o in todo.items() if not ONLY or n in ONLY}; S.cycles.samples = 128; S.render.bake.margin = 6; acc = {}; glow = next(n for n in M['glow'].node_tree.nodes if n.type == 'BSDF_PRINCIPLED').inputs['Emission Strength']
    for pas in ('sky', 'bounce'):
        L.energy = 0 if pas == 'sky' else SUN * math.pi; bg.inputs[1].default_value = 1 if pas == 'sky' else 0; glow.default_value = 9 if pas == 'sky' else 0
        for n, o in todo.items():
            z = size.get(n, 2048); im = bpy.data.images.new('lm', z, z, float_buffer=True); im.colorspace_settings.name = 'Non-Color'; nodes = []
            for m in o.data.materials: nd = m.node_tree.nodes.new('ShaderNodeTexImage'); nd.image = im; m.node_tree.nodes.active = nd; nodes.append((m, nd))
            bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o; o.data.uv_layers.active = o.data.uv_layers['UV2']
            bpy.ops.object.bake(type='DIFFUSE', pass_filter={'DIRECT', 'INDIRECT'} if pas == 'sky' else {'INDIRECT'}, margin=6, use_clear=True); a = np.zeros(z * z * 4, np.float32); im.pixels.foreach_get(a); acc[n] = acc.get(n, 0) + a.reshape(z, z, 4)[..., :3]
            for m, nd in nodes: m.node_tree.nodes.remove(nd)
            bpy.data.images.remove(im); print('baked', pas, n, float(acc[n].mean()), flush=True)
    for n, a in acc.items():
        z = a.shape[0]
        if n != 'probe' :   # gentle bilateral-ish denoise: 3x3 median of medians is enough at 256 samples
            st = np.stack([np.roll(np.roll(a, i, 0), j, 1) for i in (-1, 0, 1) for j in (-1, 0, 1)]); a = np.where((np.abs(np.median(st, 0) - a) < .35 * a + .02), .5 * a + .5 * np.median(st, 0), a)
        save_enc(f'{OUT}/lm_{n}.png', a, LM_MAX)
    # Reflection panorama from the junction
    if ONLY: bpy.data.objects.remove(pr); export(obs); return
    L.energy = SUN * math.pi; bg.inputs[1].default_value = 1; glow.default_value = 9; bpy.data.objects.remove(pr); o = cam((0, -3, 1.7), (0, 10, 1.7)); o.data.type = 'PANO'; o.data.panorama_type = 'EQUIRECTANGULAR'; S.render.resolution_x, S.render.resolution_y = 2048, 1024; S.cycles.samples = 200; S.render.image_settings.file_format = 'OPEN_EXR'; S.render.image_settings.color_mode = 'RGB'; S.render.filepath = f'{BUILD}/pano.exr'; bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(f'{BUILD}/pano.exr'); im.colorspace_settings.name = 'Non-Color'; a = np.zeros(2048 * 1024 * 4, np.float32); im.pixels.foreach_get(a); save_enc(f'{OUT}/pano.png', a.reshape(1024, 2048, 4)[..., :3], PANO_MAX)
    export(obs)
if __name__ == '__main__': main()
