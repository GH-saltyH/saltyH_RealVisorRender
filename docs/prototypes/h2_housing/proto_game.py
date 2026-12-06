"""H2b game-faithful prototype (docs/RAINFX_V2_TRAIL_REVIEW3.md section 127).

proto.py rendered 640 px at 100 deg: a chin pixel was ~0.37 mm, so the 0.4-0.8 mm fibre noise was sub-pixel and point
sampling turned it into per-pixel sparkle. The game renders 1620x912 at 41 deg vertical: ~0.08 mm per pixel at 10 cm, the
same texture is magnified into smooth 2-3 mm blobs (game: a grey sponge, no sparkle). This prototype samples like the game:
game resolution / FOV, the BAKED .dds textures with their mip chains, anisotropic-style LOD from the UV footprint.

    python proto_game.py <out dir> [variant ...]      variants: h2b (current game shader), v2 (redesign)
"""
import sys, os, struct, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from PIL import Image
from scene import scene, persp, ortho, basis, cap_mask, EYE
from proto import Env, fib, shadow_maps, lookup, norm, sample, tonemap, CENTER, SIZE

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../../')
FX = ROOT + 'texture/GLASS/FX/'
W, H, VFOV = 1620, 912, 41.2
FABRIC = 2                        # scene() id of BODY_FABRIC_TRACE
KD, KA = .30, .051                 # settings_mats.ini BODY_FABRIC_TRACE
MEAN_LUM = .247


