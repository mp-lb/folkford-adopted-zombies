"""Fits the seven modelled cars and the van in art/cars to the game: one mesh and one material each, with close-range shadow in the vertex colours.
Run: blender -b --factory-startup -P cars.py [-- preview]
The .glb files in art/cars are made by tools/library/cars in the ingameedit project. Copy them here again after changing them there. The van is made by van.py.
Each car becomes `car_NAME` for close by, `car_NAME_far`, and `car_NAME_shade`, a plain shape inside the body that casts its shadow. It faces +X and stands on the ground, like the rest of the kit.
Vertex colour: red is close-range shadow, green is 1 on paint, blue is 1 on glass. UVs point into cars_a.png and cars_o.png."""
import bpy, os, sys
import math
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
HERE = os.path.dirname(os.path.abspath(__file__)); SRC = HERE + '/../cars'; OUT = os.path.abspath(HERE + '/../../game/content/district'); BUILD = HERE + '/../build'
NAMES = ['sedan', 'stationwagon', 'hatchback', 'suv', 'sports', 'taxi', 'police', 'van']
NEAR = 12000  # triangles close by; with fewer the wheels turn lumpy
FAR = 3400    # at most, further off
# Squares of the colour sheet that are only seen through clear glass: 16 to a row. The game's glass is dark, so they go.
INSIDE = {(15, 0), (0, 1), (1, 1), (2, 1)}   # cabin, seat, headliner, screen
WINDOW = (9, 1)   # the square that stands for glass on the light models
bpy.ops.wm.read_factory_settings(use_empty=True); scene = bpy.context.scene
scene.render.engine = 'CYCLES'; scene.cycles.samples = 48; scene.cycles.device = 'CPU'

def only(*objs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]

def tris(o): o.data.calc_loop_triangles(); return len(o.data.loop_triangles)

def joined(parent, name):
    """Everything under one node as one object, turned to face +X."""
    parts = [o for o in parent.children_recursive if o.type == 'MESH']
    for o in parts: m = o.matrix_world.copy(); o.data = o.data.copy(); o.parent = None; o.matrix_world = m
    only(*parts); bpy.ops.object.join(); o = bpy.context.object; o.name = o.data.name = name
    o.matrix_world = Matrix.Rotation(1.5707963268, 4, 'Z') @ o.matrix_world; bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return o

def gut(o):
    import bmesh
    kind = [m.name.split('.')[0] for m in o.data.materials]; bm = bmesh.new(); bm.from_mesh(o.data); uv = bm.loops.layers.uv.active
    def inside(f):
        if kind[f.material_index] != 'trim': return False
        u, v = f.loops[0][uv].uv; return (int(u * 16), int((1 - v) * 16)) in INSIDE
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if inside(f)], context='FACES'); bm.to_mesh(o.data); bm.free()

def glaze(o):
    """The light models have flat grey windows. They become the same glass as on the full ones, or the tint would change as you walk up."""
    kind = [m.name.split('.')[0] for m in o.data.materials]; uv = o.data.uv_layers.active.data; new = len(kind); n = 0
    o.data.materials.append(bpy.data.materials.get('glass') or bpy.data.materials.new('glass'))
    for f in o.data.polygons:
        u, v = uv[f.loop_indices[0]].uv
        if kind[f.material_index] == 'trim' and (int(u * 16), int((1 - v) * 16)) == WINDOW: f.material_index = new; n += 1
    assert n, o.name + ' has no windows'

def split(o, name):
    """Takes the faces of one material off into an object of their own."""
    only(o); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='DESELECT')
    o.active_material_index = next(i for i, m in enumerate(o.data.materials) if m.name.split('.')[0] == name); bpy.ops.object.material_slot_select()
    bpy.ops.mesh.separate(type='SELECTED'); bpy.ops.object.mode_set(mode='OBJECT')
    return next(x for x in bpy.context.selected_objects if x != o)

