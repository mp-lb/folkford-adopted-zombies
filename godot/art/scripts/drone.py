"""Builds the scout drone: a white shell on dark arms with one eye. Run: blender -b --factory-startup -P drone.py [-- FOLDER for a quick look]
Faces +Y in Blender, which is -Z (forward) in Godot. Objects: body, rotor (one rotor at the origin, placed four times in Godot)."""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import street as st, actor as ac
OUT = ac.ROOT + '/game/content/drone'; ac.fresh()
WHITE, GREY, BLACK, RUBBER = (.84, .86, .86), (.48, .51, .52), (.20, .205, .21), (.12, .12, .125)
c = st.Chunk('body'); up = (0, 1, 0); L = c.loft; T = c.tube; B = c.box
# Hull: a grey tray below, a white shell above that overhangs it, a black spine with the battery
L([((0, -.235, -.022), .040, .016, up), ((0, -.215, -.024), .072, .026, up), ((0, -.05, -.024), .098, .034, up), ((0, .10, -.022), .096, .032, up), ((0, .20, -.018), .062, .022, up)], 'dark', BLACK, 20, 3.)
L([((0, -.262, .010), .034, .014, up), ((0, -.245, .010), .070, .028, up), ((0, -.12, .014), .110, .046, up), ((0, .04, .014), .118, .050, up), ((0, .16, .008), .100, .043, up), ((0, .232, .000), .066, .032, up), ((0, .250, -.003), .040, .018, up)], 'panel', WHITE, 28, 2.9)
B((-.034, -.205, .046), (.034, .060, .069), 'dark', BLACK, .007); B((-.024, -.190, .066), (.024, -.060, .074), 'panel', GREY, .003); [B((-.028, -.045 + .018 * i, .068), (.028, -.036 + .018 * i, .072), 'dark', RUBBER, 0, 'z') for i in range(5)]
B((-.012, -.268, .004), (.012, -.254, .018), 'glow')
for s in (-1, 1):
    c.at(s * .105, -.02, .012, 0, 0, s * 8); [B((-.012, -.075 + .024 * i, -.014), (.012, -.062 + .024 * i, .014), 'dark', RUBBER) for i in range(6)]; c.at()
    T([(s * .058, .176, .020), (s * .066, .214, .016)], [.017, .015], 'dark', BLACK, 12); T([(s * .066, .213, .016), (s * .067, .2165, .0158)], [.010, .010], 'dark', (.05, .06, .08), 10)   # side sensors
# Eye on a gimbal under the nose
T([(0, .165, -.030), (0, .165, -.062)], [.034, .026], 'dark', BLACK, 14); [B((s * .054 - .007, .148, -.118), (s * .054 + .007, .194, -.052), 'panel', GREY, .004) for s in (-1, 1)]; B((-.058, .152, -.064), (.058, .190, -.054), 'panel', GREY, .003)
L([((0, .118, -.098), .026, .026, up), ((0, .130, -.098), .038, .036, up), ((0, .180, -.098), .043, .040, up), ((0, .204, -.098), .038, .036, up)], 'panel', WHITE, 20, 2.3)
ac.hood(c, 0, -.098, .200, .222, .035, .034, .0255, .011, 'dark', RUBBER, 20); T([(0, .2110, -.098), (0, .2125, -.098)], [.0245, .0245], 'glow', n=20)
# Arms, motors, rotor guards, legs
for sx in (-1, 1):
    for sy in (-1, 1):
        x, y = sx * .27, sy * .25; a = math.degrees(math.atan2(y - sy * .09, x - sx * .07)); c.at(sx * .07, sy * .09, .004, a, 0, -3); n = math.hypot(x - sx * .07, y - sy * .09)
        L([((.0, 0, 0), .024, .024, (1, 0, 0)), ((n * .45, 0, .004), .015, .018, (1, 0, 0)), ((n - .02, 0, .0), .012, .014, (1, 0, 0))], 'dark', BLACK, 8, 3.); B((n * .14, -.019, .008), (n * .58, .019, .023), 'panel', WHITE, .005); c.at()
        T([(x, y, -.030), (x, y, -.024), (x, y, .012), (x, y, .018)], [.022, .028, .030, .026], 'panel', GREY, 16); T([(x, y, .016), (x, y, .034)], [.021, .023], 'dark', BLACK, 14); T([(x, y, .034), (x, y, .050)], [.009, .006], 'metal', GREY, 8)
        N = 24; r0, r1, z0, z1 = .146, .157, .028, .046
        for k in range(N):   # flat hoop
            p, q = 2 * math.pi * k / N, 2 * math.pi * (k + 1) / N; P = lambda t, r, z: (x + r * math.cos(t), y + r * math.sin(t), z)
            c.face([P(p, r1, z0), P(q, r1, z0), P(q, r1, z1), P(p, r1, z1)], 'panel', WHITE, None, True); c.face([P(q, r0, z0), P(p, r0, z0), P(p, r0, z1), P(q, r0, z1)], 'panel', WHITE, None, True); c.face([P(p, r0, z1), P(p, r1, z1), P(q, r1, z1), P(q, r0, z1)], 'panel', WHITE); c.face([P(p, r1, z0), P(p, r0, z0), P(q, r0, z0), P(q, r1, z0)], 'panel', WHITE)
        for k in range(3): t = math.atan2(-sy, -sx) + (k - 1) * 1.05; T([(x + .026 * math.cos(t), y + .026 * math.sin(t), .0), (x + .150 * math.cos(t), y + .150 * math.sin(t), .034)], [.0055, .0040], 'dark', BLACK, 5)
        T([(x, y, -.028), (x * 1.03, y * 1.03, -.122), (x * 1.035, y * 1.035, -.130)], [.0085, .0055, .0085], 'dark', RUBBER, 7)
