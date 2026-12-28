"""Builds the masked collaborator soldier with a skeleton and a walk loop. Run: blender -b --factory-startup -P soldier.py [-- FOLDER for a quick look]
Faces +Y in Blender, which is -Z (forward) in Godot. The shape must stay inside the hit boxes in game/core/foe.gd."""
import bpy, math, os, sys
from mathutils import Vector, Matrix
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import street as st, actor as ac
from actor import ss, plate, crumple
OUT = ac.ROOT + '/game/content/soldier'; SIZE = 1024
ac.fresh(); S = bpy.context.scene; S.render.fps = 30
c = st.Chunk('soldier'); W = []   # W: weight function per vertex range
def part(fn, w, shape=None):
    a = len(c.v); fn(); W.append((a, len(c.v), w))
    if shape: ac.warp(c, a, shape)
loft, box, tube = c.loft, c.box, c.tube
COAT, TROU, GEAR, STRAP, RUBBER = (.365, .395, .370), (.250, .265, .275), (.325, .315, .250), (.215, .210, .185), (.135, .13, .125)
WHITE, GREY, GLOVE, GUN = (.79, .81, .81), (.42, .44, .45), (.16, .16, .155), (.18, .185, .19)
chest, head, hips = (lambda n: lambda p: {n: 1})('chest'), (lambda n: lambda p: {n: 1})('head'), (lambda n: lambda p: {n: 1})('hips')
for sx, s in ((-1, 'L'), (1, 'R')):
    def leg(p, s=s): k = ss(.43, .57, p.z); h = ss(.86, .98, p.z); f = 1 - ss(.09, .15, p.z); return {'thigh.' + s: k * (1 - h), 'hips': k * h, 'shin.' + s: (1 - k) * (1 - f), 'foot.' + s: (1 - k) * f}
    x = sx * .1; X = x * 1.14; shin, thigh = (lambda p, s=s: {'shin.' + s: 1}), (lambda p, s=s: {'thigh.' + s: 1})
    # Trousers gather at the knee and over the boot
    part(lambda: loft([((x, -.010, .99), .070, .072), ((x * 1.0, -.012, .86), .070, .072), ((x * 1.06, -.004, .72), .074, .078), ((x * 1.12, .010, .62), .080, .087), ((x * 1.12, .012, .565), .083, .089), ((x * 1.13, .012, .525), .074, .080), ((x * 1.14, .008, .485), .081, .086), ((x * 1.14, -.002, .43), .073, .081), ((x * 1.14, -.008, .36), .078, .086), ((x * 1.14, -.012, .31), .087, .094), ((x * 1.14, -.012, .272), .084, .090), ((x * 1.14, -.012, .25), .066, .072)], 'cloth', TROU, 16, 2.2), leg, lambda p, k=sx: crumple(p, .013, .075, k))
    # Boot: shaft, foot, sole with a heel, laces and a strap
    part(lambda: (loft([((X, -.012, .30), .060, .066), ((X, -.012, .24), .062, .068), ((X, -.010, .16), .055, .064), ((X, -.002, .115), .053, .076), ((X, .016, .088), .052, .100), ((X, .034, .062), .053, .122), ((X, .040, .030), .054, .132)][::-1], 'dark', RUBBER, 16, 2.4), loft([((X, .042, .0), .057, .138), ((X, .042, .032), .059, .140), ((X, .042, .036), .054, .134)], 'dark', (.10, .10, .10), 16, 2.8)), leg)
    part(lambda: ([box((X - .034, .052 + .012 * i, .165 - .018 * i), (X + .034, .066 + .013 * i, .172 - .018 * i), 'cloth', (.12, .12, .115)) for i in range(4)], loft([((X, -.011, .205), .064, .071), ((X, -.011, .230), .065, .072)], 'cloth', STRAP, 14, 2.4)), leg)
    # Knee cap, shin guard and their straps
    def guards(x=x, X=X):
        c.at(x * 1.12, 0, 0); plate(c, [(.435, .036, .094), (.465, .053, .106), (.515, .058, .114), (.560, .050, .108), (.590, .034, .094)], .020, 7, WHITE, n=6)
        c.at(X, 0, 0); plate(c, [(.150, .034, .082), (.190, .044, .090), (.300, .053, .106), (.375, .056, .110), (.415, .046, .104)], .030, 5, WHITE, n=6, ridge=.012); c.at()
    a = len(c.v); guards(); W.append((a, len(c.v), lambda p, s=s: {'shin.' + s: 1} if p.z < .425 else {'shin.' + s: .55, 'thigh.' + s: .45}))
    part(lambda: loft([((X, -.008, .345), .083, .091), ((X, -.008, .372), .083, .091)], 'cloth', STRAP, 14, 2.3), shin)
    # Pocket on the thigh; on the right a holster, with the pistol's grip showing
    if sx < 0: part(lambda: (c.at(x * 1.06 - .098, .0, .745, 0), box((-.022, -.052, -.075), (.020, .056, .060), 'cloth', TROU, .010), box((-.027, -.056, .030), (.018, .060, .066), 'cloth', TROU, .006), c.at()), thigh)
    else: part(lambda: (loft([((x * 1.09, -.004, .690), .083, .087), ((x * 1.09, -.004, .718), .082, .086)], 'cloth', STRAP, 14, 2.3), c.at(x * 1.06 + .110, .012, .735, 0, 8), box((-.020, -.040, -.115), (.024, .040, .055), 'dark', RUBBER, .010), box((-.012, -.048, .050), (.016, -.012, .118), 'dark', (.12, .12, .12), .006), box((-.024, -.046, .000), (.028, .046, .018), 'cloth', STRAP), c.at()), thigh)
