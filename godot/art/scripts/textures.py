"""Generates every tileable PBR texture. Run: blender -b --factory-startup -P textures.py
Outputs NAME_a (albedo), NAME_n (normal, OpenGL) and NAME_o (R=AO, G=roughness, B=tint mask)."""
import bpy, numpy as np, os, sys
ONLY = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []   # names to regenerate, or all
OUT = os.path.join(os.path.dirname(__file__), '../../game/content/textures')
N = 1024
yy, xx = np.mgrid[0:N, 0:N] / N

def noise(beta=2.0, seed=0, lo=1, hi=400, sx=1.0, sy=1.0):
    r = np.random.default_rng(seed)
    fy, fx = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N, indexing='ij')
    f = np.hypot(fx * sx, fy * sy); f[0, 0] = 1
    a = f ** (-beta / 2 - .5) * (f >= lo) * (f <= hi)
    v = np.fft.ifft2(np.fft.fft2(r.standard_normal((N, N))) * a).real
    return v / v.std()
def blur(a, s):
    f = np.fft.fftfreq(N)
    g = np.exp(-2 * (np.pi * s) ** 2 * (f[:, None] ** 2 + f[None, :] ** 2))
    return np.fft.ifft2(np.fft.fft2(a) * g).real
def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def mix(a, b, t):
    if np.ndim(a) == 3 or np.ndim(b) == 3 or np.size(a) == 3 or np.size(b) == 3:
        t = t[..., None]
    return a * (1 - t) + b * t
def C(*c): return np.array(c, float)
def worley(cells, seed, jitter=.9):
    r = np.random.default_rng(seed); p = r.random((cells, cells, 2)) * jitter + (1 - jitter) / 2
    ids = r.random((cells, cells))
    gx, gy = xx * cells, yy * cells; ix, iy = gx.astype(int), gy.astype(int)
    f1 = np.full((N, N), 9.); f2 = f1.copy(); idm = np.zeros((N, N))
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            cx, cy = ix + dx, iy + dy; q = p[cy % cells, cx % cells]
            d = np.hypot(cx + q[..., 0] - gx, cy + q[..., 1] - gy)
            closer = d < f1
            f2 = np.where(closer, f1, np.minimum(f2, d)); idm = np.where(closer, ids[cy % cells, cx % cells], idm)
            f1 = np.minimum(f1, d)
    return f1, f2, idm
def save(name, img, data):
    if ONLY and name.split('_')[0] not in ONLY: return
    im = bpy.data.images.new(name, N, N, alpha=False)
    if data: im.colorspace_settings.name = 'Non-Color'
    px = np.ones((N, N, 4), np.float32); px[..., :3] = np.clip(img, 0, 1)[::-1]
    im.pixels.foreach_set(px.ravel()); im.filepath_raw = f'{OUT}/{name}.png'; im.file_format = 'PNG'; im.save()
