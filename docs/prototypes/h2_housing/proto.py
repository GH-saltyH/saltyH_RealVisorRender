"""H2 housing material prototype: offline render of the real KN5 housing from the eye.
Model A = current (CSP ksPerPixelMultiMap approx + H1 C1e fill), model B = proposed (H2: sun visibility + sheen fabric + GGX rubber + skin).
"""
import sys, os, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from PIL import Image
from scene import scene, persp, ortho, basis, cap_mask, EYE

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../../') 
TEX = ROOT + 'texture/GLASS/E1_GEOMETRY/'
OUT = sys.argv[1] if len(sys.argv) > 1 else '.'
W, H, FOV = 640, 360, 100
VIEWS = {'chin': (0, -27), 'left': (38, -30)}

# ids in scene(): 0 FRAME_MAIN 1 BAND_INNER 2 BODY_FABRIC_TRACE 3 DRIVER_FACE 4 DRIVER_BALAKLAVA 5 BODY_NECK 6 BAND_UPPER 7 CAM 8 CAM_FABRIC 9 SCREW_BLACK_BODY 10 GLASS_INT
MAT = {  # settings_mats.ini values (native)
    0: dict(kd=.60, ka=.40, ks=.65, exp=255, tex='frame_txDiffuse.dds'),
    1: dict(kd=.40, ka=.05, ks=.50, exp=63, tex='rubber_txDiffuse.png'),
    2: dict(kd=.30, ka=.051, ks=.35, exp=40, tex='fabric_txDiffuse.dds', nrm='fabric_txNormal.dds', sunSpec=.5, sunExp=15),
    3: dict(kd=.25, ka=.08, ks=.25, exp=120, tex='face_txDiffuse.png', nrm='face_txNormal.dds', sunSpec=.5, sunExp=150),
    4: dict(kd=.15, ka=.051, ks=.50, exp=8, tex='balaklava_txDiffuse.png', nrm='balaklava_txNormal.png'),
}
for k in (5, 6, 9): MAT[k] = dict(kd=.55, ka=.35, ks=.65, exp=100, tex=None)
for k in (7, 8): MAT[k] = dict(kd=.4, ka=.05, ks=.3, exp=25, tex=None)

_tex = {}
def tex(name, srgb_raw=True):
    if name not in _tex:
        im = Image.open(TEX + name); im.load()
        a = np.asarray(im.convert('RGBA')).astype(np.float32) / 255
        _tex[name] = a
    return _tex[name]
def sample(name, uv):
    a = tex(name); h, w = a.shape[:2]
    u = np.mod(uv[..., 0], 1) * w; v = np.mod(uv[..., 1], 1) * h
    x0 = np.floor(u - .5).astype(int); y0 = np.floor(v - .5).astype(int); fx = (u - .5 - x0)[..., None]; fy = (v - .5 - y0)[..., None]
    g = lambda yy, xx: a[np.mod(yy, h), np.mod(xx, w)]
    return (g(y0, x0) * (1 - fx) + g(y0, x0 + 1) * fx) * (1 - fy) + (g(y0 + 1, x0) * (1 - fx) + g(y0 + 1, x0 + 1) * fx) * fy

def norm(v): return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)

# ---------------------------------------------------------------- environment (sunset / low sun)
class Env:
    def __init__(s, sun_az, sun_el, sun_E=4.0, sun_col=(1.0, .62, .34), horizon=(1.0, .72, .48), zenith=(.32, .48, .85), sky_k=.75, ground=(.03, .027, .025)):
        az, el = np.radians(sun_az), np.radians(sun_el)
        # world: -y forward (car nose), +z up, +x = driver left? (sign irrelevant)
        s.L = norm(np.array([np.sin(az) * np.cos(el), -np.cos(az) * np.cos(el), np.sin(el)]))
        s.sun_E = sun_E; s.sun_col = np.array(sun_col); s.horizon = np.array(horizon); s.zenith = np.array(zenith); s.k = sky_k; s.ground = np.array(ground)
    def sky(s, d):
        d = norm(d); z = d[..., 2:3]
        t = np.clip(z, 0, 1) ** .5
        base = s.horizon * (1 - t) + s.zenith * t
        cs = np.clip((d * s.L).sum(-1, keepdims=True), -1, 1)
        glow = 1 + 2.5 * np.clip(cs, 0, 1) ** 8 + .6 * np.clip(cs, 0, 1) ** 2
        sky = base * glow * s.k
        # below horizon: ground + sunlit car / tarmac; warm when facing the sun
        gnd = s.ground * (1 + 2 * np.clip(cs, 0, 1) ** 4) + .02
        return np.where(z > 0, sky, gnd)
    def sky_with_sun(s, d, sun_cos=.9995):
        cs = (norm(d) * s.L).sum(-1, keepdims=True)
        return s.sky(d) + np.where(cs > sun_cos, s.sun_col * 60, 0)

