"""Builds the network's sentry gun. Run: blender -b --factory-startup -P sentry.py [-- FOLDER for a quick look]
Faces +Y in Blender, -Z in Godot. Objects: base (feet and column), head (turns about its own origin, 1.05 m up). Hit boxes are in game/core/sentry.gd."""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import street as st, actor as ac
OUT = ac.ROOT + '/game/content/sentry'; ac.fresh()
WHITE, GREY, BLACK, RUBBER, GUN = (.82, .84, .84), (.48, .51, .52), (.20, .205, .21), (.13, .13, .135), (.25, .255, .26)
b = st.Chunk('base')
for k in range(3):   # legs: two bars, a brace with a piston, a hinged foot bolted to the ground
    b.at(0, 0, 0, 90 + k * 120 + 60); [b.tube([(s * .030, .070, .515), (s * .030, .27, .315), (s * .022, .485, .060)], [.019, .017, .016], 'panel', GREY, 8) for s in (-1, 1)]; [b.box((-.040, y - .014, z - .016), (.040, y + .014, z + .016), 'dark', BLACK, .003) for y, z in ((.165, .420), (.375, .190))]
    b.tube([(0, .06, .330), (0, .17, .325)], .016, 'dark', BLACK, 10); b.tube([(0, .16, .325), (0, .275, .318)], .009, 'metal', (.60, .61, .62), 8)
    b.box((-.034, .455, .030), (.034, .515, .082), 'dark', BLACK, .008); b.box((-.072, .410, .0), (.072, .585, .024), 'panel', GREY, .010); [b.tube([(x, y, .022), (x, y, .034)], .010, 'metal', GUN, 6) for x in (-.050, .050) for y in (.435, .560)]
b.at(); b.loft([((0, 0, .285), .050, .050), ((0, 0, .300), .078, .078), ((0, 0, .345), .092, .092), ((0, 0, .560), .088, .088), ((0, 0, .600), .070, .070), ((0, 0, .605), .058, .058), ((0, 0, .860), .054, .054)], 'panel', WHITE, 24, 2.3)
b.tube([(0, 0, .505), (0, 0, .535)], [.097, .097], 'dark', BLACK, 24); b.tube([(0, 0, .640), (0, 0, .665)], [.066, .066], 'dark', BLACK, 20); b.tube([(0, 0, .850), (0, 0, .862), (0, 0, .905), (0, 0, .930)], [.070, .104, .104, .086], 'dark', BLACK, 24)
b.box((-.052, .062, .375), (.052, .100, .490), 'dark', BLACK, .006); [b.box((-.036, .098, .392 + .020 * i), (.036, .104, .402 + .020 * i), 'dark', RUBBER) for i in range(3)]; b.box((-.036, .098, .462), (-.012, .104, .474), 'glow')
for s in (-1, 1): b.tube([(s * .060, -.060, .44), (s * .098, -.100, .52), (s * .085, -.090, .72), (s * .055, -.062, .86)], .010, 'dark', RUBBER, 7)
b.tube([(0, -.080, .40), (0, -.125, .37), (0, -.150, .28), (0, -.150, .10), (0, -.150, .02)], .013, 'dark', RUBBER, 8); b.box((-.060, -.205, 0), (.060, -.095, .035), 'dark', BLACK, .010)   # fed from under the street
h = st.Chunk('head'); up = (0, 1, 0)
h.tube([(0, 0, -.145), (0, 0, -.095)], [.078, .092], 'dark', BLACK, 20); h.box((-.105, -.110, -.112), (.105, .110, -.070), 'dark', BLACK, .012)
# Black core with white shells hung on it, so the joints are real gaps
h.loft([((0, -.300, .02), .110, .105, up), ((0, .215, .015), .100, .090, up), ((0, .262, .010), .084, .076, up)], 'dark', BLACK, 20, 3.4)
h.loft([((0, -.318, .025), .090, .092, up), ((0, -.300, .025), .130, .126, up), ((0, -.200, .028), .152, .141, up), ((0, -.128, .029), .157, .144, up), ((0, -.126, .029), .120, .110, up)], 'panel', WHITE, 26, 3.2)
h.loft([((0, -.112, .029), .120, .110, up), ((0, -.110, .029), .158, .145, up), ((0, .040, .029), .158, .146, up), ((0, .165, .022), .144, .130, up), ((0, .236, .015), .112, .102, up), ((0, .238, .015), .090, .080, up)], 'panel', WHITE, 26, 3.2)
for s in (-1, 1):   # trunnions, side pods
    h.tube([(s * .145, -.02, .0), (s * .205, -.02, .0)], .062, 'dark', BLACK, 18); h.tube([(s * .204, -.02, .0), (s * .216, -.02, .0), (s * .220, -.02, .0)], [.050, .050, .040], 'panel', GREY, 18); [h.tube([(s * .214, -.02 + .032 * math.cos(t), .032 * math.sin(t)), (s * .223, -.02 + .032 * math.cos(t), .032 * math.sin(t))], .0055, 'metal', GUN, 6) for t in (.5, 1.55, 2.6, 3.65, 4.7, 5.75)]
    h.box((s * .163 - .012, .055, -.055), (s * .163 + .012, .155, .070), 'panel', GREY, .006)
