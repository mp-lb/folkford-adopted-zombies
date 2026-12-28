"""Models the panel van, with the same tools and colour sheet as the cars, and writes art/cars/car-van.glb. Run cars.py afterwards.
Run: blender -b --factory-startup -P van.py [-- FOLDER for a quick look]
Needs the ingameedit project beside this one (or its path in INGAMEEDIT), with its cars built once. Nothing there is changed.
It must fit the box in game/core/yard.gd: 4.6 m long, 1.8 m wide and 2.1 m high, give or take a bumper."""
import bmesh, bpy, importlib.util, math, os, sys
from mathutils import Matrix, Vector
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.abspath(HERE + '/../cars/car-van.glb')
TOOLS = os.path.join(os.environ.get('INGAMEEDIT', HERE + '/../../../ingameedit'), 'tools/library/cars')
spec = importlib.util.spec_from_file_location('modeller', TOOLS + '/cars.py'); M = importlib.util.module_from_spec(spec); sys.dont_write_bytecode = True; spec.loader.exec_module(M)
PAINT, GLASS, TRIM, PANEL = M.PAINT, M.GLASS, M.TRIM, 3   # PANEL is paint that cars.py must not simplify

def steel_wheel(c, materials):
    """A pressed steel wheel with round holes and a plain cap. Outer face towards +x."""
    r, w, rim = c['wheel'], c['tyre'] / 2, c['rim']; s = M.Shell()
    if M.FAR:
        s.add(M.lathe([(rim, w * .9), (M.lerp(rim, r, .6), w), (r, w * .7), (r, -w * .8), (rim, -w)], 24), swatch='rubber')
        s.add(M.lathe([(0, w * .60), (.066, w * .54), (.10, w * .34), (rim - .034, w * .34), (rim, w * .92)], 24), swatch='alloy')
        return s.finish('wheel_far', materials)
    s.add(M.lathe([(rim, w * .92), (M.lerp(rim, r, .55), w * 1.05), (r - .018, w * .92), (r, w * .6), (r, -w * .8), (rim, -w)], 28), swatch='rubber')
    s.add(M.lathe([(0, w * .62), (.058, w * .62), (.07, w * .38), (.10, w * .34), (.125, w * .50), (rim - .05, w * .44), (rim - .034, w * .30), (rim - .026, w * .84), (rim + .003, w * .93)], 28), swatch='alloy')
    def dot(radius, x, out, turn, swatch, n):
        bm = bmesh.new(); f = bm.faces.new([bm.verts.new((0, radius * math.sin(k * math.tau / n), radius * math.cos(k * math.tau / n))) for k in range(n)]); f.normal_update()
        if f.normal.x < 0: f.normal_flip()
        s.add(bm, swatch=swatch, at=(x, 0, 0), turn=Matrix.Rotation(turn * math.tau, 4, 'X') @ Matrix.Translation((0, 0, out)))
    for k in range(10): dot(.018, w * .485, .150, k / 10, 'gap', 8)
    for k in range(5): dot(.010, w * .40, .088, (k + .5) / 5, 'dark_alloy', 6)
    return s.finish('wheel', materials)
M.wheel = steel_wheel

# The bonnet is short and falls away, so the seats and dashboard stay further back than in a car.
room = M.inside
def inside(c, low, cab): room({**c, 'cabin': {**c['cabin'], 'foot': (c['cabin']['foot'][0] - .42, c['cabin']['foot'][1])}}, low, cab)
M.inside = inside

# The far van keeps its thin gaps, which the cars' coarser clean-up would smear over such big flat sides.
clean = M.Shell.finish
def finish(self, name, materials):
    was, M.FAR = M.FAR, False
    try: return clean(self, name, materials)
    finally: M.FAR = was
M.Shell.finish = finish
def gap(shell, points, view, keep): shell.line(points, view, keep, .013 if M.FAR else .008)

def panel(shell, outline, keep, depth):
    """Presses a shallow panel into the paint."""
    faces = shell.region(M.rounded(outline, .06), 'side', lambda f: keep(f) and f.material_index == PAINT)
    if M.FAR or not faces: return
    old = set(shell.bm.faces); new = set(shell.sink(faces, depth))
    for f in shell.bm.faces:
        if f in new or f not in old: f.material_index = PANEL

