"""Sandbag walls, shared by street.py and district.py. Bags are laid one at a time from the ground up, and each settles onto what lies under it:
its underside follows the bags below, its ends hang into the gaps, and its top becomes the bed for the next course.
A course of stretchers (bags lying along the wall) alternates with one that has headers (end-on), so that no joint runs up through the wall."""
import numpy as np, math
CELL = .01; X, Y = 2.9, .45   # the height map of what has been laid so far
SHADES = ((1, 1, 1), (.93, .92, .90), (1.05, 1.02, .97), (.88, .88, .85), (.98, .94, .86), (1, .98, .95), (.90, .87, .82), (.90, .90, .83))
N_ROUND, N_LONG = 14, 13

def _blur(a, s):
    k = np.exp(-.5 * (np.arange(-3 * s, 3 * s + 1) / s) ** 2); k /= k.sum(); n = len(k) // 2
    for ax in (0, 1): a = np.apply_along_axis(lambda r: np.convolve(np.pad(r, n, 'edge'), k, 'valid'), ax, a)
    return a
def _pow(t, e): return np.sign(t) * np.abs(t) ** e

class Pile:
    def __init__(s, seed): s.R = np.random.default_rng(seed); s.gx, s.gy = np.meshgrid(np.arange(-X, X, CELL), np.arange(-Y, Y, CELL), indexing='ij'); s.H = np.zeros_like(s.gx); s.bags = []
    def sample(s, a, x, y):
        i = np.clip((x + X) / CELL, 0, a.shape[0] - 1.001); j = np.clip((y + Y) / CELL, 0, a.shape[1] - 1.001); p, q = i.astype(int), j.astype(int); f, g = i - p, j - q
        return (a[p, q] * (1 - f) + a[p + 1, q] * f) * (1 - g) + (a[p, q + 1] * (1 - f) + a[p + 1, q + 1] * f) * g
    def lay(s, x, y, turn, a, b, h, tied=False, top=False, head=False):
        """a, b: half its length and width. h: how thick it lies. tied: its mouth is choked with string, not sewn."""
        R = s.R; ca, sa = math.cos(turn), math.sin(turn); lx = (s.gx - x) * ca + (s.gy - y) * sa; ly = -(s.gx - x) * sa + (s.gy - y) * ca
        inside = (np.abs(lx) < a) & (np.abs(ly) < b); core = (np.abs(lx) < a * .7) & (np.abs(ly) < b * .6); rest = float(np.quantile(s.H[core], .7))
        bed = _blur(np.clip(s.H, rest - .06, rest + .02), 3); calm = rest + (_blur(bed, 7) - rest) * .6   # sand levels itself, so the top is calmer than the bed
        dome = lambda u: np.where(head & ((u < 0) | (not tied)), np.clip(1 - .985 * np.abs(u) ** 5, 0, 1) ** .5, 1.)   # a bag laid end-on is tucked under, which leaves a blunt, rounded end
        ph = R.uniform(0, 6.28, 6); lean = R.uniform(-.10, .10)
        def width(u): w = b * (1 - (0 if head else .13) * np.abs(u) ** 5 + .015 * np.sin(3 * u + ph[0])); w = w * (.35 + .65 * dome(u)); return np.where(tied & (u > .55), w * (1 - .80 * np.clip((u - .55) / .37, 0, 1) ** 1.7) + np.clip(u - .93, 0, 1) * b * 2.2, w)
        def thick(u):
            t = h * np.clip(1 - np.abs(u) ** 5, 0, 1) ** .55 * (1 + lean * u + .05 * np.sin(4 * u + ph[1]))
            if head: t = np.where((u < 0) | (not tied), h * (.12 + .88 * dome(u)) * (1 + lean * u), t)
            return np.maximum(t, np.where(tied & (u > .5), .034, .009))
        def lumps(u, v): return .0045 * np.sin(5.2 * u + ph[2] + 2.1 * v) + .0035 * np.sin(8.5 * u + ph[3] - 2.6 * v)
        # Raise the bed for the next course by this bag's upper side
        u = np.clip(lx / a, -1, 1); q = np.clip(np.abs(ly) / width(u), 0, 1); f = (1 - q ** 2.7) ** (1 / 2.7); up = bed + (calm - bed) * f + thick(u) * .5 * (1 + f); s.H = np.where(inside & (np.abs(ly) < width(u)), np.maximum(s.H, up), s.H)
        # Skin: rings along its length. The last ring at each end is the sewn hem, which is flat
        us = np.sin(np.linspace(-1, 1, N_LONG) * math.pi / 2); us = np.concatenate([[-1.07], us, [1.07]]) if not head else np.append(us, 1.07) if tied else us; th = np.arange(N_ROUND) * 2 * math.pi / N_ROUND - math.pi / 2; e = 2 / 2.7
        U, T = np.meshgrid(us, th, indexing='ij'); c_, s_ = _pow(np.cos(T), e), _pow(np.sin(T), e); uu = np.clip(U, -1, 1); w = width(uu); t = thick(uu)
        if tied: w[-1] *= 1.5; t[-1] = .05
        bulge = 1 + .05 * (1 - np.abs(uu)) * (s_ < .4); py = w * c_ * bulge; py = py + np.sign(c_) * lumps(uu, c_) * (np.abs(c_) > .5); px = U * a + .012 * np.sin(2.5 * c_ + ph[4]) * np.abs(uu) ** 3
        wx, wy = x + px * ca - py * sa, y + px * sa + py * ca; wz = s.sample(bed, wx, wy); wz = wz + (s.sample(calm, wx, wy) - wz) * np.clip(s_, 0, 1) * (thick(uu) > .03) + t * .5 * (1 + s_) + lumps(uu, c_) * np.clip(s_, 0, 1) * (np.abs(uu) < .97)
        if head: wz += h * .42 * (1 - dome(uu))
        hem = np.abs(U) > 1; wz -= hem * .012
        # Texture: once along the bag, and by the true distance round it, starting underneath where the join cannot be seen
        mid = len(us) // 2; P = np.stack([wx, wy, wz], -1); ring = np.linalg.norm(np.roll(P[mid], -1, 0) - P[mid], axis=1); v = np.concatenate([[0], np.cumsum(ring)]) / .55 + R.random()
        along = np.linalg.norm(np.diff(P[:, N_ROUND // 2], axis=0), axis=1); uv_u = np.concatenate([[0], np.cumsum(along)]); uv_u = uv_u / uv_u[-1]; uv_u = 1 - uv_u if R.random() < .5 and not tied else uv_u
        k = R.uniform(.92, 1.05); shade = SHADES[int(R.integers(0, len(SHADES)))]
        s.bags.append((P, uv_u, v, tuple(min(1., .93 * k * q) for q in shade), s_, top, head))
    def build(s, c, height, warp=lambda x, y, z: (x, y, z)):
        """Adds the bags to a chunk, scaled to an exact height. Faces that only touch other bags are left out."""
        z = height / max(b[0][..., 2].max() for b in s.bags); n = 0
        for P, u, v, tint, s_, top, head in s.bags:
            for i in range(P.shape[0] - 1):
                for j in range(N_ROUND):
                    k = (j + 1) % N_ROUND; q = np.array([P[i, k], P[i + 1, k], P[i + 1, j], P[i, j]]); sj = s_[0, j] + s_[0, k]
                    if 0 < i < P.shape[0] - 2 and abs(q[:, 1]).max() < .13 and abs(q[:, 0]).max() < s.end - .16 and (sj < -1.2 or sj > 1.2 and not top): continue
                    c.face([warp(p[0], p[1], p[2] * z) for p in q], 'sandbag', tint, [(u[i], v[j + 1]), (u[i + 1], v[j + 1]), (u[i + 1], v[j]), (u[i], v[j])], True); n += 2
            for r, i in ((P[0], 0), (P[-1], -1)): pts = [warp(p[0], p[1], p[2] * z) for p in r]; uv = [(.4 + p[2] / .55, p[0] / .55) if head else (u[i], v[j]) for j, p in enumerate(r)]; c.face(pts[::-1] if i == 0 else pts, 'sandbag', tint, uv[::-1] if i == 0 else uv, True)
        # A dark core, so that no daylight shows through where bags meet
        e, t = s.inner; xs = np.linspace(-e, e, 12); dark = (.5, .47, .42)
        for a, b in zip(xs, xs[1:]):
            for y in (-.07, .07): q = [(a, y, 0), (b, y, 0), (b, y, t * height), (a, y, t * height)]; c.face([warp(*p) for p in (q if y < 0 else q[::-1])], 'sandbag', dark)
        print('sandbags', len(s.bags), 'bags', n, 'triangles')

def wall(c, seed, half, courses, height, bag=.48, deep=.195, ragged=0., warp=lambda x, y, z: (x, y, z)):
    """A wall 2 * half long. ragged: how much shorter each course is than the one below it."""
    p = Pile(seed); R = p.R; p.end = half
    for k in range(courses):
        e = half - ragged * k * bag / 2; b = deep + .014 * (1 - k / max(1, courses - 1)); n = max(1, round(2 * e / bag)); w = 2 * e / n; slots = []; x = -e
        def header(): slots.append((x + w / 4, True))
        if k % 2: header(); x += w / 2
        while x < e - w * .3:
            if x > e - w * .75: header(); x += w / 2; continue
            if R.random() < .07 and 0 < k < courses - 1: header(); x += w / 2; header(); x += w / 2; continue   # two take the place of one, so the joints stay staggered
            slots.append((x + w / 2, False)); x += w
        top = k == courses - 1; loose = 1.6 if top else 1.
        for i in R.permutation(len(slots)):
            sx, head = slots[i]; near = -1 if sx < 0 else 1
            if head: p.lay(sx + R.uniform(-.008, .008), R.uniform(-.012, .012), math.pi / 2 * (1 if R.random() < .5 else -1) + R.uniform(-.06, .06) * loose, b + .012, w * .27, .138 * R.uniform(.95, 1.05), R.random() < .45, top, True)
            else: p.lay(sx + R.uniform(-.012, .012), R.uniform(-.014, .014) * loose, R.uniform(-.05, .05) * loose + (math.pi if R.random() < .5 else 0), w * R.uniform(.515, .54), b * R.uniform(.95, 1.03), .138 * R.uniform(.94, 1.06), False, top)
    p.inner = (e - .16, (courses - 1) / courses - .03); p.build(c, height, warp)
