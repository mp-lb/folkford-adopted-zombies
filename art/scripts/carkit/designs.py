"""The cars, in metres. u is forward from the middle, z is up from the road. See cars.py for what each number does."""
import math
from mathutils import Matrix

SEDAN = dict(
    colour='#1f4e80', length=4.6, width=1.84, height=1.46, belt=.955, skirt=.27,
    wheel=.335, tyre=.225, rim=.232, arch=.385, axles=(1.40, -1.36), alloy='alloy', spokes=(5, .17),
    top=[(2.3, .80), (1.95, .865), (1.4, .92), (.95, .945), (.3, .955), (-1.0, .985), (-1.7, 1.03), (-2.05, 1.045), (-2.3, 1.03)],
    bottom=[(2.3, .235), (1.9, .185), (-1.8, .185), (-2.3, .27)],
    nose=[(0, -.09), (.2, -.01), (.45, .0), (.7, -.02), (.88, -.07), (1, -.17)],
    tail=[(0, -.10), (.2, -.01), (.42, .0), (.6, -.04), (.85, -.035), (1, -.03)],
    bow=(.24, .16), taper=(.05, .06),
    cabin=dict(foot=(1.10, -1.90), roof=(.12, -1.10), wide=.80, narrow=.585, bow=(.17, .13), posts=(.035, .10, .42), pillars=[-.36],
               screens=((.02, .05, .118), (.075, .055, .12))),
    doors=[(.72, -.36, .78, -.36), (-.37, -1.30, -.37, -.93)],
    hood=dict(wide=(.74, .70), at=(1.03, 2.0)), boot=dict(wide=.68, at=(-1.84, -2.22)), fuel=(-1.62, .80), chrome=True,
    front=dict(seam=.60, plate=.40, badge=.60, bars=4, bar='chrome', frame='chrome',
               grille=[[(-.36, .53), (.36, .53), (.41, .665), (-.41, .665)], [(-.50, .29), (.50, .29), (.44, .355), (-.44, .355)]],
               vents=[[(.60, .29), (.80, .32), (.80, .44), (.64, .42)]],
               lamp=[(.47, .60), (.88, .63), (.90, .735), (.47, .685)], leds=[[(.49, .610), (.86, .640), (.86, .652), (.49, .622)]],
               lenses=[[(.54, .632), (.62, .637), (.62, .678), (.54, .672)], [(.67, .645), (.75, .652), (.75, .694), (.67, .686)]]),
    back=dict(seam=.60, plate=.74, badge=.90, panel=[(-.62, .27), (.62, .27), (.56, .37), (-.56, .37)],
              lamp=[(.42, .80), (.92, .78), (.92, .93), (.42, .90)], leds=[[(.45, .872), (.90, .892), (.90, .908), (.45, .888)], [(.60, .80), (.90, .795), (.90, .808), (.60, .813)]],
              white=[[(.45, .818), (.55, .815), (.55, .855), (.45, .855)]]),
    pipes=[.50], seats=(.05, -.76))

def but(base, **changes):
    """A copy with some numbers changed; dicts merge."""
    out = dict(base)
    for k, v in changes.items(): out[k] = {**base[k], **v} if isinstance(v, dict) and isinstance(base.get(k), dict) else v
    return out

WAGON = but(SEDAN,
    colour='#5b6b60', height=1.50, spokes=(10, 0), boot=None, rails='chrome',
    top=[(2.3, .80), (1.95, .865), (1.4, .92), (.95, .945), (.3, .955), (-1.0, .985), (-1.8, 1.0), (-2.3, .99)],
    tail=[(0, -.10), (.2, -.01), (.42, .0), (.6, -.03), (.85, -.045), (1, -.06)],
    cabin=dict(foot=(1.10, -2.20), roof=(.12, -1.83), narrow=.61, posts=(.035, .13, .20), pillars=[-.36, -1.27], bow=(.17, .10), screens=((.02, .05, .118), (.05, .09, .10))),
    back=dict(hatch=.70, badge=.86, plate=.73, lamp=[(.56, .74), (.92, .74), (.92, .93), (.56, .93)],
              leds=[[(.59, .885), (.90, .885), (.90, .90), (.59, .90)], [(.59, .77), (.90, .77), (.90, .785), (.59, .785)]], white=[[(.60, .81), (.70, .81), (.70, .855), (.60, .855)]]),
    spoiler=(.50, -.008, .06))