# ---------------------------------------------------------------- visibility (shadow maps along many directions)
def fib(n):
    i = np.arange(n) + .5; phi = np.arccos(1 - 2 * i / n); th = np.pi * (1 + 5 ** .5) * i
    return np.stack([np.cos(th) * np.sin(phi), np.sin(th) * np.sin(phi), np.cos(phi)], -1)

CENTER = np.array([0, -0.02, -0.02]); SIZE = .46
def shadow_maps(V, I, keep, dirs, N):
    maps = []
    for L in dirs:
        dep, (r, u, f) = ortho(V, I, CENTER, -L, SIZE, N, keep=keep)
        maps.append((dep, r, u, f))
    return maps
def lookup(maps, P, Nrm, N, bias=.0012, off=.0010):
    """visibility (0/1, 3x3 PCF) of points P toward each map's light"""
    out = []
    for dep, r, u, f in maps:
        Q = P + Nrm * off - (-f) * 0  # normal offset
        q = Q - CENTER
        sx = (q @ r / SIZE * .5 + .5) * N; sy = (.5 - q @ u / SIZE * .5) * N; sz = q @ f
        acc = 0
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                ix = np.clip((sx + dx).astype(int), 0, N - 1); iy = np.clip((sy + dy).astype(int), 0, N - 1)
                acc = acc + (sz <= dep[iy, ix] + bias)
        out.append(acc / 9)
    return np.stack(out, -1)

# ---------------------------------------------------------------- BRDF pieces
def ggx_spec(n, v, l, rough, f0):
    h = norm(v + l); nh = np.clip((n * h).sum(-1), 0, 1); nl = np.clip((n * l).sum(-1), 0, 1); nv = np.clip((n * v).sum(-1), 1e-3, 1)
    a = rough ** 2; a2 = a * a
    D = a2 / (np.pi * (nh * nh * (a2 - 1) + 1) ** 2)
    k = a / 2; G = (nl / (nl * (1 - k) + k)) * (nv / (nv * (1 - k) + k))
    vh = np.clip((v * h).sum(-1), 0, 1); F = f0 + (1 - f0) * (1 - vh) ** 5
    return D * G * F / np.maximum(4 * nl * nv, 1e-4) * nl
def charlie(n, v, l, rough):
    """Estevez-Kulla 'Charlie' sheen D + Neubelt visibility, times NdotL"""
    h = norm(v + l); nh = np.clip((n * h).sum(-1), 0, 1); nl = np.clip((n * l).sum(-1), 0, 1); nv = np.clip((n * v).sum(-1), 1e-3, 1)
    a = rough ** 2; inv = 1 / a; sin2 = 1 - nh * nh
    D = (2 + inv) * np.power(np.maximum(sin2, 1e-6), inv * .5) / (2 * np.pi)
    Vis = 1 / np.maximum(4 * (nl + nv - nl * nv), 1e-3)
    return D * Vis * nl

