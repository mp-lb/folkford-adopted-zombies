"""
Models the seven cars, and lends its tools to ../van.py. Run by build.sh, inside Blender.
The finished cars go to art/cars; pictures and .blend files go to art/build/cars.

Each body is two smooth shells, the lower body and the cabin. Windows, lamps, door gaps and wheel
arches are cut out of the shells exactly, and keep the uncut shell's normals, so highlights run
across them unbroken. Here x is left, u is forward and z is up, in metres; Blender's y is -u, which
leaves the exported car facing +z. ../cars.py turns it for the game.
"""
import bpy, bmesh, json, math, os, sys
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
from mathutils.geometry import convex_hull_2d

HERE = os.path.dirname(os.path.abspath(__file__))
SHEET = os.path.join(HERE, 'sheet')  # painted by sheet.mjs
OUT = os.path.join(HERE, '..', '..', 'cars')
WORK = os.path.join(HERE, '..', '..', 'build', 'cars')
ATLAS = json.load(open(os.path.join(SHEET, 'atlas.json')))
PAINT, GLASS, TRIM = 0, 1, 2
# Each car is built twice. The second time is for seeing from 25 m and more: coarser, and without what can't be made out from there.
FAR = False


# ---------------------------------------------------------------- numbers

def clamp(v, a=0.0, b=1.0): return max(a, min(b, v))
def lerp(a, b, t): return a + (b - a) * t
def smooth(a, b, v):
    t = clamp((v - a) / (b - a)); return t * t * (3 - 2 * t)

def curve(points):
    """A smooth line through (x, y) points that never overshoots them."""
    p = sorted(points)
    xs, ys = [a for a, _ in p], [b for _, b in p]
    d = [(ys[i + 1] - ys[i]) / (xs[i + 1] - xs[i]) for i in range(len(p) - 1)]
    m = [d[0]] + [0 if d[i - 1] * d[i] <= 0 else 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]) for i in range(1, len(d))] + [d[-1]]
    def f(x):
        if x <= xs[0]: return ys[0]
        if x >= xs[-1]: return ys[-1]
        i = next(i for i in range(len(d)) if x <= xs[i + 1])
        h = xs[i + 1] - xs[i]; t = (x - xs[i]) / h
        return ((2*t**3 - 3*t*t + 1) * ys[i] + (t**3 - 2*t*t + t) * h * m[i] + (3*t*t - 2*t**3) * ys[i + 1] + (t**3 - t*t) * h * m[i + 1])
    return f

def rounded(points, r, steps=3):
    """A convex outline with its corners rounded."""
    out, n = [], len(points)
    if FAR: steps = 1
    for i, p in enumerate(points):
        p, a, b = Vector(p), Vector(points[i - 1]), Vector(points[(i + 1) % n])
        k = min(r, (a - p).length * 0.45, (b - p).length * 0.45)
        s, e = p + (a - p).normalized() * k, p + (b - p).normalized() * k
        for j in range(steps + 1):
            t = j / steps
            out.append(tuple(s * (1 - t)**2 + p * 2 * t * (1 - t) + e * t * t))
    return out

def grown(points, by):
    """Move every side of a convex outline outwards."""
    pts = [Vector(p) for p in points]
    area = sum(a.x * b.y - b.x * a.y for a, b in zip(pts, pts[1:] + pts[:1]))
    if area < 0: pts.reverse()
    out = []
    for i, p in enumerate(pts):
        d1, d2 = (p - pts[i - 1]).normalized(), (pts[(i + 1) % len(pts)] - p).normalized()
        n1, n2 = Vector((d1.y, -d1.x)), Vector((d2.y, -d2.x))
        out.append(tuple(p + (n1 + n2) * (by / max(0.3, 1 + n1.dot(n2)))))
    return out


# ---------------------------------------------------------------- geometry