# Greatcoat: skirt cut in four panels, waist, broad back and shoulders
def coat(p): b = ss(.92, 1.12, p.z); k = (1 - ss(.66, .95, p.z)) * .92; s = 'R' if p.x > 0 else 'L'; side = ss(0, .085, abs(p.x)); return {'chest': b, 'hips': (1 - b) * (1 - k * side), 'thigh.' + s: (1 - b) * k * side}
def hang(p):   # the skirt falls in deep folds that die away towards the belt
    f = 1 - ss(.62, .97, p.z); a = math.atan2(p.y, p.x); r = 1 + f * (.055 * math.sin(a * 7 + .6) + .035 * math.sin(a * 11 + 2.1)); q = crumple(p, .010 + .006 * f, .11, 5); return Vector((q.x * r, q.y * r, q.z + f * .012 * math.sin(a * 3 + 1)))
part(lambda: loft([((0, -.01, .640), .196, .160), ((0, -.01, .598), .212, .180), ((0, -.01, .606), .222, .190), ((0, -.008, .68), .219, .182), ((0, -.005, .76), .214, .172), ((0, -.002, .85), .206, .158), ((0, 0, .93), .190, .143), ((0, 0, .99), .168, .124), ((0, .0, 1.05), .164, .120), ((0, .0, 1.13), .176, .128), ((0, -.002, 1.22), .190, .134), ((0, -.006, 1.31), .200, .135), ((0, -.012, 1.39), .204, .124), ((0, -.018, 1.445), .172, .104), ((0, -.02, 1.485), .118, .086), ((0, -.018, 1.52), .086, .080)], 'cloth', COAT, 28, 2.35), coat, hang)
# Turned-up collar and a scarf that fills the neck
part(lambda: loft([((0, -.020, 1.452), .124, .100), ((0, -.022, 1.50), .116, .104), ((0, -.028, 1.548), .110, .106), ((0, -.028, 1.552), .100, .096), ((0, -.022, 1.50), .092, .084)], 'cloth', COAT, 20, 2.2), chest, lambda p: crumple(p, .008, .06, 9))
part(lambda: loft([((0, -.012, 1.47), .090, .086), ((0, -.002, 1.505), .094, .096), ((0, -.004, 1.535), .080, .086), ((0, -.002, 1.565), .084, .092), ((0, -.004, 1.60), .070, .080)], 'cloth', (.15, .155, .16), 16, 2.1), lambda p: {'head': ss(1.51, 1.58, p.z), 'chest': 1 - ss(1.51, 1.58, p.z)}, lambda p: crumple(p, .012, .045, 2))
# Belt
part(lambda: (loft([((0, 0, .982), .178, .136), ((0, 0, .985), .182, .140), ((0, 0, 1.028), .180, .139), ((0, 0, 1.031), .175, .135)], 'cloth', STRAP, 28, 2.35), box((-.026, .132, .980), (.026, .148, 1.034), 'metal', GREY, .004), box((-.014, .146, .992), (.014, .150, 1.022), 'dark', RUBBER)), lambda p: {'hips': .7, 'chest': .3})
# Plate carrier: soft vest, breast plate, two belly plates, back plate, shoulder straps
part(lambda: loft([((0, -.001, 1.062), .176, .130), ((0, -.001, 1.066), .184, .138), ((0, -.002, 1.16), .191, .145), ((0, -.004, 1.27), .199, .150), ((0, -.006, 1.335), .192, .150), ((0, -.008, 1.342), .184, .142)], 'cloth', GEAR, 28, 2.6), chest)
def armour():
    plate(c, [(1.185, .112, .178), (1.215, .134, .186), (1.300, .138, .189), (1.360, .116, .181), (1.412, .070, .166)], .040, 1.15, WHITE, n=6, ridge=.010)
    plate(c, [(1.128, .104, .164), (1.150, .122, .171), (1.178, .120, .173)], .030, 1.15, WHITE, n=6)
    c.at(0, 0, 0, 180); plate(c, [(1.08, .116, .162), (1.12, .138, .170), (1.32, .140, .172), (1.42, .094, .152)], .034, 1.1, WHITE, n=4); c.at()
    for s in (-1, 1):
        c.at(s * .104, 0, 0); q = [(.142, 1.385), (.128, 1.425), (.070, 1.462), (0, 1.476), (-.070, 1.462), (-.130, 1.41)]   # strap over the shoulder
        for (a, b), (d, e) in zip(q, q[1:]): c.core = (0, 0, 1.36); c.quad((-.026, a, b + .012), (.026, a, b + .012), (.026, d, e + .012), (-.026, d, e + .012), 'cloth', STRAP); c.core = None; [c.quad((t * .026, a, b + .012), (t * .026, d, e + .012), (t * .026, d, e - .012), (t * .026, a, b - .012), 'cloth', STRAP) if t > 0 else c.quad((t * .026, d, e + .012), (t * .026, a, b + .012), (t * .026, a, b - .012), (t * .026, d, e - .012), 'cloth', STRAP) for t in (-1, 1)]
        c.at(); box((s * .104 - .020, .150, 1.372), (s * .104 + .020, .166, 1.398), 'dark', RUBBER)