def slim(o, target):
    """Fewer triangles, with the smooth shading of the full model. The glass and the van's pressed panels stay whole, because bent reflections show every fault.
    Paint takes its shading from paint only, or lamps, number plates and wheel arches leave dents in it."""
    whole = [i for i, m in enumerate(o.data.materials) if m.name.startswith(('glass', 'panel'))]; kept = []; only(o)
    if any(f.material_index in whole for f in o.data.polygons):
        bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='DESELECT')
        for i in whole: o.active_material_index = i; bpy.ops.object.material_slot_select()
        bpy.ops.mesh.separate(type='SELECTED'); bpy.ops.object.mode_set(mode='OBJECT')
        kept = [x for x in bpy.context.selected_objects if x != o]; target -= sum(map(tris, kept))
    full = o.copy(); full.data = o.data.copy(); scene.collection.objects.link(full); only(o)
    d = o.modifiers.new('d', 'DECIMATE'); d.ratio = target / tris(o); d.use_collapse_triangulate = True; bpy.ops.object.modifier_apply(modifier='d')
    kept.append(split(o, 'paint')); pairs = [(o, full), (kept[-1], split(full, 'paint'))]
    for to, by in pairs:
        only(to); t = to.modifiers.new('n', 'DATA_TRANSFER'); t.object = by; t.use_loop_data = True; t.data_types_loops = {'CUSTOM_NORMAL'}; t.loop_mapping = 'POLYINTERP_NEAREST'; bpy.ops.object.modifier_apply(modifier='n')
    for _, by in pairs: bpy.data.objects.remove(by)
    only(o, *kept); bpy.ops.object.join()

def shade(o, name):
    """A coarse shell just inside the body. Anything that pokes out, as a box does through a sloping bonnet, draws stripes on the paint.
    Every corner is as low as the lowest point of the body in the squares around it, so the shell can never come through."""
    CELL, FINE, GAP, FLOOR, ARCH = 0.15, 4, 0.04, 0.22, 0.66
    me = o.data; tree = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices for p in me.polygons])
    side = [v.co for v in me.vertices if 0.4 < v.co.z < 0.7]   # below the mirrors
    ends = [(min(v[i] for v in side) + 0.06, max(v[i] for v in side) - 0.06) for i in (0, 1)]
    nx, ny = (round((b - a) / CELL) for a, b in ends)
    at = lambda i, k, n: ends[i][0] + (ends[i][1] - ends[i][0]) * k / (n * FINE)
    def top(i, j):
        hit = tree.ray_cast((at(0, i, nx), at(1, j, ny), 5), (0, 0, -1))[0]
        return hit.z - GAP if hit else FLOOR
    fine = [[top(i, j) for j in range(ny * FINE + 1)] for i in range(nx * FINE + 1)]
    low = lambda i, j: max(FLOOR, min(min(r[max(0, (j - 1) * FINE):(j + 1) * FINE + 1]) for r in fine[max(0, (i - 1) * FINE):(i + 1) * FINE + 1]))
    grid = [(i, j) for i in range(nx + 1) for j in range(ny + 1)]; up = len(grid); at_ = lambda i, j: i * (ny + 1) + j
    tyres = [v.co.x for v in me.vertices if v.co.z < 0.03]; axles = [sum(t) / len(t) for t in ([x for x in tyres if x > 0], [x for x in tyres if x < 0])]
    def base(i, j):   # open above the wheels, or the rims would stand in shadow
        return ARCH if min(j, ny - j) < 2 and any(abs(at(0, i * FINE, nx) - x) < 0.42 for x in axles) else FLOOR
    verts = [(at(0, i * FINE, nx), at(1, j * FINE, ny), max(low(i, j), base(i, j))) for i, j in grid] + [(at(0, i * FINE, nx), at(1, j * FINE, ny), base(i, j) - 0.01) for i, j in grid]
    faces = []
    for i in range(nx):
        for j in range(ny):
            q = (at_(i, j), at_(i + 1, j), at_(i + 1, j + 1), at_(i, j + 1)); faces += [q, tuple(k + up for k in reversed(q))]
    rim = [at_(i, 0) for i in range(nx)] + [at_(nx, j) for j in range(ny)] + [at_(i, ny) for i in range(nx, 0, -1)] + [at_(0, j) for j in range(ny, 0, -1)]
    faces += [(b, a, a + up, b + up) for a, b in zip(rim, rim[1:] + rim[:1])]
    m = bpy.data.meshes.new(name); m.from_pydata(verts, [], faces); s = bpy.data.objects.new(name, m); scene.collection.objects.link(s); s.hide_render = True
    import bmesh   # flat stretches need few triangles, and thinning only flat ones keeps the shell inside
    bm = bmesh.new(); bm.from_mesh(m); bmesh.ops.dissolve_limit(bm, angle_limit=0.01, verts=bm.verts, edges=bm.edges); bmesh.ops.triangulate(bm, faces=bm.faces); bm.to_mesh(m); bm.free()
    return s