class Shell:
    """A mesh whose faces know their material and swatch, and whose vertices know their smooth normal."""
    def __init__(self):
        self.bm = bmesh.new()
        self.normal = self.bm.verts.layers.float_vector.new('smooth')
        self.swatch = self.bm.faces.layers.int.new('swatch')
        self.hard = self.bm.faces.layers.int.new('hard')     # 1: shade by angle, not by the shell's normals
        self.uv = self.bm.loops.layers.uv.new('UVMap')
        self.signed = self.bm.faces.layers.int.new('signed') # 1: uv is already set

    def paint(self, faces, material, swatch=None):
        for f in faces:
            f.material_index = material
            if swatch: f[self.swatch] = NAMES.index(swatch)

    def settle(self):
        self.bm.normal_update()
        for v in self.bm.verts: v[self.normal] = v.normal

    def region(self, outline, view, keep):
        """Cut a convex outline, seen from the 'side' (u, z), 'front' (x, z) or 'top' (x, u), into the faces `keep` accepts."""
        axes = {'side': (Vector((0, -1, 0)), Vector((0, 0, 1))), 'front': (Vector((1, 0, 0)), Vector((0, 0, 1))),
                'top': (Vector((1, 0, 0)), Vector((0, -1, 0)))}[view]
        pts = [axes[0] * a + axes[1] * b for a, b in outline]
        middle = sum(pts, Vector()) / len(pts)
        across = axes[0].cross(axes[1])
        planes = []
        for a, b in zip(pts, pts[1:] + pts[:1]):
            if (b - a).length < 1e-5: continue
            n = (b - a).cross(across).normalized()
            planes.append((a, n if n.dot(middle - a) > 0 else -n))
        # Leave out what the outline can't touch, or every cut would run on across the body.
        inside = [f for f in self.bm.faces if keep(f) and all(any((v.co - a).dot(n) > 1e-5 for v in f.verts) for a, n in planes)]
        for a, n in planes:
            inside = [f for f in inside if any((v.co - a).dot(n) > 1e-5 for v in f.verts)]
            if not inside: return []
            geom = list({*inside, *(e for f in inside for e in f.edges), *(v for f in inside for v in f.verts)})
            cut = bmesh.ops.bisect_plane(self.bm, geom=geom, dist=1e-5, plane_co=a, plane_no=n)
            faces = {g for g in cut['geom'] if isinstance(g, bmesh.types.BMFace)} | {f for f in inside if f.is_valid}
            inside = [f for f in faces if (f.calc_center_median() - a).dot(n) > 0]
        return inside

    def line(self, points, view, keep, width=0.008, swatch='seam'):
        """A gap between panels."""
        if FAR and width < .012: return
        for a, b in zip(points, points[1:]):
            a, b = Vector(a), Vector(b)
            d = (b - a).normalized() * width / 2; n = Vector((-d.y, d.x))
            a, b = a - d * 0.9, b + d * 0.9
            self.paint(self.region([a + n, b + n, b - n, a - n], view, keep), TRIM, swatch)

    def sink(self, faces, depth, swatch='gap'):
        """Push faces into the body, leaving a wall round them. A negative depth raises them."""
        if FAR or not faces: return faces
        self.bm.normal_update()
        old = {(f.material_index, f[self.swatch]) for f in faces}
        out = bmesh.ops.extrude_face_region(self.bm, geom=faces)['geom']
        new = [g for g in out if isinstance(g, bmesh.types.BMFace)]
        moved = {v for f in new for v in f.verts}
        walls = {f for v in moved for f in v.link_faces} - set(new)
        for v in moved: v.co -= Vector(v[self.normal]).normalized() * depth
        bmesh.ops.delete(self.bm, geom=[f for f in faces if f.is_valid], context='FACES_ONLY')
        self.paint([f for f in walls if f.is_valid], TRIM, swatch)
        for f in walls:
            if f.is_valid: f[self.hard] = 1
        return new

    def add(self, part, material=TRIM, swatch=None, at=(0, 0, 0), turn=None, mirror=False):
        """Put a separate bmesh part on. `at` is (x, u, z). mirror: on both sides."""
        for side in (1, -1) if mirror else (1,):
            move = Matrix.Translation((at[0], -at[1], at[2])) @ (turn or Matrix())
            if side < 0: move = Matrix.Scale(-1, 4, (1, 0, 0)) @ move
            made = {v: self.bm.verts.new(move @ v.co) for v in part.verts}
            for f in part.faces:
                vs = [made[v] for v in f.verts]
                g = self.bm.faces.new(vs if side > 0 else vs[::-1])
                g[self.hard] = 1
                self.paint([g], material, swatch)
        return self

    def sign(self, name, tree, middle, size, view, side=1, lift=0.006, cells=(10, 3)):
        """A picture from the atlas laid on the body. middle is (u, z) from the side, (x, z) from the front (side=1) or back (-1)."""
        x, y, w, h = ATLAS['signs'][name]
        if FAR: cells, lift = (min(cells[0], 6), min(cells[1], 2)), lift * 2
        grid = []
        for j in range(cells[1] + 1):
            for i in range(cells[0] + 1):
                a, b = (i / cells[0] - 0.5) * size[0], (j / cells[1] - 0.5) * size[1]
                if view == 'side': start, way = Vector((side * 3, -(middle[0] - side * a), middle[1] + b)), Vector((-side, 0, 0))
                else: start, way = Vector((middle[0] + side * a, -side * 5, middle[1] + b)), Vector((0, side, 0))
                hit, n, _, _ = tree.ray_cast(start, way)
                if hit is None: raise ValueError(f'{name} misses the body')
                grid.append((self.bm.verts.new(hit - way * lift), i / cells[0], j / cells[1]))
        for j in range(cells[1]):
            for i in range(cells[0]):
                k = j * (cells[0] + 1) + i
                quad = [grid[k], grid[k + 1], grid[k + cells[0] + 2], grid[k + cells[0] + 1]]
                f = self.bm.faces.new([q[0] for q in quad])
                f.normal_update()
                if f.normal.dot(-way) < 0: f.normal_flip()
                f[self.hard] = f[self.signed] = 1
                self.paint([f], TRIM)
                where = {q[0]: q for q in quad}
                for l in f.loops:
                    _, s, t = where[l.vert]
                    l[self.uv].uv = (x + s * w, 1 - (y + (1 - t) * h))

    def tree(self):
        self.bm.normal_update()
        return BVHTree.FromBMesh(self.bm)

    def finish(self, name, materials):
        bm = self.bm
        # Join faces that lie flat together, roughly underneath where nobody looks.
        kind = lambda f: (f.material_index, f[self.swatch], f[self.hard], f[self.signed])
        under = NAMES.index('under')
        for low, angle in ((True, .3), (False, .14 if FAR else .025)):
            edges = [e for e in bm.edges if len(e.link_faces) == 2 and kind(e.link_faces[0]) == kind(e.link_faces[1])
                     and (e.link_faces[0][self.swatch] == under and e.link_faces[0].material_index == TRIM) == low and not e.link_faces[0][self.signed]]
            bmesh.ops.dissolve_limit(bm, angle_limit=angle, verts=bm.verts[:] if FAR else [], edges=edges)
        bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method='BEAUTY', ngon_method='BEAUTY')
        bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=bm.edges[:])
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
        bm.normal_update()
        normals = []
        for f in bm.faces:
            u, v = ATLAS['swatches'][NAMES[f[self.swatch]]]
            for l in f.loops:
                if f.material_index == TRIM and not f[self.signed]: l[self.uv].uv = (u, 1 - v)
                n = Vector(l.vert[self.normal])
                if f[self.hard] or n.length < 0.1:
                    n = sum((g.normal * g.calc_area() for g in l.vert.link_faces if g.normal.dot(f.normal) > 0.76), Vector())
                normals.append((n.normalized() if n.length > 1e-12 else f.normal).to_tuple())
            f.smooth = True
        mesh = bpy.data.meshes.new(name)
        bm.to_mesh(mesh)
        for m in materials: mesh.materials.append(m)
        mesh.normals_split_custom_set(normals)
        bm.free()
        return mesh

NAMES = list(ATLAS['swatches'])