def fittings(c, low, cab, plain):
    N = lambda f: f.normal; C = lambda f: f.calc_center_median(); hl = c['length'] / 2
    painted = lambda f: f.material_index == PAINT
    flank = lambda f: abs(N(f).x) > .45 and N(f).z < .8
    rear = lambda f: N(f).y > .12 and C(f).y > hl * .55
    for s in (low, cab): s.bm.normal_update()
    # Bumpers of bare plastic
    for sgn, seam in ((1, c['front']['seam']), (-1, c['back']['seam'])):
        a = c['axles'][0 if sgn > 0 else 1] + sgn * (c['arch'] - .02)
        low.paint(low.region([(a, 0), (sgn * 3, 0), (sgn * 3, seam), (a, seam)], 'side', painted), TRIM, 'plastic')
    # The doors go on up past the waist: cab doors, then a sliding door on the right
    belt, roof = c['belt'] - .05, c['height'] - .125; waist = c['belt'] + .02; sill = c['skirt'] + .045
    right = lambda f: flank(f) and C(f).x < 0
    gap(cab, [(.27, belt), (.27, roof), (.80, roof)], 'side', flank)
    slide = (.21, -1.02)
    gap(low, [(slide[0], waist), (slide[0], sill), (slide[1] + .10, sill), (slide[1], sill + .22), (slide[1], waist)], 'side', right)
    gap(cab, [(slide[0], belt), (slide[0], roof), (slide[1], roof), (slide[1], belt)], 'side', right)
    if M.FAR:
        for u in (.27, 1.20): gap(low, [(u, waist), (u, sill if u < 1 else .74)], 'side', flank)
    # Pressed panels
    for keep, spans in ((right, ((.12, -.93), (-1.12, -2.10))), (lambda f: flank(f) and C(f).x > 0, ((.12, -.93), (-1.12, -2.10)))):
        for a, b in spans: panel(cab, [(a, c['belt'] + .13), (a, roof - .07), (b, roof - .07), (b, c['belt'] + .13)], keep, .009)
    # The rail the door runs along, and its handle
    tree, flat = cab.tree(), low.tree()
    def on(t, way, a, z):
        start, d = {'side': ((-3, -a, z), (1, 0, 0)), 'back': ((a, 5, z), (0, -1, 0))}[way]
        h = t.ray_cast(Vector(start), Vector(d))[0]; return h
    z = c['belt'] + .075; M.strip(cab, [((on(tree, 'side', u, z)).x, u, z) for u in [M.lerp(slide[1] - .04, -2.06, i / 6) for i in range(7)]], .035, .016, 'gap')
    if not M.FAR:
        x = on(flat, 'side', slide[0] - .16, .93).x; low.add(M.box(.028, .17, .03, .010), swatch='gloss', at=(x - .012, slide[0] - .16, .93))
    # Two back doors: a post between the windows, a gap down the middle, hinges and a handle
    cab.bm.normal_update()
    post = cab.region([(-.055, c['belt'] - .1), (.055, c['belt'] - .1), (.055, c['height']), (-.055, c['height'])], 'front', lambda f: rear(f) and N(f).z < .8)
    cab.paint(post, PAINT if M.FAR else PANEL)
    gap(cab, [(0, belt), (0, roof + .03)], 'front', rear); gap(low, [(0, c['back']['seam']), (0, waist)], 'front', rear)
    gap(cab, [(-.70, roof + .03), (.70, roof + .03)], 'front', rear)
    for sgn in (1, -1): gap(cab, [(sgn * c['back']['hatch'], belt), (sgn * .70, roof + .03)], 'front', rear)
    if not M.FAR:
        for sgn in (1, -1):
            for t, hx, hz in ((flat, .795, .72), (flat, .795, 1.0), (tree, .745, 1.66)):
                h = on(t, 'back', sgn * hx, hz)
                (low if t is flat else cab).add(M.box(.075, .03, .05, .008, 1), PAINT, at=(h.x, -h.y - .004, hz))
        h = on(flat, 'back', -.13, .93); low.add(M.box(.17, .03, .035, .010), swatch='gloss', at=(-.13, -h.y - .012, .93))
        h = on(tree, 'back', 0, roof + .055)
        if h: cab.add(M.box(.26, .03, .025, .006, 1), swatch='tail', at=(0, -h.y - .004, roof + .055))   # high brake lamp
        for sgn in (1, -1): low.add(M.box(.012, .26, .20, .004, 1), swatch='rubber', at=(sgn * .80, c['axles'][1] - c['arch'] - .02, .33), turn=Matrix.Rotation(math.pi / 2, 4, 'Z'))