def fiber_noise(seed=3, n=512):
    """tileable fleece micro detail: sparse bright tufts over fine grain (no projection streaks)"""
    rng = np.random.default_rng(seed)
    f = np.fft.fft2(rng.standard_normal((n, n)))
    ky = np.fft.fftfreq(n)[:, None]; kx = np.fft.fftfreq(n)[None, :]; k = np.hypot(kx, ky)
    grain = np.real(np.fft.ifft2(f * np.exp(-(k / .18) ** 2)))
    tufts = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * np.exp(-(k / .05) ** 2)))
    g = (grain - grain.mean()) / grain.std(); t = (tufts - tufts.mean()) / tufts.std()
    h = .55 * g + .45 * t
    gy, gx = np.gradient(h)
    nrm = norm(np.stack([-gx * 1.6, -gy * 1.6, np.ones_like(h)], -1))
    # fibre orientation for the sheen lobe: standing fibres point every which way -> a much wider normal spread than the
    # surface bumps (independent fine noise, steep)
    fr = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * np.exp(-(k / .25) ** 2))); fr /= fr.std()
    fy, fx = np.gradient(fr)
    fnr = norm(np.stack([-fx * 3.5, -fy * 3.5, np.ones_like(h)], -1))
    tip = np.clip((h - .2) / 1.6, 0, 1) ** 1.2 * np.clip(fr * .5 + .6, 0, 1.5)   # fibre tips that stand out
    return np.concatenate([nrm, fnr], -1).astype(np.float32), tip.astype(np.float32)
FIB_N, FIB_T = fiber_noise()
def fib_sample(uv, scale):
    n = FIB_N.shape[0]; x = (np.mod(uv[..., 0] * scale, 1) * n).astype(int) % n; y = (np.mod(uv[..., 1] * scale, 1) * n).astype(int) % n
    return FIB_N[y, x], FIB_T[y, x]

def tonemap(x, exposure):
    x = np.maximum(x * exposure, 0)
    a, b, c, d, e = 2.51, .03, 2.43, .59, .14   # ACES fit
    y = np.clip((x * (a * x + b)) / (x * (c * x + d) + e), 0, 1)
    return np.where(y <= .0031308, 12.92 * y, 1.055 * y ** (1 / 2.4) - .055)

# ---------------------------------------------------------------- main
def main():
    V, I, MID = scene()
    cap = cap_mask(V, I, MID)
    occl = (MID != 10) & ~cap
    eng_occl = occl & (MID != 0)          # engine path: FRAME_MAIN shell shadow caster retired (NATIVE_SHELL_SHADOW=false)
    dirs = fib(160); NV = 384
    print('building visibility maps...')
    skymaps = shadow_maps(V, I, occl, dirs, NV)
    for vname, (yaw, pitch) in VIEWS.items():
        render_view(V, I, MID, occl, eng_occl, dirs, skymaps, NV, vname, yaw, pitch)