def spread(half, r, flat, arc=3):
    """Where to put grid lines along a side of a rounded box: evenly on the flat, then round the corners."""
    inner = half - r
    middle = [lerp(-inner, inner, i / flat) for i in range(flat + 1)]
    ends = [inner + r * math.tan(math.pi / 4 * (i + 1) / arc) for i in range(arc)]
    return [-e for e in reversed(ends)] + middle + ends

def rounded_box(shell, half, r, flats, shape, arc=3, skip=()):
    """A box with rounded edges, each point then moved by shape(x, u, z)."""
    if FAR: arc = max(1, arc - 1)
    lines = [spread(h, r, n, arc) for h, n in zip(half, flats)]
    made = {}
    def vert(p):
        key = tuple(round(c, 6) for c in p)
        if key not in made:
            q = Vector([clamp(c, -(h - r), h - r) for c, h in zip(p, half)])
            d = Vector(p) - q
            x, u, z = shape(*(q + d.normalized() * r))
            made[key] = shell.bm.verts.new((x, -u, z))
        return made[key]
    for axis in range(3):
        a, b = [i for i in range(3) if i != axis]
        for side in (-1, 1):
            if (axis, side) in skip: continue
            for i in range(len(lines[a]) - 1):
                for j in range(len(lines[b]) - 1):
                    def at(s, t):
                        p = [0, 0, 0]; p[axis] = side * half[axis]; p[a] = lines[a][s]; p[b] = lines[b][t]
                        return vert(p)
                    vs = [at(i, j), at(i + 1, j), at(i + 1, j + 1), at(i, j + 1)]
                    # y is -u, which turns faces over once more.
                    if (side > 0) == (axis != 1): vs.reverse()
                    shell.bm.faces.new(vs)

def box(x, u, z, bevel=0.0, steps=1):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Diagonal((x, u, z, 1)))
    if bevel and not FAR: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=steps, profile=0.5, affect='EDGES')
    return bm