# Ammunition: drum box on the right, a chute of links into the gun
h.box((.150, -.250, -.215), (.285, -.045, -.075), 'panel', GREY, .014); h.box((.146, -.262, -.092), (.289, -.033, -.070), 'dark', BLACK, .006); h.box((.284, -.200, -.180), (.291, -.095, -.115), 'dark', RUBBER, .002)
for i in range(7): t = i / 6; h.at(.215 - .10 * t, -.02 + .10 * t + .05 * math.sin(t * 3.1), -.085 + .035 * math.sin(t * 3.1), 40 - 20 * t, 0, 0); h.box((-.036, -.010, -.012), (.036, .010, .012), 'metal', GUN, .003)
h.at()
# Barrel in a vented jacket
h.loft([((0, .205, -.032), .062, .058, up), ((0, .300, -.032), .055, .052, up), ((0, .312, -.032), .042, .040, up)], 'dark', BLACK, 16, 3.); h.tube([(0, .300, -.03), (0, .315, -.03), (0, .590, -.03), (0, .600, -.03)], [.030, .034, .032, .024], 'metal', GUN, 16)
for i in range(6):
    for k in range(6): t = k * math.pi / 3 + (i % 2) * math.pi / 6; h.at(.0325 * math.cos(t), .345 + .042 * i, -.03 + .0325 * math.sin(t), 0, 0, 90 - math.degrees(t)); h.box((-.0065, -.013, -.0015), (.0065, .013, .0015), 'dark', (.03, .03, .03), 0, 'z')
h.at(); h.tube([(0, .595, -.03), (0, .715, -.03)], .0165, 'metal', GUN, 12); h.tube([(0, .700, -.03), (0, .708, -.03), (0, .795, -.03), (0, .802, -.03)], [.022, .029, .029, .024], 'metal', GUN, 14); h.tube([(0, .8015, -.03), (0, .8030, -.03)], .012, 'dark', (.02, .02, .02), 10); [h.box((s * .029 - .002, .722, -.036), (s * .029 + .002, .780, -.024), 'dark', (.03, .03, .03)) for s in (-1, 1)]
# The eye: hood, ring, lamp. Two small sensors beside it
ac.hood(h, 0, .081, .215, .309, .058, .050, .0365, .010, 'dark', BLACK); h.tube([(0, .2985, .081), (0, .3000, .081)], [.0355, .0355], 'glow', n=24); h.box((-.060, .200, .126), (.060, .318, .136), 'panel', WHITE, .004)
for s in (-1, 1): h.tube([(s * .076, .222, .060), (s * .076, .250, .060)], .014, 'dark', BLACK, 12); h.tube([(s * .076, .249, .060), (s * .076, .2515, .060)], .009, 'dark', (.05, .06, .08), 10)
# Heat sink behind, lifting handle, aerial
[h.box((-.062, -.345, -.050 + .024 * i), (.062, -.300, -.038 + .024 * i), 'dark', BLACK, .002) for i in range(6)]; h.tube([(0, -.190, .165), (0, -.180, .205), (0, -.060, .205), (0, -.050, .165)], .010, 'dark', RUBBER, 8); h.tube([(-.095, -.230, .14), (-.097, -.236, .20), (-.105, -.262, .42)], [.007, .004, .002], 'dark', BLACK, 6)
def paint(s, kind, col, rough, height):
    if kind == 'panel':   # a pale blue band on column and head, as on the network's other machines
        band = s.m('MAXIMUM', s.mul(s.ss(.0125, .0115, s.m('ABSOLUTE', s.m('SUBTRACT', s.y, -.235))), s.ss(.175, .165, s.m('ABSOLUTE', s.x)), s.ss(-.13, -.12, s.z), s.ss(.25, .24, s.z)), s.mul(s.ss(.0125, .0115, s.m('ABSOLUTE', s.m('SUBTRACT', s.z, .755))), 1.)); return s.mix(col, (.34, .47, .50), s.mul(band, .85)), rough, height
    return col, rough, height
obs = [ac.mesh(q, n) for q, n in ((b, 'base'), (h, 'head'))]; print('SENTRY TRIS', ac.tris(obs))
ac.bake(obs, OUT, 1024, apart=True, round_=.0035, ao=.16, extra=paint)
if '--' in sys.argv: obs[1].location.z = 1.05; ac.show(obs, OUT, [((-1.1, 2.0, 1.45), (0, .05, .68), 50), ((1.5, -1.6, 1.5), (0, .0, .68), 50), ((-.55, 1.25, 1.25), (0, .15, 1.04), 50)], sys.argv[-1] + '/sentry', (900, 900)); obs[1].location.z = 0
ac.one_material(obs, 'sentry', glow=True); ac.export(OUT + '/sentry.glb', export_animations=False)