HATCH = but(SEDAN,
    colour='#b0201f', length=3.98, width=1.78, height=1.47, belt=.94, wheel=.32, rim=.222, tyre=.21, arch=.37, axles=(1.26, -1.26), spokes=(5, 0), alloy='dark_alloy',
    boot=None, chrome=False, pipes=[], dark_mirrors=True,
    top=[(1.99, .74), (1.65, .82), (1.2, .885), (.85, .925), (.2, .945), (-.9, .97), (-1.6, .985), (-1.99, .97)],
    bottom=[(1.99, .24), (1.6, .19), (-1.5, .19), (-1.99, .28)],
    tail=[(0, -.10), (.2, -.01), (.42, .0), (.6, -.035), (.85, -.06), (1, -.08)], bow=(.26, .18),
    cabin=dict(foot=(1.00, -1.86), roof=(.14, -1.38), wide=.775, narrow=.585, posts=(.035, .15, .34), pillars=[-.40], bow=(.17, .12), screens=((.02, .05, .118), (.05, .09, .10))),
    doors=[(.68, -.40, .72, -.40), (-.41, -1.22, -.41, -.83)],
    hood=dict(wide=(.71, .66), at=(.97, 1.70)), fuel=(-1.45, .80), seats=(0, -.80),
    front=dict(bar='gloss', frame='gloss', bars=3, seam=.60, plate=.42, badge=.665,
               grille=[[(-.40, .60), (.40, .60), (.42, .645), (-.42, .645)], [(-.56, .27), (.56, .27), (.46, .50), (-.46, .50)]],
               vents=[[(.64, .30), (.78, .33), (.78, .45), (.66, .43)]],
               lamp=[(.44, .585), (.85, .61), (.87, .755), (.46, .685)], leds=[[(.46, .597), (.83, .620), (.83, .634), (.46, .611)]],
               lenses=[[(.52, .625), (.61, .632), (.61, .678), (.52, .668)], [(.65, .640), (.74, .650), (.74, .700), (.65, .687)]]),
    back=dict(hatch=.66, seam=.58, plate=.44, badge=.80, lamp=[(.52, .70), (.88, .70), (.88, .91), (.60, .91)],
              leds=[[(.60, .868), (.86, .868), (.86, .882), (.60, .882)], [(.57, .73), (.86, .73), (.86, .745), (.57, .745)]], white=[[(.60, .775), (.69, .775), (.69, .82), (.60, .82)]],
              panel=[(-.62, .28), (.62, .28), (.54, .36), (-.54, .36)]),
    spoiler=(.48, -.008, .07))

def roof_at(cabin, x, u):
    from mathutils import Vector
    return cabin.tree().ray_cast(Vector((x, -u, 3)), Vector((0, 0, -1)))[0].z

def taxi_sign(c, low, cabin, plain):
    from __main__ import box
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    u = -.38; z = roof_at(cabin, 0, u)
    cabin.add(box(.34, .20, .03, .008, 1), swatch='plastic', at=(0, u, z + .010))
    lamp = box(.62, .17, .17, .0)
    for v in lamp.verts:
        if v.co.z > 0: v.co.y *= .55; v.co.x *= .92
    cabin.add(lamp, swatch='white', at=(0, u, z + .11))
    tree = BVHTree.FromPolygons([Vector((v.co.x, v.co.y - u, v.co.z + z + .11)) for v in lamp.verts], [[v.index for v in f.verts] for f in index(lamp).faces])
    for sgn in (1, -1): cabin.sign('taxi', tree, (0, z + .11), (.50, .125), 'front', sgn, .002, (1, 1))
    for sgn in (1, -1): low.sign('checks', plain, (-.02, .60), (1.50, .10), 'side', sgn, .006, (20, 4))