def load_dds(path):
    b = open(path, 'rb').read()
    h, w, mips = struct.unpack_from('<III', b, 12)[0], struct.unpack_from('<I', b, 16)[0], struct.unpack_from('<I', b, 28)[0]
    off = 4 + 124 + 20; levels = []
    for _ in range(mips):
        n = h * w * 4
        levels.append(np.frombuffer(b, np.uint8, n, off).reshape(h, w, 4).astype(np.float32) / 255); off += n
        h, w = max(h // 2, 1), max(w // 2, 1)
    return levels


def bilinear(a, t):   # a (h,w,c), t texel coords (n,2), wrap
    h, w = a.shape[:2]
    x = t[:, 0] - .5; y = t[:, 1] - .5; x0 = np.floor(x).astype(int); y0 = np.floor(y).astype(int); fx = (x - x0)[:, None]; fy = (y - y0)[:, None]
    g = lambda yy, xx: a[np.mod(yy, h), np.mod(xx, w)]
    return (g(y0, x0) * (1 - fx) + g(y0, x0 + 1) * fx) * (1 - fy) + (g(y0 + 1, x0) * (1 - fx) + g(y0 + 1, x0 + 1) * fx) * fy


def trilinear(levels, uv, lod):
    lod = np.clip(np.nan_to_num(lod), 0, len(levels) - 1); l0 = np.floor(lod).astype(int); f = (lod - l0)[:, None]
    out = np.zeros((len(uv), levels[0].shape[2]), np.float32)
    for l in np.unique(l0):
        s = l0 == l; a = levels[l]; b = levels[min(l + 1, len(levels) - 1)]
        out[s] = bilinear(a, uv[s] * a.shape[1::-1]) * (1 - f[s]) + bilinear(b, uv[s] * b.shape[1::-1]) * f[s]
    return out


def footprint_lod(Tmap, mask, aniso=16):
    """Tmap (H,W,2) texel coords of the finest level; anisotropic LOD = log2(max(major / aniso, minor))"""
    dx = np.zeros_like(Tmap); dy = np.zeros_like(Tmap)
    dx[:, :-1] = Tmap[:, 1:] - Tmap[:, :-1]; dy[:-1] = Tmap[1:] - Tmap[:-1]
    okx = np.zeros(mask.shape, bool); okx[:, :-1] = mask[:, 1:] & mask[:, :-1]
    oky = np.zeros(mask.shape, bool); oky[:-1] = mask[1:] & mask[:-1]
    lx = np.where(okx, np.linalg.norm(dx, axis=-1), np.nan); ly = np.where(oky, np.linalg.norm(dy, axis=-1), np.nan)
    lx = np.where(np.isnan(lx), ly, lx); ly = np.where(np.isnan(ly), lx, ly)
    major = np.fmax(lx, ly); minor = np.fmin(lx, ly)
    return np.nan_to_num(np.log2(np.maximum(np.fmax(major / aniso, minor), 1e-6)), nan=0.0).clip(0, 20)


def charlie(nh, nl, nv, inv):
    sin2 = np.maximum(1 - nh * nh, 1e-6)
    D = (2 + inv) * sin2 ** (inv * .5) / (2 * np.pi)
    return D / np.maximum(4 * (nl + nv - nl * nv), 1e-3) * nl


def frame(n):
    t1 = norm(np.cross(np.where(np.abs(n[:, 1:2]) < .9, [[0, 1, 0]], [[1, 0, 0]]), n)); t2 = np.cross(n, t1)
    return t1, t2


def decode(xy, n, t1, t2, strength=1.0):
    xy = (xy * 2 - 1) * strength
    z = np.sqrt(np.clip(1 - (xy * xy).sum(-1, keepdims=True), 0, 1))
    return norm(xy[:, :1] * t1 + xy[:, 1:2] * t2 + z * n)


def shade_h2b(c, P):
    """exact port of visorHousingFill.hlsl H2b (section 126)"""
    A, B = c['fa'], c['fb']
    t1, t2 = frame(c['n'])
    nfs = decode(A[:, :2], c['n'], t1, t2); nf = decode(B[:, :2], c['n'], t1, t2, P.get('bump', 1))
    tip = A[:, 2:3]
    lum = c['tx'].mean(1, keepdims=True)
    alb = P['albedo'] * np.clip(lum / MEAN_LUM, .4, 2.2) ** 1.5 * np.array([1, .98, .95])
    L = c['L']; V = c['v']; Esun = c['Esun']
    wrap = np.clip(((nf * L).sum(-1, keepdims=True) + .25) / 1.25, 0, 1)
    diffuse = alb / np.pi * Esun * wrap + alb * c['aoenv'] * .9
    shc = np.array([.55, .52, .50]) * (.3 + 3 * tip)
    Hh = norm(V + L)
    nh = np.clip((nfs * Hh).sum(-1), 0, 1); nl = np.clip((nfs * L).sum(-1), 0, 1); nv = np.clip((nfs * V).sum(-1), 0, 1)
    ch = charlie(nh, nl, nv, 4.0)[:, None]
    cfs = (-V * L).sum(-1, keepdims=True); g = .55
    hg = (1 - g * g) / (4 * np.pi * np.maximum(1 + g * g - 2 * g * cfs, 1e-4) ** 1.5)
    fwd = .35 * tip * hg * np.clip((c['n'] * L).sum(-1, keepdims=True) + .3, 0, 1)
    sky = shc * c['aoenv'] * (1 - nv[:, None]) ** 3 * .35
    return diffuse + shc * Esun * ch + Esun * fwd * .5 + sky


def shade_v2(c, P):
    """redesign (section 127): physical-scale detail; sparkle = sparse tips at ~1-3 px, soft clumps, sheen from tips only"""
    A, B = c['fa'], c['fb']
    t1, t2 = frame(c['n'])
    nfs = decode(A[:, :2], c['n'], t1, t2)                     # per-tip random fibre direction
    nf = decode(B[:, :2], c['n'], t1, t2, P.get('bump', 1))     # soft clumps
    tip = A[:, 2:3]                                             # sparse tips (mean ~P tip density)
    clump = B[:, 2:3]                                           # clump height 0..1
    lum = c['tx'].mean(1, keepdims=True)
    alb = P['albedo'] * np.clip(lum / MEAN_LUM, .6, 1.6) ** P.get('contrast', .7) * (.65 + .7 * clump) * np.array([1, .98, .95])
    L = c['L']; V = c['v']; n = c['n']; Esun = c['Esun']
    wrap = np.clip(((nf * L).sum(-1, keepdims=True) + .3) / 1.3, 0, 1)
    diffuse = alb / np.pi * Esun * wrap + alb * c['aoenv'] * .9
    # body sheen: a weak fuzz lobe on the base normal (grazing light / view), not on the steep fibres
    Hh = norm(V + L)
    nb = norm(n + (nf - n) * P.get('fuzz_bump', .35))   # partly the clump normal: breaks mesh facets, keeps clumps soft
    nhb = np.clip((nb * Hh).sum(-1), 0, 1); nlb = np.clip((nb * L).sum(-1), 0, 1); nvb = np.clip((nb * V).sum(-1), 0, 1)
    body = P['fuzz'] * charlie(nhb, nlb, nvb, 2.0)[:, None] * Esun * np.array([.5, .48, .46])
    # tip glints: each tip is a tiny cylinder with its own random orientation -> sharp-ish lobe on the fibre normal
    nh = np.clip((nfs * Hh).sum(-1), 0, 1); nl = np.clip((nfs * L).sum(-1), 0, 1); nv = np.clip((nfs * V).sum(-1), 0, 1)
    glint = P['glint'] * tip * (charlie(nh, nl, nv, P.get('glint_inv', 8.0))[:, None]) * Esun
    cfs = (-V * L).sum(-1, keepdims=True); g = .6
    hg = (1 - g * g) / (4 * np.pi * np.maximum(1 + g * g - 2 * g * cfs, 1e-4) ** 1.5)
    fwd = P['forward'] * tip * hg * np.clip((n * L).sum(-1, keepdims=True) + .3, 0, 1) * Esun
    sky = P['skyfuzz'] * alb * c['aoenv'] * (1 - nvb[:, None]) ** 4
    return diffuse + body + glint + fwd + sky


def v2_textures(n=1024, seed=5, tip_frac=.24):
    """fabric_fiber v2 in memory (same packing as build_fabric_fiber.py): physical tile 40 mm at scale 18 -> 0.04 mm / texel"""
    rng = np.random.default_rng(seed)
    k = np.hypot(np.fft.fftfreq(n)[:, None], np.fft.fftfreq(n)[None, :])
    band = lambda sigma: (lambda x: (x - x.mean()) / x.std())(np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * np.exp(-(k / sigma) ** 2))))
    clump = band(.012)                       # ~2.5 mm clumps (wavelength ~60 texels)
    fine = band(.12)                         # ~0.3 mm grain
    hgt = .75 * clump + .25 * fine
    gy, gx = np.gradient(hgt)
    bump = norm(np.stack([-gx * 6, -gy * 6, np.ones_like(hgt)], -1))
    # tips: short anti-aliased fibre strands (length 3-8 texels = 0.12-0.32 mm, ~2-6 game px at 10 cm), random direction,
    # denser on clump tops; each strand carries one random fibre normal (its glint direction)
    nseed = int(n * n * tip_frac / 6)
    cand = rng.integers(0, n, (nseed * 3, 2))
    keep = rng.random(nseed * 3) < np.exp(-.9 * np.clip(clump[cand[:, 1], cand[:, 0]], -2, 2)) * .5
    seeds = cand[keep][:nseed]
    tips = np.zeros((n, n)); fxy = np.zeros((n, n, 2)); wsum = np.zeros((n, n))
    for (x, y) in seeds:
        a0 = rng.random() * np.pi; ln = 3 + 5 * rng.random(); br = .5 + .5 * rng.random()
        curve = (rng.random() - .5) * .6
        ang = rng.random() * 2 * np.pi; tilt = .55 + .4 * rng.random()
        for s_ in np.linspace(-.5, .5, int(ln * 2) + 2):
            a = a0 + curve * s_
            px = x + np.cos(a) * s_ * ln; py = y + np.sin(a) * s_ * ln
            ix, iy = int(np.floor(px)), int(np.floor(py)); fx, fy = px - ix, py - iy
            for dx, dy, w in ((0, 0, (1 - fx) * (1 - fy)), (1, 0, fx * (1 - fy)), (0, 1, (1 - fx) * fy), (1, 1, fx * fy)):
                X, Y = (ix + dx) % n, (iy + dy) % n
                v = w * br * (1 - abs(s_) * .8)
                if v > tips[Y, X]: tips[Y, X] = v
                fxy[Y, X] += w * np.array([np.cos(ang), np.sin(ang)]) * tilt; wsum[Y, X] += w
    tips = np.clip(tips * 1.6, 0, 1)
    fib_xy = np.where(wsum[..., None] > 1e-6, fxy / np.maximum(wsum[..., None], 1e-6), 0)
    rnd = rng.random((n, n)) * 2 * np.pi
    fib_xy = np.where(wsum[..., None] > 1e-6, fib_xy, np.stack([np.cos(rnd), np.sin(rnd)], -1) * .7)
    a = np.concatenate([fib_xy * .5 + .5, np.clip(tips, 0, 1)[..., None], np.ones((n, n, 1))], -1).astype(np.float32)
    hn = (hgt - hgt.min()) / (hgt.max() - hgt.min())
    b = np.concatenate([bump[..., :2] * .5 + .5, hn[..., None], np.ones((n, n, 1))], -1).astype(np.float32)
    def mips(x):
        lv = [x]
        while lv[-1].shape[0] > 1:
            y = lv[-1]; h = y.shape[0]; lv.append(y.reshape(h // 2, 2, h // 2, 2, 4).mean((1, 3)))
        return [np.round(l * 255) / 255 for l in lv]   # 8-bit like the DDS
    return mips(a), mips(b)


def render(outdir, variants):
    V, I, MID = scene()
    cap = cap_mask(V, I, MID)
    occl = (MID != 10) & ~cap
    pr = np.radians(-52); look = np.array((0, -np.cos(pr), np.sin(pr)))
    hfov = np.degrees(2 * np.arctan(np.tan(np.radians(VFOV) / 2) * W / H))
    bid, b, hit = persp(V, I, EYE, look, (0, 0, 1), W, H, hfov, keep=occl)
    t = np.maximum(bid, 0); mid = np.where(hit, MID[t], -1)
    fab = hit & (mid == FABRIC)
    attr = lambda c0, c1: (b[..., :, None] * V[I[t], c0:c1]).sum(2)
    P = attr(0, 3); N = norm(attr(3, 6)); UV = attr(6, 8)
    r_, u_, f_ = basis(look, np.array((0, 0, 1.))); tt = np.tan(np.radians(hfov) / 2)
    px = (np.arange(W) + .5) / W * 2 - 1; py = 1 - (np.arange(H) + .5) / H * 2
    ray = norm(f_ + px[None, :, None] * tt * r_ + py[:, None, None] * tt * H / W * u_)
    N = np.where(((N * -ray).sum(-1, keepdims=True) < 0), -N, N)
    dist = np.linalg.norm(P - EYE, axis=-1)
    print('fabric px', fab.sum(), 'pixel size at fabric median %.3f mm' % (np.median(dist[fab]) * 2 * np.tan(np.radians(VFOV) / 2) / H * 1000))
    # sky irradiance on a sub-grid (smooth), sun visibility per pixel
    dirs = fib(96); NV = 256
    sub = np.zeros_like(fab); sub[::4, ::4] = True; sub &= fab
    vis = lookup(shadow_maps(V, I, occl, dirs, NV), P[sub], N[sub], NV).astype(np.float32)
    scenes = {'S1_backlit_sunset': Env(sun_az=-25, sun_el=7), 'S2_side_sun': Env(sun_az=-80, sun_el=14, sun_col=(1, .75, .5)),
              'S3_sun_behind': Env(sun_az=170, sun_el=18, sun_col=(1, .8, .6))}
    tx = sample('fabric_txDiffuse.dds', UV[fab])[:, :3]
    textures = {'h2b': (load_dds(FX + 'fabric_fiber_a.dds'), load_dds(FX + 'fabric_fiber_b.dds'), 14.0)}
    if 'v2' in variants:
        a2, b2 = v2_textures(); textures['v2'] = (a2, b2, 18.0)
    params = {'h2b': dict(albedo=.040), 'v2': dict(albedo=.035, fuzz=1.2, glint=4.0, glint_inv=6.0, forward=.8, skyfuzz=.15, bump=.6, contrast=.7)}
    out = {}
    for sname, env in scenes.items():
        L = env.L
        sv = lookup(shadow_maps(V, I, occl, [L], 1536), P[fab], N[fab], 1536, bias=.0008, off=.0006)[:, 0]
        cosw = np.clip(N[sub] @ dirs.T, 0, None); dw = 4 * np.pi / len(dirs)
        Esky = (vis * cosw) @ env.sky(dirs) * dw / np.pi         # = AO x env (pi x AO x env is the irradiance)
        grid = np.zeros((H, W, 3), np.float32); grid[sub] = Esky
        # nearest sub-grid sample for every fabric pixel
        yy, xx = np.nonzero(fab); gy = (yy // 4) * 4; gx = (xx // 4) * 4
        aoenv = grid[gy, gx]; okg = sub[gy, gx]
        aoenv[~okg] = Esky.mean(0)
        sunc = env.sun_col * env.sun_E
        amb = env.sky(np.array([[0, 0, 1.]]))[0] * .8
        for vname in variants:
            la, lb, scale = textures[vname]
            T = UV * scale
            lod = footprint_lod(T * la[0].shape[0], fab)[fab]
            c = dict(n=N[fab], v=-ray[fab], L=np.broadcast_to(L, (fab.sum(), 3)), Esun=sunc * sv[:, None], aoenv=aoenv, tx=tx,
                     fa=trilinear(la, T[fab], lod), fb=trilinear(lb, T[fab], lod + np.log2(lb[0].shape[0] / la[0].shape[0])))
            col = (shade_h2b if vname == 'h2b' else shade_v2)(c, params[vname]) + tx * KA * amb   # engine ksAmbient residual
            img = np.zeros((H, W, 3), np.float32); img[:] = .03; img[fab] = col
            out[(sname, vname)] = img
            lum = col @ np.array([.2126, .7152, .0722]); lit = sv > .15
            st = dict(p50=float(np.percentile(lum, 50)), p99=float(np.percentile(lum, 99)),
                      lit_p50=float(np.percentile(lum[lit], 50)) if lit.sum() > 100 else None,
                      lit_p99=float(np.percentile(lum[lit], 99)) if lit.sum() > 100 else None, lit_frac=float(lit.mean()),
                      full_p50=float(np.percentile(lum[sv > .9], 50)) if (sv > .9).sum() > 100 else None,
                      full_p99=float(np.percentile(lum[sv > .9], 99)) if (sv > .9).sum() > 100 else None)
            print(sname, vname, json.dumps({k: (round(v, 4) if isinstance(v, float) else v) for k, v in st.items()}))
            Image.fromarray((tonemap(img, 1.0) * 255).astype(np.uint8)).save(f'{outdir}/pg_{sname}_{vname}.png')
    return out


if __name__ == '__main__':
    render(sys.argv[1], sys.argv[2:] or ['h2b', 'v2'])