part(armour, chest)
def webbing():
    for i, x in enumerate((-.128, -.052, .024)):   # three magazines, flaps strapped down
        c.at(x, .150 - 1.6 * x * x, 1.080, -x * 150, -3); box((-.033, -.015, -.078), (.033, .032, .052), 'cloth', GEAR, .008); box((-.035, -.015, .024), (.035, .037, .060), 'cloth', GEAR, .006); box((-.008, .034, -.012), (.008, .040, .040), 'cloth', STRAP)
    c.at(.118, .128, 1.082, -26); box((-.042, -.02, -.066), (.042, .042, .050), 'cloth', GEAR, .012); box((-.044, -.02, .026), (.044, .047, .060), 'cloth', GEAR, .008); c.at()
    # Radio on the left breast, its lamp shows the network is listening
    c.at(-.150, .118, 1.355, 38, -8); box((-.024, -.014, -.052), (.024, .018, .044), 'dark', RUBBER, .005); box((-.015, .017, .010), (.015, .021, .032), 'glow'); c.at(); tube([(-.155, .118, 1.395), (-.150, .080, 1.45), (-.128, .020, 1.52)], .0045, 'dark', RUBBER, 5)
    # Pack: white power unit in a canvas frame, with vents, a cable to the helmet and a whip aerial
    c.at(0, -.225, 1.235); box((-.120, -.052, -.150), (.120, .060, .130), 'cloth', GEAR, .024); box((-.092, -.084, -.115), (.092, -.040, .100), 'panel', WHITE, .014); [box((-.062, -.088, -.082 + .026 * i), (.062, -.082, -.070 + .026 * i), 'dark', RUBBER) for i in range(4)]; box((-.050, -.090, .052), (-.020, -.083, .066), 'glow')
    for s in (-1, 1): box((s * .104 - .011, -.092, -.150), (s * .104 + .011, -.040, .132), 'cloth', STRAP, .003)
    c.loft([((-.09, .004, .158), .040, .040, (1, 0, 0)), ((.09, .004, .158), .040, .040, (1, 0, 0))], 'cloth', TROU, 12, 2.); c.at()
    tube([(.085, -.275, 1.33), (.082, -.250, 1.42), (.055, -.175, 1.50), (.045, -.125, 1.60)], .0065, 'dark', RUBBER, 6); tube([(.128, -.245, 1.32), (.131, -.250, 1.60), (.140, -.268, 1.87)], [.006, .004, .002], 'dark', RUBBER, 5)