def index(bm):
    bm.verts.index_update(); return bm

TAXI = but(SEDAN, colour='#f2b010', chrome=False, alloy='alloy', spokes=(7, 0), light_cabin=False, extra=taxi_sign, fin=False,
    front=dict(bar='gloss', frame='gloss'))

def police_kit(c, low, cabin, plain):
    from __main__ import box
    u = -.36; z = roof_at(cabin, 0, u)
    for x in (.42, -.42): cabin.add(box(.05, .16, .05, .0), swatch='gap', at=(x, u, z + .005))
    cabin.add(box(1.16, .27, .035, .012, 1), swatch='gap', at=(0, u, z + .045))
    for x, colour in ((.40, 'blue_light'), (-.40, 'red_light')): cabin.add(box(.36, .26, .085, .025), swatch=colour, at=(x, u, z + .10))
    cabin.add(box(.42, .22, .07, .015, 1), swatch='white', at=(0, u, z + .095))
    for sgn in (1, -1): low.sign('police', plain, (-.28, .44), (1.02, .17), 'side', sgn, .006, (16, 5))
    # Push bar
    for x in (.24, -.24): low.add(box(.045, .05, .36, .012, 1), swatch='gap', at=(x, 2.34, .50))
    for zz in (.38, .62): low.add(box(.80, .045, .045, .012, 1), swatch='gap', at=(0, 2.35, zz))

POLICE = but(SEDAN, colour='#eef0f0', chrome=False, alloy='dark_alloy', spokes=(5, 0), light_cabin=False, extra=police_kit, fin=False,
    livery=[([(-1.32, .2), (.75, .2), (.75, .565), (-1.32, .565)], 2, 'black_paint')],
    front=dict(bar='gloss', frame='gloss'))

SUV = but(SEDAN,
    colour='#4a665b', length=4.62, width=1.90, height=1.72, belt=1.10, skirt=.36, wheel=.375, rim=.250, tyre=.245, arch=.435, axles=(1.38, -1.36), alloy='dark_alloy', spokes=(5, .15),
    cladding=.055, rails='gloss', boot=None, chrome=False, taper=(.045, .045), flare=.026,
    top=[(2.31, .93), (1.95, 1.005), (1.4, 1.05), (.95, 1.08), (.3, 1.10), (-1.0, 1.125), (-1.8, 1.14), (-2.31, 1.12)],
    bottom=[(2.31, .34), (1.9, .27), (-1.8, .27), (-2.31, .38)],
    nose=[(0, -.10), (.2, -.02), (.45, .0), (.75, .0), (.9, -.04), (1, -.11)], tail=[(0, -.10), (.2, -.01), (.42, .0), (.6, -.02), (.85, -.04), (1, -.06)], bow=(.22, .15),
    cabin=dict(foot=(1.08, -2.20), roof=(.26, -1.80), wide=.835, narrow=.655, posts=(.04, .14, .22), pillars=[-.34, -1.27], bow=(.16, .10), screens=((.02, .055, .118), (.05, .10, .10)), header=.10),
    doors=[(.74, -.34, .74, -.34), (-.35, -1.30, -.35, -.87)],
    hood=dict(wide=(.78, .74), at=(1.05, 2.06)), fuel=(-1.72, .98), seats=(.08, -.80), pipes=[.55],
    front=dict(seam=.70, plate=.50, badge=.80, bars=5, bar='gloss', frame='gloss',
               grille=[[(-.44, .64), (.44, .64), (.48, .86), (-.48, .86)], [(-.60, .37), (.60, .37), (.52, .44), (-.52, .44)]],
               vents=[[(.66, .42), (.82, .45), (.82, .60), (.70, .58)]],
               lamp=[(.53, .77), (.91, .79), (.92, .895), (.53, .865)], leds=[[(.55, .780), (.89, .798), (.89, .813), (.55, .795)]],
               lenses=[[(.59, .806), (.67, .810), (.67, .856), (.59, .850)], [(.71, .812), (.79, .816), (.79, .864), (.71, .858)]]),
    back=dict(hatch=.74, seam=.70, plate=.82, badge=.97, bar=[(-.60, .945), (.60, .945), (.60, .985), (-.60, .985)], lamp=[(.55, .90), (.95, .88), (.95, 1.04), (.55, 1.01)],
              leds=[[(.58, .975), (.93, .995), (.93, 1.01), (.58, .99)]], white=[[(.60, .915), (.70, .912), (.70, .945), (.60, .948)]],
              panel=[(-.70, .38), (.70, .38), (.62, .50), (-.62, .50)]),
    spoiler=(.54, -.008, .065))