def lathe(profile, steps, closed=False):
    """Turn (radius, x) points about the x axis. For the faces to look outwards, start at the middle of the +x face and go round to -x."""
    if FAR: steps = max(8, steps // 2)
    bm = bmesh.new()
    rings = [[bm.verts.new((x, r * math.sin(k * math.tau / steps), r * math.cos(k * math.tau / steps))) for k in range(steps)] if r > 1e-6
             else [bm.verts.new((x, 0, 0))] * steps for r, x in profile]
    for a, b in list(zip(rings, rings[1:])) + ([(rings[-1], rings[0])] if closed else []):
        for k in range(steps):
            vs = list(dict.fromkeys([a[k], a[(k + 1) % steps], b[(k + 1) % steps], b[k]]))
            if len(vs) > 2: bm.faces.new(vs)
    return bm


# ---------------------------------------------------------------- the car

def wheel(c, materials):
    """Outer face towards +x, turning about its own middle."""
    r, w, rim = c['wheel'], c['tyre'] / 2, c['rim']
    s = Shell()
    if FAR:
        s.add(lathe([(rim, w * .9), (lerp(rim, r, .6), w), (r, w * .7), (r, -w * .8), (rim, -w)], 24), swatch='rubber')
        face, count = bmesh.new(), c['spokes'][0]
        gaps = bmesh.new()
        for bm, start in ((face, -.5), (gaps, .5)):
            for k in range(count):
                a, b = (start + 2 * k) * math.pi / count, (start + 2 * k + 1) * math.pi / count
                bm.faces.new([bm.verts.new((w * .75, 0, 0)), *(bm.verts.new((w * .75, rim * math.sin(t), rim * math.cos(t))) for t in (b, a))])
            bm.normal_update()
            if next(iter(bm.faces)).normal.x < 0: bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        s.add(face, swatch=c['alloy']).add(gaps, swatch='gap' if c['alloy'] == 'dark_alloy' else 'dark_alloy')
        return s.finish('wheel_far', materials)
    s.add(lathe([(rim - .012, w * .8), (rim + .012, w * .96), (lerp(rim, r, .55), w * 1.05), (r - .022, w * .96), (r - .004, w * .74), (r, w * .3),
                 (r - .007, w * .27), (r - .007, w * .2), (r, w * .17), (r, -w * .17), (r - .007, -w * .2), (r - .007, -w * .27), (r, -w * .3),
                 (r - .004, -w * .74), (r - .022, -w * .96), (rim, -w * .9)], 32), swatch='rubber')
    s.add(lathe([(rim - .05, -w * .6), (rim - .03, w * .55), (rim - .022, w * .84), (rim + .004, w * .9), (rim + .006, w * .8)], 32), swatch=c['alloy'])
    s.add(lathe([(rim * .3, w * .12), (rim * .72, w * .12), (rim * .72, 0)], 24), swatch='disc')
    s.add(lathe([(0, -w * .5), (rim - .045, -w * .5)], 16), swatch='under')
    s.add(box(.05, .075, .15, .012, 1), swatch='caliper', at=(w * .12, -rim * .62, 0))
    s.add(lathe([(0, w * .8), (.03, w * .78), (.035, w * .72), (.07, w * .66), (.075, w * .45)], 16), swatch=c['alloy'])
    spokes, pair = c['spokes']
    for k in range(spokes):
        for lean in ((-pair, pair) if pair else (0,)):
            bm = bmesh.new()
            a0, a1 = lean * .45, lean
            wide0, wide1 = .021 if pair else .034, .017 if pair else .028
            top = [(-wide0, .05, w * .70, a0), (wide0, .05, w * .70, a0), (wide1, rim - .025, w * .80, a1), (-wide1, rim - .025, w * .80, a1)]
            def at(t, rad, x, a): return (x, rad * math.sin(a) + t * math.cos(a), rad * math.cos(a) - t * math.sin(a))
            f = [bm.verts.new(at(t * .78, rad, x, a)) for t, rad, x, a in top]
            m = [bm.verts.new(at(t, rad, x - .010, a)) for t, rad, x, a in top]
            b = [bm.verts.new(at(t, rad, x - .042, a)) for t, rad, x, a in top]
            bm.faces.new(f)
            for i, j in ((1, 2), (3, 0)):
                bm.faces.new([f[i], f[j], m[j], m[i]][::-1]); bm.faces.new([m[i], m[j], b[j], b[i]][::-1])
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
            if bm.faces[:][0].normal.x < 0: bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
            s.add(bm, swatch=c['alloy'], turn=Matrix.Rotation(k * math.tau / spokes, 4, 'X'))
    return s.finish('wheel', materials)


def build(c, materials):
    hw, hl = c['width'] / 2, c['length'] / 2
    top, bottom = curve(c['top']), curve(c['bottom'])
    side = curve(c.get('side', [(0, .925), (.16, .965), (.42, .984), (.60, .989), (.70, 1.0), (.77, .984), (1, .93)]))
    nose, tail = curve(c['nose']), curve(c['tail'])
    axles, r, arch = c['axles'], c['wheel'], c['arch']

    # Lower body
    low = Shell()
    def lower(x, u, z):
        s, w, t = u / hl, x / hw, clamp((z + .35) / .7)
        zz = lerp(bottom(u), top(u), t) - c.get('crown', .045) * w * w * t ** 3
        x *= side(t) * (1 - c.get('taper', (.07, .06))[0 if s > 0 else 1] * abs(s) ** 4)
        f, b = smooth(.5, 1, s), smooth(.55, 1, -s)
        uu = u + f * (nose(t) - c['bow'][0] * abs(w) ** 2.6) - b * (tail(t) - c['bow'][1] * abs(w) ** 2.6)
        if abs(w) > .7:
            for a in axles:
                x += math.copysign(c.get('flare', .022) * smooth(arch + .2, arch, math.hypot(uu - a, zz - r)), x)
        return x, uu, zz
    rounded_box(low, (hw, hl, .35), .085, (3, 12, 4) if FAR else (8, 32, 9), lower)
    low.settle()
    plain = low.tree()                      # the uncut body, to lay things on
    def on(way, x, u, z):
        """Where a line towards the car meets the body, as (x, u, z)."""
        start, d = {'side': ((3, -u, z), (-1, 0, 0)), 'front': ((x, -5, z), (0, 1, 0)), 'back': ((x, 5, z), (0, -1, 0)), 'top': ((x, -u, 3), (0, 0, -1))}[way]
        h = plain.ray_cast(Vector(start), Vector(d))[0]
        return (h.x, -h.y, h.z)
    N = lambda f: f.normal
    C = lambda f: f.calc_center_median()
    sides = lambda f: abs(N(f).x) > .45 and N(f).z < .8
    front = lambda f: N(f).y < -.03 and C(f).y < -hl * .55
    back = lambda f: N(f).y > .12 and C(f).y > hl * .55
    up = lambda f: N(f).z > .5
    circle = lambda u, rad, n=12 if FAR else 28: [(u + rad * math.cos(k * math.tau / n), r + rad * math.sin(k * math.tau / n)) for k in range(n)]

    low.paint(low.region([(-hl - .1, -.1), (hl + .1, -.1), (hl + .1, c['skirt']), (-hl - .1, c['skirt'])], 'side', lambda f: True), TRIM, 'plastic')
    low.paint([f for f in low.bm.faces if N(f).z < -.7], TRIM, 'under')
    for a in axles:
        if c.get('cladding'):
            low.paint(low.region(circle(a, arch + c['cladding']), 'side', sides), TRIM, 'plastic')
        for sgn in (1, -1):
            hole = low.region(circle(a, arch), 'side', lambda f: C(f).x * sgn > hw * .55)
            edge = {e for f in hole for e in f.edges if any(g not in hole for g in e.link_faces)}
            bmesh.ops.delete(low.bm, geom=list(hole), context='FACES_ONLY')
            out = bmesh.ops.extrude_edge_only(low.bm, edges=[e for e in edge if e.is_valid])['geom']
            for v in (g for g in out if isinstance(g, bmesh.types.BMVert)): v.co.x = sgn * hw * .55
            walls = [g for g in out if isinstance(g, bmesh.types.BMFace)]
            for f in walls:
                f.normal_update()
                m = C(f)
                if N(f).dot(Vector((0, -a, r)) - Vector((0, m.y, m.z))) < 0: f.normal_flip()
                f[low.hard] = 1
            low.paint(walls, TRIM, 'under')
            disc = bmesh.new()
            vs = [disc.verts.new((0, -(u - a), z - r)) for u, z in circle(a, arch + .01)]
            disc.faces.new(vs if sgn < 0 else vs[::-1])
            disc.normal_update()
            if disc.faces[:][0].normal.x * sgn < 0: bmesh.ops.reverse_faces(disc, faces=disc.faces[:])
            low.add(disc, swatch='under', at=(sgn * hw * .55, a, r))
    low.bm.normal_update()

    # Cabin
    cab, z0, z1 = c['cabin'], c['belt'] - .06, c['height']
    (f0, b0), (f1, b1) = cab['foot'], cab['roof']
    lean = curve([(0, 0), (.5, .53), (.85, .93), (1, 1)])
    ends = lambda z: (lerp(f0, f1, lean(clamp((z - z0) / (z1 - z0)))), lerp(b0, b1, lean(clamp((z - z0) / (z1 - z0)))))
    glasshouse = Shell()
    def upper(x, u, z):
        w, s, t = x / .7, u, clamp(z + .5)
        f, b = lerp(f0, f1, lean(t)), lerp(b0, b1, lean(t))
        half = lerp(cab['wide'], cab['narrow'], t ** 1.15) * (1 - .07 * abs(s) ** 3)
        uu = lerp(b, f, (s + 1) / 2)
        uu -= abs(w) ** 2.4 * (cab['bow'][0] * smooth(.4, 1, s) - cab['bow'][1] * smooth(.4, 1, -s))
        dome = (c.get('dome', .035) * (w * w) + .03 * s * s) * t ** 4
        return w * half, uu, lerp(z0, z1, t) - dome
    rounded_box(glasshouse, (.7, 1, .5), .09, (3, 5, 3) if FAR else (8, 14, 6), upper, skip={(2, -1)})
    glasshouse.settle()
    # The opening under it, so that you can see in.
    shows = []
    for v in glasshouse.bm.verts:
        hit = plain.ray_cast(Vector((v.co.x, v.co.y, 3)), Vector((0, 0, -1)))[0]
        if hit and v.co.z > hit.z + .004: shows.append((v.co.x, -v.co.y))
    foot = grown([shows[i] for i in convex_hull_2d(shows)], -.035)
    if not FAR: bmesh.ops.delete(low.bm, geom=low.region(foot, 'top', up), context='FACES')

    g = glasshouse
    flank = lambda f: abs(N(f).x) > .2 and N(f).z < .9
    belt, head = c['belt'] + .022, z1 - cab.get('header', .085)
    post = cab['posts']                     # widths of the front and rear pillars
    swept = [b * .72 for b in cab['bow']]     # the screens curve back this far by the time they reach the sides
    dlo = [(ends(belt)[0] - post[0] - swept[0], belt), (ends(head)[0] - post[0] - swept[0], head), (ends(head)[1] + max(post[1], swept[1] + .03), head), (ends(belt)[1] + post[2], belt)]
    g.paint(g.region(rounded(grown(dlo, .014), .05), 'side', flank), TRIM, 'gloss')
    g.paint(g.region(rounded(dlo, .045), 'side', flank), TRIM, 'gloss')
    if c.get('chrome'): g.line([dlo[0], dlo[3]], 'side', flank, .016, 'chrome')
    marks = [dlo[0][0]] + cab['pillars'] + [dlo[3][0]]
    def slope(a, b, z): return lerp(a[0], b[0], (z - a[1]) / (b[1] - a[1]))
    glass = []
    for i in range(len(marks) - 1):
        def fence(z):
            f = slope(dlo[0], dlo[1], z) if i == 0 else min(marks[i] - .032, slope(dlo[0], dlo[1], z))
            b = slope(dlo[3], dlo[2], z) if i == len(marks) - 2 else max(marks[i + 1] + .032, slope(dlo[3], dlo[2], z))
            return f, b
        (fa, ba), (fb, bb) = fence(belt), fence(head)
        pane = [(fa, belt), (fb, head), (bb, head), (ba, belt)]
        if fb - bb < .03:                    # the pillar cuts the corner off
            z = belt + (head - belt) * (fa - ba) / ((fa - ba) - (fb - bb)) * .9
            fb, bb = fence(z); pane = [(fa, belt), (fb, z), (bb, z), (ba, belt)]
        glass += g.region(rounded(grown(pane, -.012), .035), 'side', flank)
    screens = []
    for way, look, edge in ((1, front_glass, 0), (-1, back_glass, 1)):
        zb, zt = c['belt'] + cab['screens'][edge][0], z1 - cab['screens'][edge][1]
        half = lambda z: lerp(cab['wide'], cab['narrow'], clamp((z - z0) / (z1 - z0))) - cab['screens'][edge][2]
        pane = [(half(zb), zb), (half(zt), zt), (-half(zt), zt), (-half(zb), zb)]
        frame = g.region(rounded(grown(pane, .02), .07), 'front', lambda f: look(f) and f.material_index == PAINT)
        g.paint(frame, TRIM, 'gloss')
        frame = set(frame)
        screens.append(g.region(rounded(pane, .06), 'front', lambda f: f in frame))
    glass += screens[0] + screens[1]
    g.paint(glass, TRIM if FAR else GLASS, 'far_glass')
    # The lining: what you see of the roof and pillars from inside.
    if not FAR:
        g.bm.normal_update()
        lining = bmesh.new(); seen = {}
        for f in g.bm.faces:
            if f.material_index == GLASS: continue
            for v in f.verts:
                if v not in seen: seen[v] = lining.verts.new(v.co - Vector(v[g.normal]) * .016)
            lining.faces.new([seen[v] for v in f.verts][::-1])
        bmesh.ops.dissolve_limit(lining, angle_limit=.12, verts=lining.verts[:], edges=lining.edges[:])
        g.sink([f for f in g.bm.faces if f.material_index == GLASS], .005, 'gloss')
        g.add(lining, swatch='headliner' if c.get('light_cabin', True) else 'cabin')

    # Doors, bonnet and boot
    d = c['doors']; lines = low.line
    sill = c['skirt'] + .045
    belt_at = lambda u: top(u) - .005
    for u0, u1, foot0, foot1 in d:
        lines([(u0, belt_at(u0)), (u0, lerp(sill, belt_at(u0), .45)), (foot0, sill + .03), (foot0 - .04, sill), (foot1 + .04, sill), (foot1, sill + .03),
               (u1, lerp(sill, belt_at(u1), .5)), (u1, belt_at(u1))], 'side', sides)
        zc = lerp(sill, belt_at(u1), .80)
        x, _, _ = on('side', 0, u1 + .16, zc)
        if not FAR: low.add(box(.026, .17, .026, .010), PAINT if not c.get('chrome') else TRIM, 'chrome', at=(x + .012, u1 + .15, zc), mirror=True)
        low.paint(low.region(rounded([(u1 + .09, zc - .028), (u1 + .21, zc - .028), (u1 + .21, zc + .028), (u1 + .09, zc + .028)], .02), 'side', sides), TRIM, 'gap')
    hood = c['hood']
    for sgn in (1, -1):
        lines([(sgn * hood['wide'][0], hood['at'][0]), (sgn * hood['wide'][1], hood['at'][1])], 'top', up)
        if c.get('boot'):
            b = c['boot']
            lines([(sgn * b['wide'], b['at'][0]), (sgn * b['wide'], b['at'][1])], 'top', up)
    lines([(-hood['wide'][1], hood['at'][1]), (hood['wide'][1], hood['at'][1])], 'top', up)
    lines([(-hood['wide'][0] - .02, hood['at'][0]), (hood['wide'][0] + .02, hood['at'][0])], 'top', up, .05, 'plastic')
    fuel = c['fuel']
    lines(rounded([(fuel[0] - .07, fuel[1] - .07), (fuel[0] + .07, fuel[1] - .07), (fuel[0] + .07, fuel[1] + .07), (fuel[0] - .07, fuel[1] + .07)], .03, 2) + [(fuel[0] - .07, fuel[1] - .04)],
          'side', lambda f: sides(f) and C(f).x < 0, .005)
    # Bumper seams
    F, B = c['front'], c['back']
    lines([(axles[0] + arch * .7, F['seam']), (hl, F['seam'])], 'side', lambda f: sides(f) and C(f).y < 0, .005)
    lines([(axles[1] - arch * .7, B['seam']), (-hl, B['seam'])], 'side', lambda f: sides(f) and C(f).y > 0, .005)
    lines([(-hw, B['seam']), (hw, B['seam'])], 'front', back, .006)
    if B.get('hatch'):
        for sgn in (1, -1): lines([(sgn * B['hatch'], B['seam']), (sgn * B['hatch'], c['belt'] + .1)], 'front', back, .006)

    def patch(shape, look, swatch, sunk=0, r=.02, both=True, wall='gap'):
        for sgn in (1, -1) if both else (1,):
            faces = set(low.region(rounded([(sgn * x, z) for x, z in shape], r), 'front', look))
            # Stop short of the wheel arches.
            ahead = [(axles[0] + arch + .05, -1), (hl + 1, -1), (hl + 1, 3), (axles[0] + arch + .05, 3)] if look is front else [(axles[1] - arch - .05, -1), (-hl - 1, -1), (-hl - 1, 3), (axles[1] - arch - .05, 3)]
            faces = low.region(ahead, 'side', lambda f: f in faces)
            low.paint(faces, TRIM, swatch)
            if sunk: low.sink(faces, sunk, wall)
    for shape in F.get('grille', []):
        patch(grown(shape, .014), front, F.get('frame', 'gloss'), r=.035, both=False)
        # From afar, chrome bars and the dark behind them run together.
        patch(shape, front, 'dark_alloy' if FAR and F.get('bar') == 'chrome' else 'gap', .03, .03, False)
        zs, xs = [p[1] for p in shape], [abs(p[0]) for p in shape]
        n = 0 if FAR else F.get('bars', 4)
        for k in range(n):
            z = lerp(min(zs), max(zs), (k + 1) / (n + 1))
            half = lerp(xs[0], xs[2], (z - min(zs)) / (max(zs) - min(zs))) - .012
            strip(low, [on('front', x, 0, z) for x in [lerp(-half, half, i / 10) for i in range(11)]], .011, .012, F.get('bar', 'gloss'))
    for shape in F.get('vents', []): patch(shape, front, 'gap', .025, .02)
    patch(F['lamp'], front, 'gloss', .0, .03)
    for shape in F['leds']: patch(shape, front, 'led', 0, .008)
    for shape in F.get('lenses', []): patch(shape, front, 'lens', -.004, .03, wall='chrome')
    for shape in F.get('amber', []): patch(shape, front, 'amber', 0, .01)
    if B.get('panel'): patch(B['panel'], back, B.get('panel_in', 'plastic'), .012, .03, False)
    if B.get('bar'): patch(B['bar'], back, 'tail', 0, .012, False)
    patch(B['lamp'], back, 'tail', -.004, .03, wall='tail')
    for shape in B['leds']: patch(shape, back, 'tail_led', 0, .008)
    for shape in B.get('white', []): patch(shape, back, 'lens', 0, .008)
    if c.get('mould'):
        low.line([(axles[1] + arch + .06, c['mould']), (axles[0] - arch - .06, c['mould'])], 'side', sides, .03, 'plastic')
    for (outline, material, swatch) in c.get('livery', []):
        # Livery goes on the paint only.
        low.paint(low.region(outline, 'side', lambda f: sides(f) and f.material_index == PAINT), material, swatch)

    # Put on afterwards
    for way, z, sgn in (('front', F['plate'], 1), ('back', B['plate'], -1)):
        _, u, _ = on(way, 0, 0, z)
        low.add(box(.40, .018, .115, .006, 1), swatch='plastic', at=(0, u + sgn * .008, z))
        plate = BVHTree.FromPolygons([Vector((x, -(u + sgn * .018), z + y)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))], [(0, 1, 2, 3)])
        low.sign('plate', plate, (0, z), (.375, .094), 'front', sgn, .001, (1, 1))
    for z, sgn, way in ((F['badge'], 1, 'front'), (B['badge'], -1, 'back')):
        _, u, _ = on(way, 0, 0, z)
        if not FAR: low.add(lathe([(0, .017), (.036, .017), (.044, .012), (.044, 0)], 20), swatch='chrome', at=(0, u - sgn * .004, z), turn=Matrix.Rotation(-sgn * math.pi / 2, 4, 'Z'))
    for x in [] if FAR else c.get('pipes', []):
        _, u, _ = on('back', x, 0, c['skirt'] + .03)
        low.add(lathe([(0, -.05), (.027, -.05), (.027, .05), (.034, .05), (.034, -.10)], 16), swatch='chrome', at=(x, u + .02, c['skirt'] - .005), turn=Matrix.Rotation(math.pi / 2, 4, 'Z'), mirror=True)

    mz, mu = c['belt'] + .085, ends(c['belt'] + .085)[0] - c.get('mirror', .27)
    mx = hw + .005
    for sgn in (1, -1):
        m = Shell()
        rounded_box(m, (.105, .06, .07), .045, (1, 1, 1), lambda x, u, z: (sgn * (x + mx), u * (1 - .25 * x / .105) + mu - .25 * (x + .105) * .4, z * (1 + .12 * x / .105) + mz), arc=2)
        if sgn < 0: bmesh.ops.reverse_faces(m.bm, faces=m.bm.faces[:])
        low.add(m.bm, PAINT if not c.get('dark_mirrors') else TRIM, 'gloss')
        look = box(.155, .004, .095, .0)
        low.add(look, swatch='mirror', at=(sgn * mx, mu - .083, mz), turn=Matrix.Rotation(sgn * .1, 4, 'Z'))
        low.add(box(.12, .05, .022, .006, 1), swatch='gloss', at=(sgn * (mx - .115), mu + .005, mz - .055))
    if c.get('rails'):
        tree = glasshouse.tree()
        for sgn in (1, -1):
            line = []
            last = 4 if FAR else 12
            for i in range(last + 1):
                u = lerp(b1 + .12, f1 - .12, i / last)
                h = tree.ray_cast(Vector((sgn * (cab['narrow'] - .07), -u, 3)), Vector((0, 0, -1)))[0]
                line.append((h.x, u, h.z + (.028 if 0 < i < last else 0)))
            strip(glasshouse, line, .028, .022, c['rails'], 'z')
    if c.get('fin', True) and not FAR:
        h = glasshouse.tree().ray_cast(Vector((0, -(b1 + .16), 3)), Vector((0, 0, -1)))[0]
        fin = box(.035, .15, .06, .0)
        for v in fin.verts:
            if v.co.z > 0: v.co.x *= .3; v.co.y = v.co.y * .35 + .045
        glasshouse.add(fin, PAINT, at=(0, b1 + .16, h.z + .024))
    if c.get('spoiler'):
        x, dz, reach = c['spoiler']
        h = glasshouse.tree().ray_cast(Vector((0, -(b1 + .05), 3)), Vector((0, 0, -1)))[0]
        wing = Shell(); rounded_box(wing, (x, reach, .016), .014, (3, 1, 1) if FAR else (8, 2, 1), lambda a, u, z: (a, u - .05 * (a / x) ** 2 * (-u / reach) + b1 - reach * .55, z * (1 - .3 * (u < 0)) + h.z - .012 + dz - c.get('dome', .035) * (a / cab['narrow']) ** 2), arc=2)
        glasshouse.add(wing.bm, PAINT)
    if not FAR: inside(c, low, glasshouse)
    if c.get('extra'): c['extra'](c, low, glasshouse, plain)

    # Together
    name = c['name'].replace('-', '_')
    parent = bpy.data.objects.new('far' if FAR else 'near', None)
    bpy.context.collection.objects.link(parent)
    for part, s in (('body', low), ('cabin', glasshouse)):
        o = bpy.data.objects.new(f'{name}_{part}', s.finish(f'{name}_{part}', materials))
        bpy.context.collection.objects.link(o); o.parent = parent
    mesh = wheel(c, materials)
    for end, a in zip(('front', 'rear'), axles):
        for hand, sgn in (('left', 1), ('right', -1)):
            o = bpy.data.objects.new(f'{name}_wheel_{end}_{hand}', mesh)
            o.location = (sgn * (hw * c.get('track', .955) - c['tyre'] / 2), -a, r)
            if sgn < 0: o.rotation_euler = (0, 0, math.pi)
            bpy.context.collection.objects.link(o); o.parent = parent
    if FAR:                                  # all one object, so that it is quick to draw
        bpy.ops.object.select_all(action='DESELECT')
        for o in parent.children:
            o.select_set(True); bpy.context.view_layer.objects.active = o; o.data = o.data.copy()
        bpy.ops.object.join()
    return parent