part(webbing, chest)
def belt_gear():
    for s, t in ((-1, GEAR), (1, GEAR)): c.at(s * .192, -.035, .955, 0, 0, s * -4); box((-.036, -.062, -.092), (.036, .062, .058), 'cloth', t, .014); box((-.039, -.065, .012), (.039, .065, .064), 'cloth', t, .010)
    c.at(0, -.165, .955); box((-.085, -.045, -.070), (.085, .030, .050), 'cloth', TROU, .018); c.at(); tube([(-.145, .095, .90), (-.145, .095, 1.00)], .021, 'dark', RUBBER, 10)
part(belt_gear, hips)
# Head: deep helmet with a rim, ear pods and rails; a blank white mask with one lit slit
part(lambda: loft([((0, -.022, 1.598), .104, .110), ((0, -.022, 1.594), .116, .124), ((0, -.018, 1.612), .116, .126), ((0, -.012, 1.66), .113, .127), ((0, -.008, 1.72), .112, .128), ((0, -.008, 1.765), .104, .119), ((0, -.010, 1.80), .088, .102), ((0, -.012, 1.826), .058, .068), ((0, -.014, 1.838), .020, .024)], 'panel', (.34, .36, .355), 24, 2.15), head)
part(lambda: loft([((0, .062, 1.552), .030, .034), ((0, .070, 1.566), .046, .052), ((0, .070, 1.600), .066, .066), ((0, .066, 1.645), .080, .074), ((0, .064, 1.690), .086, .073), ((0, .060, 1.735), .086, .070), ((0, .056, 1.760), .082, .066)], 'panel', (.93, .95, .95), 22, 2.55), head)
def face():
    box((-.071, .110, 1.682), (.071, .1395, 1.712), 'dark', (.06, .06, .065), .004); box((-.056, .138, 1.6935), (.056, .1415, 1.7005), 'glow')
    c.at(0, 0, 0); plate(c, [(1.722, .092, .130), (1.740, .104, .140), (1.766, .098, .128)], .030, 5.0, (.34, .36, .355), n=8)   # brow
    for s in (-1, 1):
        tube([(s * .100, -.012, 1.652), (s * .126, -.012, 1.652), (s * .131, -.012, 1.652)], [.040, .038, .030], 'dark', RUBBER, 14); box((s * .116 - .006, -.080, 1.700), (s * .116 + .006, .060, 1.716), 'dark', RUBBER)
        tube([(s * .040, .100, 1.604), (s * .058, .146, 1.594), (s * .064, .160, 1.590)], [.022, .025, .021], 'dark', RUBBER, 12); tube([(s * .064, .160, 1.590), (s * .0655, .1635, 1.589)], [.016, .016], 'metal', GREY, 10)
        tube([(s * .086, .066, 1.625), (s * .108, .010, 1.618), (s * .104, -.060, 1.622)], .006, 'cloth', STRAP, 5)
    [box((-.016, .128, 1.586 + .011 * i), (.016, .1385 - .002 * (2 - i), 1.591 + .011 * i), 'dark', RUBBER) for i in range(3)]
    box((-.034, -.146, 1.668), (.034, -.120, 1.728), 'dark', RUBBER, .006); box((-.020, .098, 1.780), (.020, .118, 1.806), 'dark', RUBBER, .003)
part(face, head)
# Arms hold the rifle. In life they and the rifle ride on the chest; their own bones only move when a dead soldier drops it (game/client/ragdoll.gd)
ARMS = {'R': ((.212, -.012, 1.405), (.300, .015, 1.135), (.118, .205, 1.135)), 'L': ((-.212, -.012, 1.405), (-.262, .180, 1.165), (-.040, .400, 1.168))}
def sleeve(s):   # the elbow bends over a hand's breadth
    sh, el, ha = map(Vector, ARMS[s]); d = ((el - sh).normalized() + (ha - el).normalized()).normalized()
    def w(p): k = ss(-.045, .045, (p - el).dot(d)); return {'arm.' + s: 1 - k, 'fore.' + s: k}
    return w