T([(.052, -.205, .040), (.054, -.215, .070), (.060, -.250, .215)], [.006, .0035, .0018], 'dark', BLACK, 6); T([(-.050, .10, -.05), (-.040, .14, -.075), (-.012, .150, -.078)], .004, 'dark', RUBBER, 5)
r = st.Chunk('rotor'); r.tube([(0, 0, -.006), (0, 0, .006), (0, 0, .011)], [.014, .014, .008], 'dark', BLACK, 10)
for k in range(3):
    r.at(0, 0, .002, k * 120); q = [((.008, -.009, .004), (.008, .009, -.001)), ((.05, -.015, .005), (.05, .011, -.002)), ((.105, -.012, .003), (.105, .008, -.001)), ((.136, -.004, .001), (.136, .003, .0))]
    for (a, b), (d, e) in zip(q, q[1:]): r.face([a, d, e, b], 'dark', BLACK); r.face([b, e, d, a], 'dark', BLACK)
r.at()
def paint(s, kind, col, rough, height):
    if kind == 'panel':   # joints in the shell and a pale blue band
        j = s.m('MAXIMUM', s.ss(.0018, .0006, s.m('ABSOLUTE', s.m('SUBTRACT', s.y, .118))), s.ss(.0018, .0006, s.m('ABSOLUTE', s.m('SUBTRACT', s.y, -.150)))); hull = s.ss(.125, .115, s.m('ABSOLUTE', s.x)); j = s.mul(j, hull)
        band = s.mul(hull, s.ss(.0115, .0105, s.m('ABSOLUTE', s.m('SUBTRACT', s.y, -.170)))); col = s.mix(col, (.34, .47, .50), s.mul(band, .85)); return s.mix(col, (.12, .12, .13), s.mul(j, .85)), rough, s.add(height, s.mul(j, -.0012))
    return col, rough, height
obs = [ac.mesh(q, n) for q, n in ((c, 'body'), (r, 'rotor'))]; print('DRONE TRIS', ac.tris(obs))
ac.bake(obs, OUT, 512, apart=True, round_=.0022, ao=.09, extra=paint)
if '--' in sys.argv: ac.show(obs[:1], OUT, [((-.75, 1.15, .42), (0, 0, -.01), 50), ((-.42, .95, -.55), (0, .02, -.02), 55), ((.7, -1.0, .55), (0, 0, 0), 50)], sys.argv[-1] + '/drone', (900, 700))
ac.one_material(obs, 'drone', glow=True); ac.export(OUT + '/drone.glb', export_animations=False)