def out(name, alb, h, rough, strength, tint=None, ao=None):
    """alb is sRGB-encoded. h is height in arbitrary units; strength scales the slope."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    n = np.stack([-dx, dy, np.ones_like(h)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
    if ao is None: ao = np.clip(1 - np.clip(blur(h, 7) - h, 0, 1) * 1.8, .25, 1)
    save(name + '_a', alb, False); save(name + '_n', n * .5 + .5, True)
    save(name + '_o', np.stack([ao, rough, np.ones_like(h) if tint is None else tint], -1), True); print('tex', name)

fine, mid, big = noise(.6, 1, 40), noise(1.6, 2, 6), noise(2.2, 3, 1, 24)

def blocks(cols, rows, gap, seed, bond=.5, wob=.0025, round_=.012):
    """Offset block pattern. Returns inside mask 0..1, per-block random values, edge distance."""
    wx, wy = xx + noise(2, seed + 5, 3, 60) * wob, yy + noise(2, seed + 6, 3, 60) * wob
    r = np.floor(wy * rows).astype(int) % rows
    u = wx * cols + (r % 2) * bond; c = np.floor(u).astype(int) % cols
    fu, fv = u - np.floor(u), wy * rows - np.floor(wy * rows)
    ex = np.minimum(fu, 1 - fu) / cols; ey = np.minimum(fv, 1 - fv) / rows
    k = round_; q = np.hypot(np.maximum(k - ex, 0), np.maximum(k - ey, 0)); d = np.where((ex < k) | (ey < k), k - q, k)
    rnd = np.random.default_rng(seed).random((rows, cols, 3))[r, c]
    return d - gap, rnd, fu, fv

def brick(cols, rows, seed):
    d, r, fu, fv = blocks(cols, rows, .0022 * 8 / cols, seed, .5, .0011, .009 * 8 / cols)
    m = ss(-.0005, .0016, d + fine * .0004 + mid * .0006)
    base = mix(C(.50, .27, .20), C(.36, .19, .155), r[..., 0]); base = mix(base, C(.60, .42, .31), ss(.8, 1, r[..., 1]))
    base = mix(base, C(.2, .15, .14), ss(.86, 1, r[..., 2]) * .8)
    base = base * (1 + .10 * mid + .06 * fine + .05 * big)[..., None]
    mort = C(.53, .50, .46) * (1 + .07 * fine + .08 * big)[..., None]
    h = m * (.75 + .25 * r[..., 1]) + .05 * mid * m + .05 * fine
    return mix(mort, base, m), h, np.clip(.86 + .04 * fine - .06 * r[..., 0] * m, .5, 1)
a, h, ro = brick(8, 26, 11); out('brick', a, h, ro, 1.6, np.zeros((N, N)))

# Plaster: tintable render, cracked, flaking away to brick
ba, bh, br = brick(12, 40, 12)
sel = noise(2.4, 20, 1, 60) + .22 * noise(1.2, 21, 20, 200); peel = ss(1.62, 1.70, sel); rim = ss(1.45, 1.62, sel) * (1 - peel)
f1, f2, _ = worley(5, 23); crack = 1 - ss(.0, .018, (f2 - f1) + .05 * np.abs(noise(1.5, 24, 6))); crack *= ss(.3, 1.2, noise(2, 25, 1, 8))
pl = C(.80, .79, .76) * (1 + .035 * mid + .018 * fine + .055 * big)[..., None]
streak = ss(.4, 2.4, noise(1.6, 26, 2, 200, sx=.35, sy=5)); pl = mix(pl, C(.47, .44, .40), streak * .30)
pl = mix(pl, C(.93, .92, .89), rim * .55); pl = mix(pl, C(.30, .28, .26), crack * .75)
out('plaster', mix(pl, ba * .92, peel), mix(1.5 + .10 * mid + .06 * fine - crack * .5, bh * .5, peel), mix(np.clip(.9 + .03 * fine, 0, 1), br, peel), 1.5, 1 - peel)

# Concrete with board-formed panels and tie holes
gx = np.minimum((xx * 2) % 1, 1 - (xx * 2) % 1) / 2; gy = np.minimum((yy * 2) % 1, 1 - (yy * 2) % 1) / 2
seam = 1 - ss(.0012, .004, np.minimum(gx, gy)); hole = np.zeros((N, N))
for cx in (.125, .375, .625, .875):
    for cy in (.125, .375, .625, .875): hole = np.maximum(hole, 1 - ss(.005, .008, np.hypot(xx - cx, yy - cy)))
pores = ss(2.3, 3.0, noise(.8, 31, 40, 300)); st = ss(.2, 2.4, noise(1.7, 32, 2, 200, sx=.4, sy=5))
con = C(.57, .56, .54) * (1 + .05 * mid + .03 * fine + .08 * big)[..., None]
con = mix(con, C(.30, .285, .265), st * .5); con = mix(con, C(.2, .19, .18), np.clip(seam * .6 + hole * .75 + pores * .5, 0, 1))
out('concrete', con, 1 + .06 * mid + .05 * fine - seam * .5 - hole * 1.2 - pores * .5, np.clip(.84 + .05 * mid, .5, 1), 1.4)

# Granite setts for the carriageway
d, r, _, _ = blocks(16, 26, .0028, 41, .5, .0034, .02); m = ss(-.001, .0075, d + mid * .0008)
g = mix(C(.36, .355, .35), C(.24, .24, .25), r[..., 0]); g = mix(g, C(.43, .39, .35), ss(.75, 1, r[..., 1]))
g = g * (1 + .10 * fine + .08 * mid + .05 * big)[..., None]; j = C(.17, .155, .135) * (1 + .15 * fine)[..., None]
out('setts', mix(j, g, m), m * (.8 + .35 * r[..., 2]) + .07 * mid * m + .04 * fine, np.clip(.74 - .12 * m * r[..., 0] + .05 * fine, .3, 1), 2.6, np.zeros((N, N)))

# Pavement slabs
d, r, _, _ = blocks(4, 4, .0022, 51, .5, .0010, .008); m = ss(-.0006, .002, d + fine * .0003)
f1, f2, i_ = worley(4, 52); ck = (1 - ss(0, .02, f2 - f1 + .04 * np.abs(mid))) * ss(.55, .7, r[..., 2])
s = mix(C(.52, .51, .49), C(.43, .42, .41), r[..., 0]) * (1 + .05 * fine + .07 * mid + .07 * big)[..., None]
s = mix(s, C(.24, .225, .2), np.clip(ck, 0, 1) * .8); s = mix(s, s * .8, ss(1.2, 2, noise(1.8, 53, 3, 60)))
out('slabs', mix(C(.22, .20, .17) * np.ones((N, N, 3)), s, m), m * (.9 + .15 * r[..., 1]) - ck * .3 + .035 * fine, np.clip(.82 + .05 * fine, 0, 1), 1.7, np.zeros((N, N)))

# Painted metal, chipped to rust
sel = noise(1.9, 61, 3, 300) + .3 * noise(1, 62, 60); rust = ss(1.35, 1.55, sel); hal = ss(.7, 1.4, sel) * (1 - rust)
pt = C(.80, .80, .80) * (1 + .025 * mid + .015 * fine + .04 * big)[..., None]; pt = mix(pt, C(.52, .38, .28), hal * .35)
ru = mix(C(.30, .16, .09), C(.47, .26, .13), ss(-1, 1.5, noise(1.2, 63, 10)))
out('metal', mix(pt, ru, rust), 1 - rust * .35 + .02 * mid + .12 * fine * rust, mix(np.clip(.48 + .06 * mid, 0, 1), np.full((N, N), .92), rust), 1.1, 1 - rust)

# White machine composite: spotless
gx = np.minimum(xx, 1 - xx); gy = np.minimum((yy * 2) % 1, 1 - (yy * 2) % 1) / 2; seam = 1 - ss(.0016, .0032, np.minimum(gx, gy))
w = C(.86, .875, .885) * (1 + .010 * big + .006 * fine)[..., None]
out('panel', mix(w, C(.16, .17, .18), seam), 1 - seam * .8, np.clip(.30 + .035 * mid + seam * .4, 0, 1), 1.2)

# Weathered planks
pc = np.floor(xx * 6).astype(int) % 6; fu = (xx * 6) % 1; e = np.minimum(fu, 1 - fu) / 6
gr = noise(1.3, 71, 2, 400, sx=1, sy=12); rp = np.random.default_rng(7).random((6, 2))[pc]; m = ss(.0015, .004, e)
wd = mix(C(.45, .36, .27), C(.36, .30, .25), rp[..., 0]) * (1 + .15 * gr + .05 * mid)[..., None]
out('wood', mix(C(.08, .07, .06) * np.ones((N, N, 3)), wd, m), m + .09 * gr, np.clip(.84 + .04 * gr, 0, 1), 1.6)

# Fabric
wv = (np.sin(xx * 2 * np.pi * 128) * np.sin(yy * 2 * np.pi * 128)); fold = noise(2.6, 81, 2, 30)
cl = C(.70, .70, .70) * (1 + .08 * wv + .07 * mid + .06 * big)[..., None]
out('cloth', cl, .12 * wv + .5 * fold, np.clip(.92 + .02 * mid, 0, 1), 1.0, ao=np.clip(.9 + .1 * fold, .5, 1))

# Sackcloth for sandbags. One bag long (left to right, 0.55 m) and repeating round it: sewn hems at the ends, puckers running in from them, slack creases between
n_ = 150; wx, wy = xx * n_ + .22 * noise(1.6, 101, 3, 60), yy * n_ + .22 * noise(1.6, 102, 3, 60); over = (np.floor(wx) + np.floor(wy)) % 2
tx, ty = np.abs(np.sin(np.pi * wx)), np.abs(np.sin(np.pi * wy)); weave = np.where(over > .5, tx * (.55 + .45 * ty), ty * (.55 + .45 * tx))
slub = np.random.default_rng(103).normal(0, 1, (2, n_)); slub = np.where(over > .5, slub[0][np.floor(wx).astype(int) % n_], slub[1][np.floor(wy).astype(int) % n_])
end = np.minimum(xx, 1 - xx); near = np.exp(-np.maximum(end - .05, 0) / .13)
def ridge(a): return np.exp(-np.abs(a) * 2.6)   # a narrow fold wherever the noise crosses zero
puck = ridge(noise(1.5, 104, 5, 40, sx=6, sy=1)) * near; slack = ridge(noise(2.6, 105, 2, 14, sx=1.5, sy=1)) * ss(-.2, 1.2, noise(2.2, 106, 1, 8)) * (1 - near)
sag = noise(2.8, 107, 2, 12); seam = np.exp(-((end - .062) / .004) ** 2); stitch = np.exp(-((end - .062) / .0035) ** 2) * ss(.1, .5, np.sin(yy * 2 * np.pi * 62)); hem = 1 - ss(.052, .060, end)
hs = .10 * weave + 3.4 * blur(puck, 2.5) + 2.0 * blur(slack, 3) + .55 * sag + .30 * hem - .8 * seam + .7 * stitch
stain = ss(.3, 1.6, noise(2.0, 108, 1, 60)); tide = np.exp(-((noise(2.4, 109, 1, 20) - .5) / .07) ** 2); fold_ = blur(puck + slack, 5) - blur(puck + slack, 16)
sk = mix(C(.60, .545, .445), C(.49, .44, .355), ss(-1.6, 1.6, slub)); sk = sk * (.80 + .27 * weave + .05 * mid + .05 * big)[..., None]
sk = mix(sk, C(.36, .32, .26), stain * .34); sk = mix(sk, C(.42, .37, .29), tide * .22); sk = sk * (1 + np.clip(fold_, -.25, .3) * .9)[..., None]; sk = mix(sk, C(.70, .66, .57), stitch * .7); sk = mix(sk, sk * .72, seam * (1 - stitch))
out('sandbag', sk, hs, np.clip(.95 + .02 * mid - .04 * stain, 0, 1), 1.5, ao=np.clip(.92 + .5 * fold_ - .10 * (1 - weave) - .3 * seam, .45, 1))

# Dirty window glass, R of albedo is grime
dg = ss(-.3, 2.4, noise(1.8, 91, 2, 200, sx=.6, sy=2.5)); dg = np.clip(dg + .15 * ss(.5, 2, fine), 0, 1)
gl = mix(C(.075, .085, .09), C(.36, .35, .32), dg * .6)
out('glass', gl, .02 * noise(2.6, 92, 1, 6), np.clip(.06 + .5 * dg, 0, 1), .6, np.zeros((N, N)), np.ones((N, N)))

# Macro grime mask
g = np.stack([ss(-1.2, 1.8, noise(2.2, 95, 1, 80)), ss(-.4, 2.2, noise(1.6, 96, 2, 200, sx=.3, sy=6)), ss(-.6, 1.4, noise(2.6, 97, 1, 40))], -1); save('grime', g, True)