def hand(p): return {'fore.L' if p.y > .35 else 'fore.R': 1}
RIFLE = (.095, .17, 1.20, 14, -5)
def arm(sx, sh, el, ha):
    sh, el, ha = map(Vector, (sh, el, ha)); d1, d2 = (el - sh).normalized(), (ha - el).normalized(); m = (d1 + d2).normalized(); a = len(c.v)
    up = [(-.035, .064, .066), (.03, .078, .078), (.10, .073, .072), (.17, .066, .065), (.215, .070, .068)]; L = (el - sh).length; l = (ha - el).length
    loft([(sh + d1 * t * L / .28, a_, b_, d1) for t, a_, b_ in up] + [(el - d1 * .012, .062, .064, d1), (el, .064, .068, m), (el + d2 * .020, .061, .064, d2), (el + d2 * .055, .064, .064, d2), (el + d2 * .10, .056, .057, d2), (el.lerp(ha, .66), .055, .055, d2), (ha - d2 * .055, .050, .049, d2), (ha - d2 * .040, .047, .046, d2), (ha - d2 * .045, .036, .036, d2)], 'cloth', COAT, 16, 2.1)
    ac.warp(c, a, lambda p: crumple(p, .015, .062, sx * 4))
    loft([(ha - d2 * .062, .038, .036, d2), (ha - d2 * .030, .041, .037, d2), (ha - d2 * .024, .034, .030, d2), (ha + d2 * .006, .034, .028, d2)], 'dark', GLOVE, 12, 2.4)
    # Two overlapping white lames on the shoulder, an elbow pad
    c.at(sh.x + sx * .020, sh.y, sh.z, -90 * sx, 0, 0); F = Matrix.Rotation(0, 4, 'X')
    plate(c, [(-.070, .056, .070), (-.045, .068, .076), (.010, .072, .076), (.050, .062, .060), (.078, .042, .034)], .020, 6.0, WHITE, n=6, back=True); plate(c, [(-.118, .046, .056), (-.095, .060, .066), (-.062, .062, .068)], .016, 6.0, WHITE, n=6, back=True); c.at()
    q = (el - (sh + ha) / 2).normalized(); c.M = Matrix.Translation(el) @ q.to_track_quat('Y', 'Z').to_matrix().to_4x4(); plate(c, [(-.046, .030, .058), (-.020, .043, .070), (.020, .043, .070), (.046, .030, .058)], .022, 9., GREY, 'dark', n=4); c.at()
part(lambda: arm(1, *ARMS['R']), sleeve('R')); part(lambda: arm(-1, *ARMS['L']), sleeve('L'))
def hands():
    c.at(*RIFLE)
    loft([((.004, -.030, -.024), .020, .028), ((.004, -.022, -.060), .024, .034), ((.004, -.030, -.100), .022, .032), ((.004, -.034, -.118), .015, .024)][::-1], 'dark', GLOVE, 12, 2.6)
    for i, z in enumerate((-.040, -.061, -.081, -.100)): f = .022 if i == 0 else 0; tube([(.026, -.018, z), (.029, .018 + f, z), (.014, .038 + f * 1.2, z), (-.012, .034 + f * .8, z - .001), (-.022, .014, z - .002)] if i else [(.026, -.018, z), (.027, .024, z + .004), (.018, .058, z + .006), (.004, .064, z + .004)], .0108, 'dark', GLOVE, 6)
    tube([(-.012, -.036, -.030), (-.026, -.006, -.034), (-.022, .022, -.040)], .0115, 'dark', GLOVE, 6)
    loft([((-.004, .300, -.050), .022, .012, (0, 1, 0)), ((-.004, .325, -.048), .036, .016, (0, 1, 0)), ((-.004, .385, -.046), .037, .016, (0, 1, 0)), ((-.004, .402, -.044), .028, .010, (0, 1, 0))], 'dark', GLOVE, 12, 2.5)
    for y in (.394, .372, .350, .329): tube([(.018, y, -.050), (.037, y, -.030), (.040, y + .002, -.004), (.027, y + .004, .024)], .0108, 'dark', GLOVE, 6)
    tube([(-.028, .322, -.046), (-.042, .346, -.024), (-.036, .368, .010)], .0115, 'dark', GLOVE, 6); c.at()