def render_view(V, I, MID, occl, eng_occl, dirs, skymaps, NV, vname, yaw, pitch):
    pr = np.radians(pitch); yr = np.radians(yaw)
    look = np.array((-np.sin(yr) * np.cos(pr), -np.cos(yr) * np.cos(pr), np.sin(pr)))
    bid, b, hit = persp(V, I, EYE, look, (0, 0, 1), W, H, FOV, keep=occl)
    t = np.maximum(bid, 0); mid = np.where(hit, MID[t], -1)
    attr = lambda c0, c1: (b[..., :, None] * V[I[t], c0:c1]).sum(2)
    P = attr(0, 3); Ng = norm(attr(3, 6)); UV = attr(6, 8); Tg = norm(attr(8, 11))
    r_, u_, f_ = basis(look, np.array((0, 0, 1.)))
    t_ = np.tan(np.radians(FOV) / 2)
    px = (np.arange(W) + .5) / W * 2 - 1; py = 1 - (np.arange(H) + .5) / H * 2
    ray = norm(f_ + px[None, :, None] * t_ * r_ + py[:, None, None] * t_ * H / W * u_)
    Vv = -ray
    Ng = np.where(((Ng * Vv).sum(-1, keepdims=True) < 0), -Ng, Ng)  # two-sided interior, face the eye
    Ps = P[hit]; Ns = Ng[hit]

    # sky visibility: 160 directions, cosine weights later
    vis_full = lookup(skymaps, Ps, Ns, NV)  # (n,160)
    scenes = {
        'S1_backlit_sunset': Env(sun_az=-25, sun_el=7),
        'S2_side_sun': Env(sun_az=-80, sun_el=14, sun_col=(1, .75, .5)),
        'S3_sun_behind': Env(sun_az=170, sun_el=18, sun_col=(1, .8, .6)),
    }
    NS = 1536
    results = {}
    for name, env in scenes.items():
        print(vname, name)
        L = env.L
        sun_vis = lookup(shadow_maps(V, I, occl, [L], NS), Ps, Ns, NS, bias=.0008, off=.0006)[:, 0]
        sun_eng = lookup(shadow_maps(V, I, eng_occl, [L], NS), Ps, Ns, NS, bias=.0008, off=.0006)[:, 0]
        sky_d = env.sky(dirs)                      # (160,3)
        cosw = np.clip(Ns @ dirs.T, 0, None)       # (n,160)
        dw = 4 * np.pi / len(dirs)
        E_sky = (vis_full * cosw) @ sky_d * dw     # irradiance with opening visibility (n,3)
        ao = (vis_full * cosw).sum(1) * dw / np.pi
        m = mid[hit]; uv = UV[hit]; v = Vv[hit]; tg = Tg[hit]
        A = np.zeros((len(m), 3)); B = np.zeros((len(m), 3))
        for k, mt in MAT.items():
            s = m == k
            if not s.any(): continue
            n0 = Ns[s]; vv = v[s]; uvk = uv[s]
            txd = sample(mt['tex'], uvk)[:, :3] if mt.get('tex') else np.full((s.sum(), 3), .1)
            # normal-mapped normal (native map, with its projection artifacts)
            if mt.get('nrm'):
                tn = sample(mt['nrm'], uvk)[:, :3] * 2 - 1
                tt = norm(tg[s] - n0 * (tg[s] * n0).sum(-1, keepdims=True)); bt = np.cross(n0, tt)
                nm = norm(tn[:, :1] * tt + tn[:, 1:2] * bt + tn[:, 2:3] * n0)
            else:
                nm = n0
            l = np.broadcast_to(L, n0.shape)
            # ---------------- A: CSP native + H1 C1e fill
            nl = np.clip((nm * l).sum(-1), 0, 1)
            hv = norm(vv + l); nh = np.clip((nm * hv).sum(-1), 0, 1)
            amb = env.sky(np.array([[0, 0, 1.]]))[0] * .8      # CSP ambient ~ sky (uniform, opening-blind)
            sunc = env.sun_col * env.sun_E
            diff = txd * (mt['ka'] * amb + mt['kd'] * sunc * (nl * sun_eng[s])[:, None])
            spec = mt['ks'] * nh ** mt['exp'] * nl * sun_eng[s]
            if mt.get('sunSpec'): spec = spec + mt['sunSpec'] * nh ** mt['sunExp'] * nl * sun_eng[s]
            fill = txd * mt['kd'] * E_sky[s]                    # = albedo x kd x pi x AO x env (C1e integrated)
            gloss = 0
            if k <= 1:
                R = 2 * (n0 * vv).sum(-1, keepdims=True) * n0 - vv
                F = .04 + .96 * (1 - np.clip((n0 * vv).sum(-1), 0, 1)) ** 5
                visR = (vis_full[s] * np.clip(R @ dirs.T, 0, None) ** 8).sum(1) / np.maximum((np.clip(R @ dirs.T, 0, None) ** 8).sum(1), 1e-6)
                gloss = env.sky(R) * (F * visR * mt['ks'])[:, None]
            A[s] = diff + spec[:, None] * sunc + fill + gloss
            # ---------------- B: proposed H2
            sv = sun_vis[s][:, None]; Esun = sunc * sv
            if k in (2, 4, 8):        # fleece / knit: dark albedo, fibre detail, Charlie sheen
                lum = txd.mean(1, keepdims=True)
                base = .040 if k == 2 else .045
                alb = base * np.clip(lum / max(lum.mean(), 1e-3), .4, 2.2) ** 1.5 * np.array([1, .98, .95])
                fn, tip = fib_sample(uvk, 14.0 if k == 2 else 10.0)
                tt = norm(tg[s] - n0 * (tg[s] * n0).sum(-1, keepdims=True)); bt = np.cross(n0, tt)
                nf = norm(fn[:, :1] * tt + fn[:, 1:2] * bt + fn[:, 2:3] * n0)
                nfs = norm(fn[:, 3:4] * tt + fn[:, 4:5] * bt + fn[:, 5:6] * n0)
                wrap = np.clip(((nf * l).sum(-1) + .25) / 1.25, 0, 1)
                d = alb / np.pi * (Esun * wrap[:, None]) + alb / np.pi * E_sky[s] * .9
                sh_col = np.array([.55, .52, .50]) * (.3 + 3.0 * tip)[:, None]
                sh = charlie(nfs, vv, l, .5)
                # backlit fibre tips: forward scattering (Henyey-Greenstein g .55) toward the eye, only where the sun reaches
                cfs = np.clip((-vv * l).sum(-1), -1, 1); g = .55
                hg = (1 - g * g) / (4 * np.pi * (1 + g * g - 2 * g * cfs) ** 1.5)
                fs = .35 * tip * hg * np.clip((n0 * l).sum(-1) + .3, 0, 1)
                # sheen under sky: approximate with reflection-weighted sky irradiance (fibres catch the opening light at grazing view)
                nv = np.clip((nf * vv).sum(-1), 0, 1)
                sh_sky = (1 - nv) ** 3 * .35
                B[s] = txd * mt['ka'] * amb + d + sh_col * (Esun * sh[:, None]) + Esun * fs[:, None] * .5 + sh_col * E_sky[s] / np.pi * sh_sky[:, None]
            elif k == 1:              # rubber tube: dark dielectric, GGX r .32
                alb = np.array([.045, .045, .048])
                spec_sun = ggx_spec(n0, vv, l, .22, .04)
                R = 2 * (n0 * vv).sum(-1, keepdims=True) * n0 - vv
                wR = np.clip(R @ dirs.T, 0, None) ** 48
                visR = (vis_full[s] * wR).sum(1) / np.maximum(wR.sum(1), 1e-6)
                # prefiltered env: average a small cone around R
                envR = (wR[:, :, None] * sky_d[None]).sum(1) / np.maximum(wR.sum(1), 1e-6)[:, None]
                F = .04 + .96 * (1 - np.clip((n0 * vv).sum(-1), 0, 1)) ** 5
                B[s] = txd * mt['ka'] * amb + alb / np.pi * (Esun * np.clip((n0 * l).sum(-1), 0, 1)[:, None] + E_sky[s]) + Esun * spec_sun[:, None] + envR * (F * visR)[:, None] * 1.0
            elif k == 3:              # skin: linear albedo, wrap + red scatter, soft GGX
                alb = np.clip(txd ** 2.2, 0, 1) * .85
                nl0 = (nm * l).sum(-1)
                wr = np.clip((nl0[:, None] + np.array([.55, .30, .22])) / (1 + np.array([.55, .30, .22])), 0, 1) ** 1.3
                d = alb / np.pi * (Esun * wr + E_sky[s])
                B[s] = txd * mt['ka'] * amb + d + Esun * ggx_spec(nm, vv, l, .42, .028)[:, None]
            else:                     # frame / hard plastics: unchanged native look but with true sun visibility
                B[s] = txd * (mt['kd'] * Esun * np.clip((nm * l).sum(-1), 0, 1)[:, None]) + txd * mt['kd'] * E_sky[s] + mt['ks'] * (nh ** mt['exp'])[:, None] * Esun
        # outside (through the visor): environment x visor transmission
        imgA = np.zeros((H, W, 3)); imgB = np.zeros((H, W, 3))
        bg = env.sky_with_sun(ray) * .8
        imgA[:] = bg; imgB[:] = bg
        imgA[hit] = A; imgB[hit] = B
        SV = np.full((H, W), -1.0); SV[hit] = sun_vis * np.clip(Ns @ L, 0, 1)
        results[name] = (imgA, imgB, mid)
        np.savez_compressed(f'{OUT}/proto_{vname}_{name}.npz', A=imgA.astype(np.float32), B=imgB.astype(np.float32), mid=mid, sunvis=SV.astype(np.float32))
        print(' sun-visible fraction (B,true) %.3f  (A,engine no shell) %.3f  mean AO %.3f' % (sun_vis.mean(), sun_eng.mean(), ao.mean()))
    return results

if __name__ == '__main__':
    main()
