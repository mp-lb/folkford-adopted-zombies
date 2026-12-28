"""Renders the poster and shop sign atlas, and the transparent graffiti stencil."""
import bpy, os, math
OUT = os.path.abspath(os.path.join(os.path.dirname(__file__), '../../game/content/textures'))
bpy.ops.wm.read_factory_settings(use_empty=True); S = bpy.context.scene
S.render.engine = 'BLENDER_EEVEE'; S.view_settings.view_transform = 'Standard'
S.world = bpy.data.worlds.new('w')
def mat(c):
    m = bpy.data.materials.new('m'); m.use_nodes = True; t = m.node_tree; t.nodes.clear()
    e = t.nodes.new('ShaderNodeEmission'); e.inputs[0].default_value = (*[(x / 255) ** 2.2 for x in c], 1)
    o = t.nodes.new('ShaderNodeOutputMaterial'); t.links.new(e.outputs[0], o.inputs[0]); return m
Z = [0]
def poly(pts, c):
    Z[0] += .001; me = bpy.data.meshes.new('p'); me.from_pydata([(x, y, Z[0]) for x, y in pts], [], [range(len(pts))])
    o = bpy.data.objects.new('p', me); S.collection.objects.link(o); me.materials.append(mat(c))
def rect(x, y, w, h, c): poly([(x, y), (x + w, y), (x + w, y + h), (x, y + h)], c)
def disc(x, y, r, c, a0=0, a1=360): poly([(x + r * math.cos(math.radians(a0 + (a1 - a0) * i / 64)), y + r * math.sin(math.radians(a0 + (a1 - a0) * i / 64))) for i in range(64)], c)
def text(s, x, y, w, h, c, al='LEFT', sp=1.0, ls=.95):
    Z[0] += .001; cu = bpy.data.curves.new('t', 'FONT'); cu.body = s; cu.align_x = al; cu.space_character = sp; cu.space_line = ls; cu.offset = .012
    o = bpy.data.objects.new('t', cu); S.collection.objects.link(o); cu.materials.append(mat(c)); bpy.context.view_layer.update()
    k = min(w / o.dimensions.x, h / o.dimensions.y); o.scale = (k, k, 1); bpy.context.view_layer.update()
    top = max(v[1] for v in o.bound_box) * k; o.location = (x if al == 'LEFT' else x + w / 2, y + h - top, Z[0])
def shot(name, transparent, res=(2048, 2048)):
    cam = bpy.data.cameras.new('c'); cam.type = 'ORTHO'; cam.ortho_scale = max(res) / 512; o = bpy.data.objects.new('c', cam); S.collection.objects.link(o)
    o.location = (res[0] / 1024, res[1] / 1024, 5); S.camera = o; S.render.resolution_x, S.render.resolution_y = res; S.render.film_transparent = transparent
    S.render.image_settings.file_format = 'PNG'; S.render.image_settings.color_mode = 'RGBA' if transparent else 'RGB'; S.render.filepath = f'{OUT}/{name}.png'; bpy.ops.render.render(write_still=True)
W, K, T, O, P = (226, 230, 230), (28, 32, 36), (74, 122, 134), (196, 88, 34), (205, 196, 176)
# Atlas is 4x4 units. Posters occupy y 2.5..4 (1 x 1.5 each)
rect(0, 0, 4, 4, (90, 90, 88))
rect(0, 2.5, 1, 1.5, W); disc(.5, 3.42, .3, T); disc(.5, 3.42, .2, W); disc(.5, 3.42, .08, K); text('WE KEEP\nYOU WELL', .1, 2.72, .8, .3, K); text('YOU DO NOT NEED TO ASK', .1, 2.6, .8, .06, T)
rect(1, 2.5, 1, 1.5, T); [rect(1.14 + i * .15, 3.05, .09, .25 + .09 * i, W) for i in range(5)]; text('YOUR ROUTE\nIS CHOSEN', 1.1, 2.68, .8, .28, W); text('WALK CALMLY', 1.1, 2.58, .5, .06, W)
rect(2, 2.5, 1, 1.5, P); poly([(2.12, 3.1), (2.88, 3.1), (2.5, 3.85)], O); disc(2.5, 3.32, .12, P); text('REST.\nIT IS DECIDED', 2.1, 2.66, .8, .3, K)
rect(3, 2.5, 1, 1.5, K); disc(3.5, 3.4, .32, W); disc(3.5, 3.4, .32, K, 200, 340); text('CURFEW 19:00', 3.1, 2.86, .8, .12, W); text('Stay inside. Be counted. Sleep well.\nDistrict 9 allocation office', 3.1, 2.62, .8, .16, T, ls=1.2)
# Shop signs: 2 x 0.5 each, y 1.5..2.5
rect(0, 2, 2, .5, (38, 62, 52)); text('BAKERY', .2, 2.12, 1.6, .26, P, sp=1.3)
rect(2, 2, 2, .5, (112, 44, 34)); text('RADIO REPAIR', 2.12, 2.13, 1.76, .24, P)
rect(0, 1.5, 2, .5, (52, 58, 76)); text('PHARMACY', .16, 1.62, 1.68, .26, W, sp=1.15)
rect(2, 1.5, 2, .5, (170, 158, 130)); text('HOTEL ORLOV', 2.12, 1.63, 1.76, .24, K)
shot('signs', False)
for o in list(S.collection.objects): bpy.data.objects.remove(o)
# Graffiti: a broken circle and slash, plus a slogan
disc(.5, .5, .42, O, 40, 330)
Z[0] += .001; poly([(.5 + .29 * math.cos(i * math.pi / 32), .5 + .29 * math.sin(i * math.pi / 32)) for i in range(64)], (255, 0, 255))
rect(.46, .02, .09, .96, O); text('WE CHOOSE', 1.08, .26, 2.8, .5, O, sp=1.05); shot('graffiti', True, (2048, 512))
import numpy as np
im = bpy.data.images.load(f'{OUT}/graffiti.png'); a = np.array(im.pixels[:], np.float32).reshape(512, 2048, 4)
key = (a[..., 0] > .7) & (a[..., 2] > .6); a[key] = 0; r = np.random.default_rng(3)
n = np.kron(r.random((128, 512)), np.ones((4, 4))) * .4 + r.random((512, 2048)) * .6; a[..., 3] *= np.clip((n - .16) * 6, .15, .92)
drip = np.zeros((512, 2048))
for x in r.integers(40, 2000, 60):
    col = a[:, x, 3]; ys = np.nonzero(col > .5)[0]
    if len(ys): y0 = ys[0]; L = r.integers(10, 60); drip[max(0, y0 - L):y0 + 4, x:x + 3] = .75
a[..., 3] = np.maximum(a[..., 3], drip); a[..., :3] = np.array(O) / 255
im.pixels.foreach_set(a.ravel()); im.save()