VAN = dict(
    name='car-van', colour='#8d9294', length=4.72, width=1.86, height=2.08, belt=1.14, skirt=.34,
    wheel=.335, tyre=.215, rim=.215, arch=.395, axles=(1.45, -1.42), alloy='alloy', spokes=(5, 0), flare=.02, taper=(.07, .02), crown=.02,
    side=[(0, .94), (.16, .97), (.42, .99), (.65, 1.0), (.85, .995), (1, .975)],
    top=[(2.36, .92), (2.15, 1.0), (1.9, 1.10), (1.55, 1.145), (1.1, 1.15), (-2.36, 1.15)],
    bottom=[(2.36, .27), (2.0, .23), (-1.9, .24), (-2.36, .32)],
    nose=[(0, -.08), (.2, -.01), (.40, .0), (.7, -.035), (.88, -.08), (1, -.16)], tail=[(0, -.06), (.2, -.0), (.42, .0), (.5, -.035), (1, -.045)], bow=(.22, .05),
    cabin=dict(foot=(1.86, -2.315), roof=(.98, -2.27), wide=.895, narrow=.775, bow=(.20, .035), posts=(.13, 2.60, 2.645), pillars=[],
               screens=((.045, .12, .11), (.12, .22, .16)), header=.17),
    dome=.045, doors=[(1.20, .27, 1.02, .27)], hood=dict(wide=(.70, .68), at=(1.84, 2.20)), fuel=(-1.20, .94), mould=.66,
    seats=(.62,), dark_mirrors=True, mirror=.42, fin=False, light_cabin=False, extra=fittings,
    front=dict(seam=.60, plate=.42, badge=.775, bars=3, bar='gloss', frame='gloss',
               grille=[[(-.46, .70), (.46, .70), (.48, .85), (-.48, .85)], [(-.52, .29), (.52, .29), (.48, .355), (-.48, .355)]],
               vents=[[(.62, .34), (.80, .36), (.80, .46), (.64, .46)]],
               lamp=[(.52, .69), (.88, .70), (.88, .92), (.54, .87)], leds=[[(.55, .705), (.86, .715), (.86, .73), (.55, .72)]],
               lenses=[[(.56, .745), (.65, .748), (.65, .85), (.57, .835)], [(.68, .75), (.79, .755), (.79, .875), (.68, .86)]], amber=[[(.82, .755), (.865, .758), (.865, .885), (.82, .875)]]),
    back=dict(hatch=.755, seam=.56, plate=.44, badge=.80, lamp=[(.81, .66), (.95, .66), (.95, 1.10), (.81, 1.10)],
              leds=[[(.825, .98), (.94, .98), (.94, 1.0), (.825, 1.0)]], white=[[(.825, .70), (.94, .70), (.94, .77), (.825, .77)]]))

bpy.ops.wm.read_factory_settings(use_empty=True); mats = M.make_materials(VAN['colour']); mats.append(mats[PAINT].copy()); mats[PANEL].name = 'panel'; both = []
for M.FAR in (False, True): both.append(M.build(VAN, mats))
M.FAR = False; bpy.ops.object.select_all(action='DESELECT')
for p in both:
    for o in [p, *p.children]: o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True, export_animations=False, export_yup=True)
print('VAN', *(f'{p.name} {sum(len(o.data.polygons) for o in p.children)}' for p in both), 'triangles')
if '--' in sys.argv:
    d = sys.argv[-1]; M.studio(); far = both[1]
    def show(a, b):
        for p, on in ((a, True), (b, False)):
            for o in p.children: o.hide_render = not on
    show(*both); shots = {'front': ((4.4, -5.2, 1.75), (0, -.1, .95)), 'back': ((-4.2, 5.4, 2.0), (0, .1, .95)), 'side': ((-9.5, 0, 1.1), (0, 0, 1.0))}
    for n, (e, l) in shots.items(): M.picture(f'{d}/van-{n}.png', e, l, 60 if n == 'side' else 50)
    show(*both[::-1]); M.picture(f'{d}/van-far.png', *shots['front'])