def open_sky(tree, p, n):
    """How open a point on the paint is, from 0 to 1, seen from 4 cm off it. The gaps between panels then stay out of it; their darkness would spread over the whole door."""
    side = n.orthogonal().normalized(); up = n.cross(side); p = p + n * 0.04; free = 0
    for k in range(64):
        r2 = (k + 0.5) / 64; a = k * 2.399963; d = (side * math.cos(a) + up * math.sin(a)) * math.sqrt(r2) + n * math.sqrt(1 - r2)
        free += d.z > 0 and tree.ray_cast(p, d)[0] is None
    return free / 64

def colour(o):
    """Bakes the shadow, then adds the masks and leaves a single material."""
    me = o.data; kind = [m.name.split('.')[0] for m in me.materials]
    bpy.ops.mesh.primitive_plane_add(size=30); ground = bpy.context.object
    c = me.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER'); me.color_attributes.active_color = c
    only(o); scene.render.bake.target = 'VERTEX_COLORS'; bpy.ops.object.bake(type='AO'); bpy.data.objects.remove(ground)
    c = me.color_attributes['Col']; tree = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices for p in me.polygons]); seen = {}
    normals = [x.vector.copy() for x in me.corner_normals]
    for f in me.polygons:   # a corner that faces away from its own triangle took its shading from the wrong side of a fold
        for l in f.loop_indices:
            if kind[f.material_index] == 'paint' and normals[l].dot(f.normal) < 0.5: normals[l] = f.normal.copy()
    me.normals_split_custom_set(normals)
    for f in me.polygons:
        k = kind[f.material_index]
        for l in f.loop_indices:
            shut = c.data[l].color[0]
            if k == 'paint':
                v = me.loops[l].vertex_index; key = (v, *(round(x, 1) for x in normals[l]))
                if key not in seen: seen[key] = open_sky(tree, me.vertices[v].co, normals[l])
                shut = seen[key]
            c.data[l].color = (1 if k == 'glass' else shut, float(k in ('paint', 'panel')), float(k == 'glass'), 1)
        f.material_index = 0
    me.materials.clear(); me.materials.append(bpy.data.materials.get('car') or bpy.data.materials.new('car'))

made = []
for n in NAMES:
    before = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=f'{SRC}/car-{n}.glb'); new = [o for o in bpy.data.objects if o not in before]
    roots = {o.name.split('.')[0]: o for o in new if o.name.split('.')[0] in ('near', 'far')}; bpy.context.view_layer.update()
    near, far = joined(roots['near'], 'car_' + n), joined(roots['far'], f'car_{n}_far')
    for r in roots.values(): bpy.data.objects.remove(r)
    was = tris(near); gut(near); shell = tris(near); slim(near, NEAR); glaze(far)
    if tris(far) > FAR: slim(far, FAR)
    for o in (near, far):
        for p in made: p.hide_render = True
        (far if o is near else near).hide_render = True; o.hide_render = False; colour(o)
    cast = shade(near, f'car_{n}_shade'); made += [near, far, cast]; print('CAR', n, was, '->', shell, '->', tris(near), 'far', tris(far), 'shade', tris(cast), [round(v, 2) for v in near.dimensions])
only(*made); os.makedirs(OUT, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT + '/cars.glb', use_selection=True, export_image_format='NONE', export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_active_vertex_color_when_no_material=True, export_animations=False); print('EXPORTED')
for a, b in (('color', 'a'), ('surface', 'o')):
    i = next(i for i in bpy.data.images if i.name.split('.')[0] == a); i.filepath_raw = f'{OUT}/cars_{b}.png'; i.file_format = 'PNG'; i.save()