def inside(c, low, glasshouse):
    cab = c['cabin']
    (f0, b0), (f1, b1) = cab['foot'], cab['roof']
    # Wipers
    screen = glasshouse.tree()
    for x0, x1 in ((.50, -.06), (-.10, -.62)):
        pts = []
        for i in range(5):
            h = screen.ray_cast(Vector((lerp(x0, x1, i / 4), -4, c['belt'] + cab['screens'][0][0] + .012 + .035 * i / 4)), Vector((0, 1, 0)))[0]
            pts.append((h.x, -h.y + .008, h.z + .004))
        strip(glasshouse, pts, .012, .012, 'gap', 'z')

    # Inside
    floor, deep = c['skirt'] + .06, cab['wide'] - .055
    room = bmesh.new()
    lo = [(-1, f0 - .10), (1, f0 - .10), (1, b0 + .16), (-1, b0 + .16)]
    a = [room.verts.new((x * deep, -u, c['belt'] - .03)) for x, u in lo]
    b = [room.verts.new((x * deep * .97, -u, floor)) for x, u in lo]
    room.faces.new(b)
    for i in range(4): room.faces.new([a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i]])
    for f in room.faces:
        f.normal_update()
        if f.normal.dot(Vector((0, -(f0 + b0) / 2, c['belt'])) - f.calc_center_median()) < 0: f.normal_flip()
    low.add(room, swatch='cabin')
    seat_z = c['belt'] - .42
    dash = f0 - .40
    low.add(box(deep * 1.9, .36, .20, .05), swatch='cabin', at=(0, dash + .03, c['belt'] - .115))
    low.add(box(.24, .015, .12, .0), swatch='screen', at=(0, dash - .16, c['belt'] - .04))
    ring = lathe([(.165 + .013 * math.cos(k * math.tau / 6), .013 * -math.sin(k * math.tau / 6)) for k in range(6)], 20, closed=True)
    tilt = Matrix.Rotation(math.radians(-24), 4, 'X') @ Matrix.Rotation(math.pi / 2, 4, 'Z')
    low.add(ring, swatch='gloss', at=(.36, dash - .26, c['belt'] - .06), turn=tilt)
    low.add(box(.29, .025, .05, .008, 1), swatch='cabin', at=(.36, dash - .255, c['belt'] - .06), turn=Matrix.Rotation(math.radians(-24), 4, 'X'))
    cloth = c.get('seat', 'seat')
    def chair(x, u, wide):
        low.add(box(wide, .50, .16, .05), swatch=cloth, at=(x, u, seat_z))
        back = Matrix.Rotation(math.radians(-14), 4, 'X')
        low.add(box(wide, .13, .60, .05), swatch=cloth, at=(x, u - .30, seat_z + .30), turn=back)
    row = c['seats']
    for x in (.36, -.36):
        chair(x, row[0], .48)
        low.add(box(.25, .085, .17, .035), swatch=cloth, at=(x, row[0] - .40, seat_z + .67))
    if len(row) > 1:
        chair(0, row[1], deep * 1.8)
        for x in (.38, -.38): low.add(box(.23, .08, .14, .03), swatch=cloth, at=(x, row[1] - .37, seat_z + .60))

