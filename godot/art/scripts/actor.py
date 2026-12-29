"""Shared by soldier.py, drone.py, sentry.py and rifle.py: shaped armour, cloth folds, and a painter that bakes one texture sheet per figure.
Every surface is described once as nodes (colour, roughness, metal, height). Cycles bakes it, so rounded edges, worn paint, dirt and contact shadow cost nothing in the game."""
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector, noise
import street as st
ROOT = os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + '/../..')
KINDS = ('cloth', 'panel', 'dark', 'metal', 'glow', 'gunmetal', 'polymer')
def ss(a, b, x): t = min(max((x - a) / (b - a), 0), 1); return t * t * (3 - 2 * t)
def fresh():
    bpy.ops.wm.read_factory_settings(use_empty=True); st.CHUNKS.clear()
    for k in KINDS:
        st.TILE.setdefault(k, 1.)
        if k not in st.MATS: st.MATS.append(k)
    for k in st.MATS: st.M[k] = bpy.data.materials.new(k)

# ---------------------------------------------------------------- shapes
def plate(c, prof, thick, k, tint, mat='panel', n=6, lip=.12, ridge=0., back=False):
    """Curved armour facing +Y. prof: (z, half width, y) from bottom to top. k bends it round the body, ridge folds it along the middle."""
    P = lambda z, hw, y, u, s=1., d=0.: (u * hw * s, y - k * (u * hw) ** 2 - ridge * abs(u) - d, z)
    U = [-1 + 2 * i / n for i in range(n + 1)]; zm = (prof[0][0] + prof[-1][0]) / 2; core = c.core
    inner = [(z + (zm - z) * lip * .5, hw * (1 - lip), y) for z, hw, y in prof]
    c.core = (0, prof[len(prof) // 2][2] - 1.5, zm)
    for a, b in zip(inner, inner[1:]):
        for u, w in zip(U, U[1:]): c.face([P(*a, u), P(*a, w), P(*b, w), P(*b, u)], mat, tint, None, True)
    edge = lambda ring, s, d: [P(*ring[0], u, 1, d) for u in U] + [P(*r, 1, 1, d) for r in ring[1:-1]] + [P(*ring[-1], u, 1, d) for u in U[::-1]] + [P(*r, -1, 1, d) for r in ring[-2:0:-1]]
    top, rim, back = edge(inner, 1, 0), edge(prof, 1, thick * .45), edge(prof, 1, thick)
    m = len(top); c.core = (0, prof[len(prof) // 2][2] - thick * .8, zm)
    for A, B_ in ((top, rim), (rim, back)):
        for i in range(m): j = (i + 1) % m; c.face([A[i], A[j], B_[j], B_[i]], mat, tint)
    if back:   # seen from behind, as on a shoulder
        c.core = (0, prof[len(prof) // 2][2] + 1.5, zm)
        for a, b in zip(prof, prof[1:]): c.face([P(*a, -1, 1, thick), P(*a, 1, 1, thick), P(*b, 1, 1, thick), P(*b, -1, 1, thick)], 'dark', (.15, .15, .15))
    c.core = core
def hood(c, x, z, y0, y1, r0, r1, bore, deep, mat, tint, n=24):
    """An open barrel round a lens, facing +Y: outside, front ring, inside. The lens belongs at y1 - deep."""
    P = lambda k, r, y: (x + r * math.cos(k * 2 * math.pi / n), y, z + r * math.sin(k * 2 * math.pi / n))
    for k in range(n): j = k + 1; c.face([P(j, r0, y0), P(k, r0, y0), P(k, r1, y1), P(j, r1, y1)][::-1], mat, tint, None, True); c.face([P(j, r1, y1), P(k, r1, y1), P(k, bore, y1), P(j, bore, y1)][::-1], mat, tint); c.face([P(j, bore, y1), P(k, bore, y1), P(k, bore, y1 - deep), P(j, bore, y1 - deep)][::-1], mat, tint, None, True)
def crumple(p, amount, size, seed=0.): return p + noise.noise_vector(p / size + Vector((seed, seed * 1.7, 3.1))) * amount
def warp(c, a, f):
    for i in range(a, len(c.v)): c.v[i] = Vector(f(Vector(c.v[i])))

# ---------------------------------------------------------------- mesh
def mesh(c, name, weights=()):
    """Welds a chunk into one triangulated object, one material slot per kind. weights: (first vertex, last, function) for a skeleton."""
    me = bpy.data.meshes.new(name); me.from_pydata(c.v, [], c.f); ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob); used = sorted(set(c.m))
    for i in used: me.materials.append(st.M[st.MATS[i]])
    me.polygons.foreach_set('material_index', [used.index(i) for i in c.m]); me.polygons.foreach_set('use_smooth', c.sm); me.uv_layers.new(name='UVMap').data.foreach_set('uv', np.array(c.uv, np.float32).ravel())
    me.color_attributes.new('Col', 'BYTE_COLOR', 'CORNER').data.foreach_set('color_srgb', np.array(c.c, np.float32).ravel()); me.color_attributes.render_color_index = 0
    for a, b, w in weights:
        for i in range(a, b):
            for k, v in w(Vector(c.v[i])).items():
                if v > .001: (ob.vertex_groups.get(k) or ob.vertex_groups.new(name=k)).add([i], v, 'REPLACE')
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-5); bmesh.ops.triangulate(bm, faces=bm.faces); bm.to_mesh(me); bm.free(); return ob
def tris(obs): return {o.name: len(o.data.polygons) for o in obs}

# ---------------------------------------------------------------- paint
class Nodes:
    """Node maths that reads like code."""
    def __init__(s, mat): mat.use_nodes = True; s.t = mat.node_tree; s.t.nodes.clear()
    def n(s, kind, **k):
        x = s.t.nodes.new('ShaderNode' + kind)
        for a, b in k.items(): setattr(x, a, b)
        return x
    def put(s, sock, v): s.t.links.new(v, sock) if isinstance(v, bpy.types.NodeSocket) else setattr(sock, 'default_value', v)
    def m(s, op, a, b=0., c=0.):
        x = s.n('Math', operation=op); [s.put(x.inputs[i], v) for i, v in enumerate((a, b, c))]; return x.outputs[0]
    def add(s, *v):
        r = v[0]
        for x in v[1:]: r = s.m('ADD', r, x)
        return r
    def mul(s, *v):
        r = v[0]
        for x in v[1:]: r = s.m('MULTIPLY', r, x)
        return r
    def ss(s, a, b, x, lo=0., hi=1.):
        q = s.n('MapRange', interpolation_type='SMOOTHSTEP'); flip = a > b; a, b, lo, hi = (b, a, hi, lo) if flip else (a, b, lo, hi)
        for i, v in enumerate((x, a, b, lo, hi)): s.put(q.inputs[i], v)
        return q.outputs[0]
    def mix(s, a, b, f):
        x = s.n('Mix', data_type='RGBA'); s.put(x.inputs[0], f); s.put(x.inputs[6], a if not isinstance(a, tuple) else (*[lin(v) for v in a], 1)); s.put(x.inputs[7], b if not isinstance(b, tuple) else (*[lin(v) for v in b], 1)); return x.outputs[2]
    def scale(s, col, f): x = s.n('VectorMath', operation='SCALE'); s.put(x.inputs[0], col); s.put(x.inputs[3], f); return x.outputs[0]
    def noise(s, size, detail=3., stretch=(1, 1, 1), warp=0.):
        """size in metres. Returns about 0..1 with a middle of .5."""
        mp = s.n('Mapping'); s.put(mp.inputs[0], s.pos); mp.inputs[3].default_value = stretch; x = s.n('TexNoise'); s.put(x.inputs['Vector'], mp.outputs[0]); x.inputs['Scale'].default_value = 1 / (size * s.grain); x.inputs['Detail'].default_value = detail; x.inputs['Distortion'].default_value = warp; return x.outputs[0]
def lin(x): return x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4

def surface(kind, mud=0., round_=.003, ao=.18, extra=None, grain=1.):
    """One kind of material. Returns its nodes and the values to bake. grain: size of folds and scratches, 1 for a figure across the street, less for things held close. mud: height in metres up to which the street's dirt climbs."""
    s = Nodes(st.M[kind]); s.grain = grain; s.pos = s.n('TexCoord').outputs['Object']; at = s.n('SeparateXYZ'); s.put(at.inputs[0], s.pos); s.x, s.y, s.z = at.outputs
    base = s.n('VertexColor', layer_name='Col').outputs[0]; bev = s.n('Bevel', samples=8); bev.inputs[0].default_value = round_; geo = s.n('NewGeometry'); dot = s.n('VectorMath', operation='DOT_PRODUCT'); s.put(dot.inputs[0], bev.outputs[0]); s.put(dot.inputs[1], geo.outputs['Normal'])
    edge = s.ss(.004, .10, s.m('SUBTRACT', 1., dot.outputs['Value'])); a = s.n('AmbientOcclusion', samples=24); a.inputs['Distance'].default_value = ao; occ = a.outputs['AO']; near = s.n('AmbientOcclusion', samples=16); near.inputs['Distance'].default_value = .03 * grain; tight = near.outputs['AO']
    big, mid, fine = s.noise(.22, 3), s.noise(.045, 4), s.noise(.009, 3); height, metal = 0., 0.
    if kind == 'cloth':
        fold, small = s.noise(.085, 1.5, (1, 1, .42), .5), s.noise(.034, 1.5, (1, 1, .60), .4); height = s.add(s.mul(fold, .034 * grain), s.mul(small, .0100 * grain))
        col = s.scale(base, s.add(.74, s.mul(big, .22), s.mul(mid, .22), s.mul(s.ss(.35, .7, fold), .26))); col = s.mix(col, s.scale(base, 1.55), s.mul(edge, .45, s.ss(.4, .65, mid))); rough = s.add(.86, s.mul(mid, .10))
    elif kind == 'panel':
        chips = s.mul(edge, s.ss(.44, .58, s.add(s.mul(mid, .7), s.mul(fine, .3)))); scr = s.mul(s.ss(.64, .70, s.noise(.012, 2, (1, 1, .12), .3)), s.ss(.50, .66, big)); height = s.add(height, s.mul(chips, -.0006 * grain), s.mul(scr, -.00025 * grain))
        col = s.scale(base, s.add(.88, s.mul(big, .12), s.mul(mid, .08))); col = s.mix(col, s.scale(base, .62), s.mul(scr, .55)); col = s.mix(col, (.20, .205, .21), s.mul(chips, .85)); rough = s.add(.30, s.mul(mid, .16), s.mul(chips, .3), s.mul(scr, .2)); metal = s.mul(chips, .5)
    elif kind in ('metal', 'gunmetal'):
        chips = s.mul(edge, s.ss(.42, .6, mid)); col = s.mix(s.scale(base, s.add(.8, s.mul(mid, .35))), s.scale(base, 2.2), s.mul(chips, .75)); rough = s.add(.40, s.mul(fine, .12), s.mul(mid, .18), s.mul(chips, -.15)); metal = s.add(.22, s.mul(chips, .5))
    elif kind == 'glow': col, rough = base, .3
    else:
        col = s.scale(base, s.add(.75, s.mul(mid, .45))); col = s.mix(col, s.scale(base, 2.0), s.mul(edge, .55, s.ss(.4, .6, mid))); rough = s.add(.58, s.mul(mid, .22), s.mul(fine, .08)); height = s.add(height, s.mul(mid, .0012 * grain))
    if extra: col, rough, height = extra(s, kind, col, rough, height)
    if kind != 'glow':
        soot = s.mul(s.ss(.95, .35, tight), s.ss(.3, .6, s.add(s.mul(mid, .5), s.mul(big, .5)))); col = s.mix(col, (.17, .155, .135), s.mul(soot, .62)); rough = s.add(rough, s.mul(soot, .22))
        if mud:
            up = s.add(s.z, s.mul(s.m('SUBTRACT', mid, .5), .16), s.mul(s.m('SUBTRACT', big, .5), .30)); dirt = s.ss(mud, 0., up); col = s.mix(col, (.27, .24, .205), s.mul(dirt, .62)); rough = s.add(rough, s.mul(dirt, .3))
    bump = s.n('Bump'); bump.inputs['Strength'].default_value = 1.; bump.inputs['Distance'].default_value = 1.; s.put(bump.inputs['Height'], height); s.put(bump.inputs['Normal'], bev.outputs[0])
    s.bsdf = s.n('BsdfDiffuse'); s.put(s.bsdf.inputs['Normal'], bump.outputs[0]); s.emit = s.n('Emission'); s.out = s.n('OutputMaterial'); s.tex = s.n('TexImage'); s.t.nodes.active = s.tex
    orm = s.n('CombineXYZ'); [s.put(orm.inputs[i], v) for i, v in enumerate((s.add(.10, s.mul(occ, .90)), s.m('MINIMUM', rough, 1.), metal))]; s.got = {'a': col, 'o': orm.outputs[0]}; return s

def bake(obs, folder, size, uv='UVMap', kinds=None, apart=False, lossy='', half='', **kw):
    """Unwraps the objects onto one sheet and bakes NAME_a, NAME_n and NAME_o. apart: moves objects away from each other first, so parts that move cast no shadow on their neighbours. lossy: sheets stored like photos, a fifth of the download but more video memory. half: sheets saved at half size."""
    S = bpy.context.scene; S.render.engine = 'CYCLES'; S.cycles.samples = 24; S.cycles.use_denoising = False; S.render.bake.margin = 8; S.render.bake.margin_type = 'EXTEND'
    try: p = bpy.context.preferences.addons['cycles'].preferences; p.compute_device_type = 'METAL'; p.get_devices(); [setattr(d, 'use', True) for d in p.devices]; S.cycles.device = 'GPU'
    except Exception as e: print('CPU bake', e)
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs:
        o.select_set(True)
        if uv not in o.data.uv_layers: o.data.uv_layers.new(name=uv)
        o.data.uv_layers.active = o.data.uv_layers[uv]
    bpy.context.view_layer.objects.active = obs[0]; bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(74), island_margin=0., area_weight=.3); bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(margin=2.5 / size, rotate=True, shape_method='CONCAVE'); bpy.ops.object.mode_set(mode='OBJECT')
    if apart:
        for i, o in enumerate(obs): o.location.x += 40 * i
    N = {k: surface(k, **kw) for k in {m.name for o in obs for m in o.data.materials}}; os.makedirs(folder, exist_ok=True); name = os.path.basename(folder); used = 0
    for t in 'ano':
        im = bpy.data.images.new(name + '_' + t, size, size, alpha=False)
        if t != 'a': im.colorspace_settings.name = 'Non-Color'
        for s in N.values():
            s.tex.image = im; [s.t.links.remove(l) for l in list(s.out.inputs[0].links)]
            if t == 'n': s.t.links.new(s.bsdf.outputs[0], s.out.inputs[0])
            else: s.put(s.emit.inputs[0], s.got[t]); s.t.links.new(s.emit.outputs[0], s.out.inputs[0])
        bpy.ops.object.bake(type='NORMAL' if t == 'n' else 'EMIT', margin=8, use_clear=True, **({'normal_space': 'TANGENT'} if t == 'n' else {}))
        if t in half: im.scale(size // 2, size // 2)
        im.filepath_raw = f'{folder}/{name}_{t}.png'; im.file_format = 'PNG'; im.save(); settings(im.filepath_raw, t in lossy)
    if apart:
        for i, o in enumerate(obs): o.location.x -= 40 * i
    area = lambda l, f: abs(sum(l[a].uv.cross(l[b].uv) for a, b in zip(f.loop_indices, list(f.loop_indices)[1:] + [f.loop_indices[0]]))) / 2
    fill = sum(area(o.data.uv_layers[uv].data, f) for o in obs for f in o.data.polygons); real = sum(f.area for o in obs for f in o.data.polygons); print(f'baked {name}: sheet {fill:.0%} full, {size * math.sqrt(fill / real):.0f} pixels per metre', flush=True)
def settings(png, lossy=False):
    """Godot import settings: compressed for the graphics card, with smaller copies for distance."""
    if os.path.exists(png + '.import'): return
    t = open(ROOT + '/game/content/textures/cloth_a.png.import').read(); a, b = t.index('[deps]'), t.index('[params]'); t = t.replace('compress/mode=2', 'compress/mode=1').replace('compress/lossy_quality=0.8', f'compress/lossy_quality={.75 if png.endswith("_n.png") else .88}') if lossy else t; open(png + '.import', 'w').write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://' + os.path.relpath(png, ROOT + '/game') + '"\n\n' + t[b:])
def one_material(obs, name, glow=False):
    """After baking: everything on one material, so a figure is drawn in one go. The vertex colour now marks white armour (red) and lamps (green). glow: lamps stay a surface of their own."""
    m = bpy.data.materials.new(name)
    for o in obs:
        me = o.data; kinds = [x.name for x in me.materials]; k = [kinds[p.material_index] for p in me.polygons]; at = me.color_attributes['Col']
        at.data.foreach_set('color_srgb', np.array([(float(k[p.index] == 'panel' and sum(at.data[p.loop_start].color_srgb[:3]) > 1.8), float(k[p.index] == 'glow'), 0, 1) for p in me.polygons for _ in p.loop_indices], np.float32).ravel())
        keep = glow and 'glow' in kinds; me.materials.clear(); me.materials.append(m)
        if keep: me.materials.append(st.M['glow'])
        me.polygons.foreach_set('material_index', [int(keep and x == 'glow') for x in k])
def stand_in(ob, share, shrink=.006):
    """A plain copy, slightly thinner, that only casts the shadow."""
    q = ob.copy(); q.data = ob.data.copy(); q.name = q.data.name = 'shadow'; bpy.context.scene.collection.objects.link(q); bm = bmesh.new(); bm.from_mesh(q.data); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0015); bm.normal_update()
    for v in bm.verts: v.co -= v.normal * shrink
    bm.to_mesh(q.data); bm.free(); d = q.modifiers.new('d', 'DECIMATE'); d.ratio = share; bpy.ops.object.select_all(action='DESELECT'); q.select_set(True); bpy.context.view_layer.objects.active = q; bpy.ops.object.modifier_apply(modifier='d'); print('SHADOW TRIS', len(q.data.polygons)); return q
def export(path, **k): os.makedirs(os.path.dirname(path), exist_ok=True); bpy.ops.export_scene.gltf(filepath=path, export_image_format='NONE', export_vertex_color='ACTIVE', export_tangents=True, **k)
def show(obs, folder, views, png, res=(1100, 1100)):
    """Quick look: the finished model with its baked sheet, as the game will have it. views: (camera, target, lens)."""
    S = bpy.context.scene; m = bpy.data.materials.new('look'); s = Nodes(m); name = os.path.basename(folder); b = s.n('BsdfPrincipled'); o_ = s.n('OutputMaterial'); s.t.links.new(b.outputs[0], o_.inputs[0]); im = {}
    for t in 'ano': im[t] = s.n('TexImage'); im[t].image = bpy.data.images[name + '_' + t]
    s.put(b.inputs['Base Color'], im['a'].outputs[0]); nm = s.n('NormalMap'); s.put(nm.inputs[1], im['n'].outputs[0]); s.put(b.inputs['Normal'], nm.outputs[0]); sp = s.n('SeparateColor'); s.put(sp.inputs[0], im['o'].outputs[0]); s.put(b.inputs['Roughness'], sp.outputs[1]); s.put(b.inputs['Metallic'], sp.outputs[2])
    old = {o.name: list(o.data.materials) for o in obs}
    for o in obs:
        for i in range(len(o.data.materials)): o.data.materials[i] = m
    S.world = bpy.data.worlds.new('w'); S.world.use_nodes = True; S.world.node_tree.nodes['Background'].inputs[0].default_value = (.55, .62, .72, 1); S.world.node_tree.nodes['Background'].inputs[1].default_value = .42
    L = bpy.data.lights.new('s', 'SUN'); L.energy = 2.1; L.angle = .02; lo = bpy.data.objects.new('s', L); S.collection.objects.link(lo); lo.rotation_euler = (-.75, -.45, 0); S.render.engine = 'CYCLES'; S.cycles.samples = 40; S.render.resolution_x, S.render.resolution_y = res; S.view_settings.view_transform = 'Standard'
    for i, (a, b_, f) in enumerate(views):
        cm = bpy.data.cameras.new('c'); cm.lens = f; cm.clip_start = .01; o = bpy.data.objects.new('c', cm); S.collection.objects.link(o); o.location = a; o.rotation_euler = (Vector(b_) - Vector(a)).to_track_quat('-Z', 'Y').to_euler(); S.camera = o; S.render.filepath = f'{png}{i}.png'; bpy.ops.render.render(write_still=True)
    for o in obs:
        for i, x in enumerate(old[o.name]): o.data.materials[i] = x