SPORTS = but(SEDAN,
    colour='#d8480f', length=4.42, width=1.90, height=1.26, belt=.85, skirt=.21, wheel=.345, rim=.262, tyre=.26, arch=.385, axles=(1.32, -1.28), alloy='dark_alloy', spokes=(5, .19), flare=.05,
    chrome=False, light_cabin=False, dark_mirrors=True, seat='caliper', fin=False,
    top=[(2.21, .64), (1.8, .785), (1.3, .865), (.9, .86), (.3, .85), (-.9, .88), (-1.4, .92), (-1.9, .935), (-2.21, .92)],
    bottom=[(2.21, .17), (1.8, .135), (-1.7, .135), (-2.21, .22)],
    nose=[(0, -.02), (.12, .02), (.4, .0), (.7, -.04), (.88, -.10), (1, -.22)], tail=[(0, -.16), (.25, -.03), (.45, .0), (.7, -.03), (.9, .01), (1, .03)], bow=(.34, .20),
    cabin=dict(foot=(.92, -1.86), roof=(-.06, -.66), wide=.79, narrow=.53, posts=(.035, .20, .72), pillars=[], bow=(.11, .14), screens=((.02, .045, .118), (.10, .05, .13)), header=.075),
    doors=[(.62, -.62, .66, -.50)],
    hood=dict(wide=(.72, .60), at=(.90, 1.80)), boot=dict(wide=.62, at=(-1.72, -2.14)), fuel=(-1.22, .80), seats=(-.12,), mirror=.24, pipes=[.42, .52],
    front=dict(seam=.50, plate=.34, badge=.50, bars=2, bar='gloss', frame='gloss', grille=[[(-.52, .19), (.52, .19), (.44, .36), (-.44, .36)]],
               vents=[[(.62, .21), (.82, .25), (.80, .40), (.66, .38)]],
               lamp=[(.52, .485), (.88, .56), (.88, .65), (.56, .575)], leds=[[(.56, .503), (.86, .565), (.86, .580), (.56, .518)]],
               lenses=[[(.62, .545), (.70, .560), (.70, .596), (.62, .580)]]),
    back=dict(seam=.50, plate=.55, badge=.77, bar=[(-.70, .815), (.70, .815), (.70, .845), (-.70, .845)], lamp=[(.45, .795), (.94, .775), (.94, .865), (.45, .865)],
              leds=[[(.48, .822), (.92, .815), (.92, .835), (.48, .840)]], white=[[(.48, .800), (.58, .797), (.58, .812), (.48, .814)]], panel=[(-.72, .20), (.72, .20), (.62, .36), (-.62, .36)]))

DESIGNS = {'car-sedan': SEDAN, 'car-stationwagon': WAGON, 'car-hatchback': HATCH, 'car-taxi': TAXI, 'car-police': POLICE, 'car-suv': SUV, 'car-sports': SPORTS}