def front_glass(f): return f.normal.y < -.02 and abs(f.normal.x) < .97
def back_glass(f): return f.normal.y > .02 and abs(f.normal.x) < .97

def strip(shell, points, tall, deep, swatch, up='z'):
    """A square bar along points (x, u, z)."""
    bm = bmesh.new(); rings = []
    pts = [Vector((x, -u, z)) for x, u, z in points]
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        n = d.cross(Vector((0, 0, 1))).normalized(); t = n.cross(d)
        rings.append([bm.verts.new(p + n * a * deep / 2 + t * b * tall / 2) for a, b in ((1, 1), (1, -1), (-1, -1), (-1, 1))])
    for a, b in zip(rings, rings[1:]):
        for k in range(4): bm.faces.new([a[k], b[k], b[(k + 1) % 4], a[(k + 1) % 4]])
    bm.faces.new(rings[0]); bm.faces.new(rings[-1][::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    shell.add(bm, swatch=swatch)


# ---------------------------------------------------------------- output

def make_materials(colour):
    def srgb(h): return [((int(h[i:i + 2], 16) / 255 + .055) / 1.055) ** 2.4 if int(h[i:i + 2], 16) > 10 else int(h[i:i + 2], 16) / 255 / 12.92 for i in (1, 3, 5)] + [1]
    def new(name):
        m = bpy.data.materials.new(name); m.use_nodes = True; m.use_backface_culling = True
        return m, m.node_tree.nodes['Principled BSDF'], m.node_tree
    paint, p, _ = new('paint')
    p.inputs['Base Color'].default_value = srgb(colour); p.inputs['Metallic'].default_value = .5; p.inputs['Roughness'].default_value = .27
    glass, p, _ = new('glass')
    p.inputs['Base Color'].default_value = srgb('#0d1418'); p.inputs['Roughness'].default_value = .05; p.inputs['Alpha'].default_value = .55
    glass.surface_render_method = 'BLENDED'
    trim, p, tree = new('trim')
    def image(file, colour):
        n = tree.nodes.new('ShaderNodeTexImage'); n.image = bpy.data.images.load(os.path.join(SHEET, file), check_existing=True)
        n.image.colorspace_settings.name = 'sRGB' if colour else 'Non-Color'
        return n
    tree.links.new(image('color.png', True).outputs[0], p.inputs['Base Color'])
    split = tree.nodes.new('ShaderNodeSeparateColor'); tree.links.new(image('surface.png', False).outputs[0], split.inputs[0])
    tree.links.new(split.outputs['Green'], p.inputs['Roughness']); tree.links.new(split.outputs['Blue'], p.inputs['Metallic'])
    tree.links.new(image('glow.png', True).outputs[0], p.inputs['Emission Color']); p.inputs['Emission Strength'].default_value = 1
    return [paint, glass, trim]

def picture(path, eye, look, lens=50):
    scene = bpy.context.scene
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); scene.collection.objects.link(cam)
    cam.location = eye; cam.data.lens = lens
    cam.rotation_euler = (Vector(look) - Vector(eye)).to_track_quat('-Z', 'Y').to_euler()
    scene.camera = cam; scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)