part(hands, hand)
def rifle():
    c.at(*RIFLE); G = 'metal'; D = (.27, .275, .27)
    box((-.022, -.03, -.032), (.022, .20, .042), G, GUN, .005); box((-.019, .06, -.070), (.019, .150, -.030), G, GUN, .004); box((.021, .075, -.006), (.024, .150, .018), 'dark', (.05,) * 3)
    c.core = (0, -.16, 0); q = [(-.03, .020), (-.03, -.020), (-.13, -.030), (-.215, -.088), (-.250, -.090), (-.250, .030), (-.12, .030)]   # stock
    for s in (-1, 1): c.face([(s * .017, a, b) for a, b in q], 'dark', D)
    for (a, b), (d, e) in zip(q, q[1:] + q[:1]): c.quad((-.017, a, b), (.017, a, b), (.017, d, e), (-.017, d, e), 'dark', D)
    c.core = None; box((-.020, -.268, -.094), (.020, -.246, .034), 'dark', RUBBER, .004)
    c.loft([((0, .20, .004), .027, .031, (0, 1, 0)), ((0, .505, .004), .026, .030, (0, 1, 0)), ((0, .512, .004), .018, .020, (0, 1, 0))], 'dark', D, 8, 3.2); [box((s * .0262 - .001, .225 + .045 * i, -.006), (s * .0262 + .001, .255 + .045 * i, .008), 'dark', (.05,) * 3) for s in (-1, 1) for i in range(6)]
    box((-.0105, -.02, .040), (.0105, .49, .048), G, GUN); [box((-.0125, .21 + .022 * i, .047), (.0125, .221 + .022 * i, .053), G, GUN, 0, 'z') for i in range(12)]
    tube([(0, .50, .008), (0, .665, .008)], .0095, G, GUN, 10); tube([(0, .655, .008), (0, .665, .008), (0, .745, .008), (0, .750, .008)], [.012, .0165, .0165, .012], G, GUN, 12); box((-.006, .505, .008), (.006, .535, .052), G, GUN)
    P = [(.105, -.030), (.108, -.080), (.118, -.130), (.135, -.180)]
    for (a, b), (d, e) in zip(P, P[1:]): c.core = (0, (a + d) / 2, (b + e) / 2); [c.quad((s * .0145, a - .031, b), (s * .0145, a + .031, b), (s * .0145, d + .031, e), (s * .0145, d - .031, e), 'dark', D) for s in (-1, 1)]; [c.quad((-.0145, a + t * .031, b), (.0145, a + t * .031, b), (.0145, d + t * .031, e), (-.0145, d + t * .031, e), 'dark', D) for t in (-1, 1)]
    c.core = None; box((-.0165, .101, -.192), (.0165, .172, -.176), 'dark', RUBBER, .003); box((-.015, -.012, -.120), (.015, .032, -.03), 'dark', RUBBER, .005); tube([(0, .078, -.036), (0, .070, -.064), (0, .036, -.066), (0, .028, -.040)], .0035, G, GUN, 5)
    box((-.014, .045, .048), (.014, .130, .062), G, GUN); tube([(0, .030, .086), (0, .050, .086), (0, .120, .086), (0, .150, .086)], [.021, .0235, .0205, .026], G, GUN, 14); tube([(0, .149, .086), (0, .152, .086)], [.021, .021], 'dark', (.10, .13, .16), 14); tube([(0, .085, .108), (0, .085, .120)], .009, G, GUN, 8); c.at()
part(rifle, lambda p: {'gun': 1})
def paint(s, kind, col, rough, height):
    """Coat front: an overlap, its row of buttons, and seams."""
    if kind == 'cloth':
        front = s.mul(s.ss(.02, .06, s.y), s.ss(1.06, 1.02, s.z), s.ss(.58, .60, s.z)); line = s.mul(front, s.ss(.0045, .0015, s.m('ABSOLUTE', s.m('SUBTRACT', s.x, .036)))); hem = s.mul(s.ss(.0040, .0015, s.m('ABSOLUTE', s.m('SUBTRACT', s.z, .626))), s.ss(.15, .19, s.m('ABSOLUTE', s.add(s.mul(s.y, 1.), .0))))
        both = s.add(line, s.mul(hem, .5)); return s.mix(col, (.13, .135, .13), s.mul(both, .8)), rough, s.add(height, s.mul(both, -.004), s.mul(front, s.ss(.036, .037, s.x), .003))
    if kind == 'panel':   # the network's pale blue band, on both shoulders
        band = s.mul(s.ss(.0085, .0075, s.m('ABSOLUTE', s.m('SUBTRACT', s.z, 1.372))), s.ss(.19, .20, s.m('ABSOLUTE', s.x))); col = s.mix(col, (.34, .47, .50), s.mul(band, .85))
    return col, rough, height
