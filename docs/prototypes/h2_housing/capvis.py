"""Visual check: does the FRAME_MAIN opening cap block the H1 visibility rays the game traces (two-sided BVH)?
Configs: game (cap in BVH) / cap removed / FRAME_MAIN hidden. Per pixel: cosine-weighted open fraction, split into
rays leaving through the visor glass (opening) vs elsewhere (neck / bottom of the helmet)."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from PIL import Image, ImageDraw
from scene import scene, persp, ortho, basis, cap_mask, EYE
from proto import fib, CENTER, SIZE, norm
OUT = sys.argv[1]
W, H, FOV = 480, 270, 100
V, I, MID = scene()
cap = cap_mask(V, I, MID)
glass = MID == 10
base = ~glass
configs = {'a_game_cap_in_BVH': base, 'b_cap_removed': base & ~cap, 'c_FRAME_MAIN_hidden': base & (MID != 0)}

def gbuffer(yaw, pitch, keep):
    pr, yr = np.radians(pitch), np.radians(yaw)
    look = np.array((-np.sin(yr) * np.cos(pr), -np.cos(yr) * np.cos(pr), np.sin(pr)))
    bid, b, hit = persp(V, I, EYE, look, (0, 0, 1), W, H, FOV, keep=keep)
    t = np.maximum(bid, 0)
    P = (b[..., :, None] * V[I[t], 0:3]).sum(2); N = norm((b[..., :, None] * V[I[t], 3:6]).sum(2))
    r_, u_, f_ = basis(look, np.array((0, 0, 1.))); tt = np.tan(np.radians(FOV) / 2)
    px = (np.arange(W) + .5) / W * 2 - 1; py = 1 - (np.arange(H) + .5) / H * 2
    ray = norm(f_ + px[None, :, None] * tt * r_ + py[:, None, None] * tt * H / W * u_)
    N = np.where(((N * -ray).sum(-1, keepdims=True) < 0), -N, N)
    return hit, MID[t], P, N, look

def open_split(P, N, keep, dirs, NM=384):
    """cosine-weighted visibility, split by whether the escaping ray crosses the visor glass"""
    cosw = np.clip(N @ dirs.T, 0, None)
    via_glass = np.zeros(len(P)); other = np.zeros(len(P))
    for k, L in enumerate(dirs):
        if cosw[:, k].max() <= 0: continue
        dep, (r, u, f) = ortho(V, I, CENTER, -L, SIZE, NM, keep=keep)
        gdep, _ = ortho(V, I, CENTER, -L, SIZE, NM, keep=glass)
        q = P + N * .001 - CENTER
        sx = np.clip(((q @ r / SIZE * .5 + .5) * NM).astype(int), 0, NM - 1); sy = np.clip(((.5 - q @ u / SIZE * .5) * NM).astype(int), 0, NM - 1)
        sz = q @ f
        vis = sz <= dep[sy, sx] + .0012
        g = gdep[sy, sx] < sz - .001          # the glass lies between the point and the escape direction
        via_glass += vis * g * cosw[:, k]; other += vis * ~g * cosw[:, k]
    dw = 4 * np.pi / len(dirs)
    return via_glass * dw / np.pi, other * dw / np.pi

def lab(a, t):
    im = Image.fromarray(a); d = ImageDraw.Draw(im); d.rectangle((0, 0, 7 * len(t) + 8, 14), fill=(0, 0, 0)); d.text((4, 2), t, fill=(255, 230, 0)); return np.asarray(im)

dirs = fib(160)
panels = []
# 1) where the cap is: eye view (frame grey, cap red, other housing dark), and the same with the cap removed
for yaw, pitch, tag in ((0, 0, 'eye, straight ahead'), (0, -27, 'eye, chin view')):
    pr = np.radians(pitch); look = np.array((0, -np.cos(pr), np.sin(pr)))
    bid, b, hit = persp(V, I, EYE, look, (0, 0, 1), W, H, FOV, keep=base)
    t = np.maximum(bid, 0)
    col = np.where(cap[t][..., None], [230, 40, 40], np.where((MID[t] == 0)[..., None], [150, 150, 150], [55, 70, 60]))
    img = np.where(hit[..., None], col, [20, 30, 60]).astype(np.uint8)
    panels.append(lab(img, f'{tag}: FRAME_MAIN grey, opening CAP red (169 tris, culled in game)'))
# side cut-away (x<0 half), cap red
Nn = 480; size = .36; d = np.array((1., 0, 0)); up = np.array((0, 0, 1.)); r = np.cross(d, up); u = np.cross(r, d)
keep = base & (V[I][:, :, 0].max(1) < 0.0) | (cap)
p = V[:, :3]; P2 = np.stack([(p @ r / size * .5 + .5) * Nn, (.5 - p @ u / size * .5) * (Nn * 9 / 16) / (9 / 16), -(p @ d)], -1)[I]
P2[..., 1] = P2[..., 1] - Nn * (1 - 9 / 16) / 2
P2[~keep] = np.nan
from rast import raster
bid, _, _ = raster(P2, Nn, int(Nn * 9 / 16)); t = np.maximum(bid, 0)
pal = {0: [150, 150, 150], 1: [200, 60, 200], 2: [60, 140, 60], 3: [220, 180, 150], 4: [70, 80, 160]}
col = np.array([pal.get(m, [90, 90, 90]) for m in range(11)])[MID[t]]
col = np.where(cap[t][..., None], [230, 40, 40], col)
img = np.where((bid >= 0)[..., None], col, [20, 30, 60]).astype(np.uint8)
e = EYE; ex = int((e @ r / size * .5 + .5) * Nn); ey = int((.5 - e @ u / size * .5) * Nn - Nn * (1 - 9 / 16) / 2)
img[ey - 3:ey + 4, ex - 3:ex + 4] = [255, 255, 0]
panels.append(lab(img, 'side cut-away (forward = left): cap red in front of the eye (yellow), glass not drawn'))

# 2) open-fraction maps per config, chin view
hit, mid, P, N, look = gbuffer(0, -27, base & ~cap)
sel = hit & np.isin(mid, (1, 2, 3, 4))
stats = []
for name, keep in configs.items():
    vg, vo = open_split(P[sel], N[sel], keep, dirs)
    img = np.zeros((H, W, 3)); img[sel, 0] = vg; img[sel, 2] = vo; img[sel, 1] = .25 * (vg + vo)
    img = (np.clip(img * 2.2, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8)
    img[~sel] = [25, 25, 25]
    m2 = mid[sel]
    s = {z: (float(vg[m2 == k].mean()), float(vo[m2 == k].mean())) for k, z in ((2, 'fabric'), (1, 'band'))}
    stats.append((name, s))
    panels.append(lab(img, f'{name}: open fraction  RED = via visor opening, BLUE = elsewhere (neck/bottom)'))
    print(name, {k: 'opening %.3f / elsewhere %.3f' % v for k, v in s.items()})
Image.fromarray(np.concatenate(panels, 0)).save(f'{OUT}/cap_visibility_check.png')