def studio():
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'; scene.cycles.samples = 24; scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 960, 560
    scene.view_settings.view_transform = 'AgX'
    world = bpy.data.worlds.new('sky'); scene.world = world; world.use_nodes = True
    t = world.node_tree; bg = t.nodes['Background']
    ramp, co, sep = t.nodes.new('ShaderNodeValToRGB'), t.nodes.new('ShaderNodeTexCoord'), t.nodes.new('ShaderNodeSeparateXYZ')
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = .48, (.16, .15, .14, 1); e[1].position, e[1].color = .53, (.85, .9, .95, 1)
    top = ramp.color_ramp.elements.new(1); top.color = (.25, .42, .7, 1)
    add = t.nodes.new('ShaderNodeMapRange'); add.inputs[1].default_value = -1
    t.links.new(co.outputs['Generated'], sep.inputs[0]); t.links.new(sep.outputs[2], add.inputs[0]); t.links.new(add.outputs[0], ramp.inputs[0]); t.links.new(ramp.outputs[0], bg.inputs[0])
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); sun.data.energy = 3; sun.data.angle = .05; sun.rotation_euler = (.7, .35, 0); scene.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=60); ground = bpy.context.object; ground.name = 'ground'
    m = bpy.data.materials.new('ground'); m.use_nodes = True; m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (.12, .12, .12, 1); ground.data.materials.append(m)