ob = ac.mesh(c, 'soldier', W); print('SOLDIER TRIS', ac.tris([ob]))
ac.bake([ob], OUT, SIZE, mud=.62, extra=paint); me = ob.data
B = {'hips': ((0, 0, .98), (0, 0, 1.08), None), 'chest': ((0, 0, 1.08), (0, 0, 1.5), 'hips'), 'head': ((0, -.01, 1.53), (0, -.01, 1.8), 'chest')}
for sx, s in ((-1, 'L'), (1, 'R')): x = sx * .1; B |= {'thigh.' + s: ((x, 0, .95), (x * 1.12, .01, .51), 'hips'), 'shin.' + s: ((x * 1.12, .01, .51), (x * 1.14, -.01, .1), 'thigh.' + s), 'foot.' + s: ((x * 1.14, -.01, .1), (x * 1.14, .15, .03), 'shin.' + s)}
for s, (sh, el, ha) in ARMS.items(): B |= {'arm.' + s: (sh, el, 'chest'), 'fore.' + s: (el, ha, 'arm.' + s)}
B['gun'] = (RIFLE[:3], tuple(Vector(RIFLE[:3]) + Matrix.Rotation(math.radians(RIFLE[3]), 3, 'Z') @ Matrix.Rotation(math.radians(RIFLE[4]), 3, 'X') @ Vector((0, .3, 0))), 'chest')
if '--' in sys.argv: ac.show([ob], OUT, [((-1.9, 3.0, 1.55), (0, .05, .95), 72), ((2.2, -2.5, 1.7), (0, 0, .95), 72), ((-.75, 1.35, 1.62), (0, .1, 1.42), 60)], sys.argv[-1] + '/soldier')
ac.one_material([ob], 'soldier'); low = ac.stand_in(ob, .08)
arm_ = bpy.data.armatures.new('rig'); rig = bpy.data.objects.new('rig', arm_); S.collection.objects.link(rig); bpy.context.view_layer.objects.active = rig; bpy.ops.object.mode_set(mode='EDIT')
for n, (h, t, p) in B.items():
    b = arm_.edit_bones.new(n); b.head, b.tail = h, t
    if p: b.parent = arm_.edit_bones[p]
bpy.ops.object.mode_set(mode='OBJECT'); 
for q in (ob, low): q.parent = rig; q.modifiers.new('a', 'ARMATURE').object = rig
def rot(n, f, rx=0, ry=0, rz=0):
    b = arm_.bones[n].matrix_local.to_3x3(); q = Matrix.Rotation(math.radians(rz), 3, 'Z') @ Matrix.Rotation(math.radians(ry), 3, 'Y') @ Matrix.Rotation(math.radians(rx), 3, 'X'); p = rig.pose.bones[n]; p.rotation_mode = 'QUATERNION'; p.rotation_quaternion = (b.inverted() @ q @ b).to_quaternion(); p.keyframe_insert('rotation_quaternion', frame=f)
rig.animation_data_create(); rig.animation_data.action = bpy.data.actions.new('walk'); N = 32
for f in range(0, N + 1, 2):
    p = f / N * 2 * math.pi
    for o, s in ((0, 'L'), (math.pi, 'R')): th = 4 + 25 * math.sin(p + o); kn = 7 + 50 * max(0, math.cos(p + o + .35)) ** 1.6; rot('thigh.' + s, f, th); rot('shin.' + s, f, -kn); rot('foot.' + s, f, -(th - kn) * .7 + 8 * max(0, math.sin(p + o)))
    rot('hips', f, -2, 2.0 * math.cos(p), 5 * math.sin(p)); rot('chest', f, -5 + math.cos(2 * p), -1.5 * math.cos(p), -7 * math.sin(p)); rot('head', f, 4, 0, 3 * math.sin(p)); h = rig.pose.bones['hips']; h.location = (0, -.022 + .02 * math.cos(2 * p), 0); h.keyframe_insert('location', frame=f)
S.frame_start, S.frame_end = 0, N
ac.export(OUT + '/soldier.glb', export_animations=True, export_force_sampling=True)