def main():
    sys.path.insert(0, HERE)
    from designs import DESIGNS
    os.makedirs(OUT, exist_ok=True); os.makedirs(WORK, exist_ok=True)
    args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    shots = '--pictures' in args
    only = [a for a in args if not a.startswith('--')]
    for name, c in DESIGNS.items():
        if only and name not in only: continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        c['name'] = name
        global FAR
        materials = make_materials(c['colour'])
        both = []
        for FAR in (False, True): both.append(build(c, materials))
        FAR = False
        bpy.ops.object.select_all(action='DESELECT')
        for parent in both:
            for o in [parent, *parent.children]: o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, f'{name}.glb'), export_format='GLB', use_selection=True, export_animations=False, export_yup=True)
        print(f'CAR {name}:', *(f'{p.name} {sum(len(o.data.polygons) for o in p.children)}' for p in both), 'triangles')
        for o in both[1].children: o.hide_render = True; o.hide_set(True)
        if shots:
            studio()
            h = c['height']
            picture(os.path.join(WORK, f'{name}-front.png'), (4.1, -5.0, 1.75), (0, -.1, h * .42))
            picture(os.path.join(WORK, f'{name}-back.png'), (-3.9, 5.2, 2.0), (0, .1, h * .42))
            if '--side' in args: picture(os.path.join(WORK, f'{name}-side.png'), (9.5, 0, 1.0), (0, 0, h * .5), 60)
        bpy.ops.file.pack_all()
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, f'{name}.blend'), compress=True)

if __name__ == '__main__': main()
