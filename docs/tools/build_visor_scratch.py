"""build_visor_scratch.py -- S-2 scratch / dust bake for GLASS_COAT_FX (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 103-104).

Input : one grey scratch + dust pattern in the COAT UV (photo based; 8 or 16 bit; the photo's highlights are baked in).
Output: coat_scratch_rgba16.png  R = flattened strength (0..1)
                                 G, B = 0.5 + 0.5 (cos 2theta, sin 2theta) x lineness (dust = 0 vector -> isotropic)
                                 A = appearance threshold (the wear level W at which the unit appears; 1 = background)
        previews: labels (one colour per scratch, dust grey), W steps, flatten before / after.

Why per-unit (section 104): the photo's brightness varies ALONG a scratch (the photo light's scattering cone), so a
pixel-wise threshold would make a scratch appear piece by piece; one threshold per scratch unit, and the strength is
flattened inside the unit (the shader recomputes the cone for the game light).

Pipeline:
  1. background removal (median at 1/4 res) -> no floor, no patch seams
  2. dust pre-pass: compact bright blobs (Gaussian 1 px, hysteresis, elongation < DUST_ELONG) -> dust units; erased from
     the line image so they cannot seed star-shaped line responses
  3. oriented line filter bank (16 x LINE_LEN px): averaging ALONG the line lifts faint long scratches by sqrt(LEN) and
     bridges highlight drop-outs; theta (parabolic refinement), lineness = (max - mean) / max
  4. ridge = non-maximum suppression across the line + both-sides drop (rejects patch seams); hysteresis on the ridge -> 1-px scratch skeletons
  5. orientation-aware labelling of the skeleton (8-neighbours join when |d theta| < ANG) -> crossings stay separate
  6. gap linking: collinear endpoint pairs closer than GAP px (lateral offset <= 3 px) -> one unit
  7. units grow back to the scratch's width (<= 2.5 px from the skeleton, + a 1-px anti-aliased fringe)
  8. flatten: R = rep x (d / rep)^GAMMA, rep = 80th percentile of the unit
  9. appearance: one threshold per unit, rank-uniform (count grows linearly with W), optional centre / bottom bias
"""
import argparse, os
import cv2
import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree
from skimage.filters import apply_hysteresis_threshold

ap = argparse.ArgumentParser()
ap.add_argument('src'); ap.add_argument('out')
ap.add_argument('--low', type=float, default=3.0)        # ridge hysteresis low (x bank noise sigma)
ap.add_argument('--high', type=float, default=6.0)       # ridge hysteresis high
ap.add_argument('--dust-low', type=float, default=4.0)   # dust hysteresis (x blob noise sigma)
ap.add_argument('--dust-high', type=float, default=9.0)
ap.add_argument('--dust-elong', type=float, default=2.5)
ap.add_argument('--dust-max', type=int, default=600)          # largest dust / debris blob (px)
ap.add_argument('--line-len', type=int, default=31)      # line filter length (px, odd)
ap.add_argument('--coh', type=float, default=0.5)        # ridge only where lineness >= this
ap.add_argument('--ang', type=float, default=15.0)       # skeleton neighbour join angle (deg)
ap.add_argument('--gap', type=float, default=20.0)       # gap link distance (px)
ap.add_argument('--link-ang', type=float, default=10.0)
ap.add_argument('--min-len', type=int, default=10)       # shorter skeletons are dropped (noise)
ap.add_argument('--gamma', type=float, default=0.3)
ap.add_argument('--bias-centre', type=float, default=0.0)   # 0..1: the centre appears earlier
ap.add_argument('--bias-bottom', type=float, default=0.0)   # 0..1: the bottom (v high) appears earlier
ap.add_argument('--seed', type=int, default=7)
ap.add_argument('--no-seam', action='store_true')        # skip the patch-seam unit test (dense authored textures)
ap.add_argument('--keep-color', action='store_true')   # section 110: R = the drawn value as is; every lit pixel belongs to a unit
ap.add_argument('--floor', type=float, default=0.0)     # keep-color: values below FLOOR (x max) are removed, the rest rescaled
ap.add_argument('--speck-k', type=float, default=3.0)  # keep-color: specks = residual above this x noise (own unit each)
ap.add_argument('--noise-min', type=float, default=0.004)   # noise floor (0..1) for clean sources
a = ap.parse_args()
os.makedirs(a.out, exist_ok=True)

def mad(x): return 1.4826 * np.median(np.abs(x - np.median(x)))

img = np.asarray(Image.open(a.src)).astype(np.float32)
if img.ndim == 3: img = img[..., :3].mean(2)
img /= 65535.0 if img.max() > 255 else 255.0
H, W = img.shape
region = ndimage.binary_erosion(ndimage.binary_closing(img > 0, iterations=8), iterations=3)
clean = region.mean() < 0.2
if clean:   # a clean source (black background, section 105): the whole sheet is the region, no patch seams
    region = np.ones_like(region)

# 1. background
bg = ndimage.zoom(ndimage.median_filter(img[::4, ::4], size=17), 4, order=1)[:H, :W]
res = (img - bg) * region
noise = max(mad(res[region]), a.noise_min)   # clean sources have MAD 0 -> floor
d = np.clip(res, 0, None)

def comp_stats(lab, n, ys, xs):
    cnt = np.bincount(lab, minlength=n).astype(np.float64); cnt1 = np.maximum(cnt, 1)
    mx = np.bincount(lab, xs, n) / cnt1; my = np.bincount(lab, ys, n) / cnt1
    dx, dy = xs - mx[lab], ys - my[lab]
    sxx = np.bincount(lab, dx * dx, n) / cnt1; syy = np.bincount(lab, dy * dy, n) / cnt1; sxy = np.bincount(lab, dx * dy, n) / cnt1
    t2 = np.sqrt((sxx - syy) ** 2 + 4 * sxy ** 2)
    l1 = 0.5 * (sxx + syy + t2); l2 = np.maximum(0.5 * (sxx + syy - t2), 0)
    return cnt, mx, my, np.sqrt(l1) / np.maximum(np.sqrt(l2), 0.5), 0.5 * np.arctan2(2 * sxy, sxx - syy)

# 2. dust pre-pass
blob = ndimage.gaussian_filter(res, 1.0); sigB = max(mad(blob[region]), 0.5 * noise)
cand = apply_hysteresis_threshold(blob, a.dust_low * sigB, a.dust_high * sigB) & region
clab, nc = ndimage.label(cand, structure=np.ones((3, 3)))
cy, cx = np.nonzero(clab); cl = clab[cy, cx] - 1
ccnt, _, _, celong, _ = comp_stats(cl, nc, cy, cx)
isDust = (celong < a.dust_elong) & (ccnt <= a.dust_max)
dustM = np.zeros((H, W), bool); dustM[cy, cx] = isDust[cl]
resL = np.where(ndimage.binary_dilation(dustM, iterations=2), 0.0, res).astype(np.float32)

# 3. oriented line bank
K, LK = 16, a.line_len | 1
c0 = LK // 2
Rs = np.empty((K, H, W), np.float32)
for k in range(K):
    t = np.pi * k / K
    ker = np.zeros((LK, LK), np.float32)
    dx, dy = np.cos(t) * c0, np.sin(t) * c0
    cv2.line(ker, (int(round((c0 - dx) * 16)), int(round((c0 - dy) * 16))), (int(round((c0 + dx) * 16)), int(round((c0 + dy) * 16))),
             1.0, 1, cv2.LINE_AA, 4)
    Rs[k] = cv2.filter2D(resL, -1, ker / ker.sum(), borderType=cv2.BORDER_REFLECT)
kb = np.argmax(Rs, 0)
Rmax = np.take_along_axis(Rs, kb[None], 0)[0]; Rmean = Rs.mean(0)
Rm1 = np.take_along_axis(Rs, ((kb - 1) % K)[None], 0)[0]; Rp1 = np.take_along_axis(Rs, ((kb + 1) % K)[None], 0)[0]
den = Rm1 - 2 * Rmax + Rp1
off = np.clip(np.where(den < -1e-9, 0.5 * (Rm1 - Rp1) / np.where(den < -1e-9, den, -1.0), 0.0), -0.5, 0.5)
theta = np.mod(np.pi * (kb + off) / K, np.pi).astype(np.float32)
lineness = np.clip((Rmax - Rmean) / np.maximum(Rmax, 1e-6), 0, 1) * (Rmax > 0)
sigR = max(mad(Rs[0][region]), noise / np.sqrt(LK / 2)); del Rs, Rm1, Rp1, den, off

# 4. ridge (non-maximum suppression across the line) + hysteresis
gy_, gx_ = np.mgrid[0:H, 0:W].astype(np.float32)
nx, ny = -np.sin(theta), np.cos(theta)
pa = cv2.remap(Rmax, gx_ + nx, gy_ + ny, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)
pb = cv2.remap(Rmax, gx_ - nx, gy_ - ny, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)
# a ridge drops on BOTH sides (3 px across); a patch seam / step edge stays high on one side -> rejected
sa = cv2.remap(Rmax, gx_ + 3 * nx, gy_ + 3 * ny, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)
sb = cv2.remap(Rmax, gx_ - 3 * nx, gy_ - 3 * ny, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)
sym = (Rmax - np.maximum(sa, sb)) > 0.4 * (Rmax - np.minimum(sa, sb))
ridge = np.where((Rmax >= pa) & (Rmax >= pb) & sym & (lineness >= a.coh) & region & ~dustM, Rmax, 0.0)
skel = apply_hysteresis_threshold(ridge, a.low * sigR, a.high * sigR)
del gy_, gx_, pa, pb, sa, sb

# 5. orientation-aware labelling of the skeleton
ys, xs = np.nonzero(skel); n = len(ys)
idx = -np.ones((H, W), np.int64); idx[ys, xs] = np.arange(n)
th = theta[ys, xs]; cosA = np.cos(np.radians(a.ang) * 2)
rr, cc = [], []
for dy, dx in ((0, 1), (1, 0), (1, 1), (1, -1)):
    y2, x2 = ys + dy, xs + dx
    ok = (y2 < H) & (x2 >= 0) & (x2 < W)
    j = np.full(n, -1); j[ok] = idx[y2[ok], x2[ok]]
    i0 = np.nonzero(j >= 0)[0]; j0 = j[i0]
    keep = np.cos(2 * (th[i0] - th[j0])) >= cosA
    rr.append(i0[keep]); cc.append(j0[keep])
r = np.concatenate(rr); c = np.concatenate(cc)
nl, lab = connected_components(coo_matrix((np.ones(len(r)), (r, c)), shape=(n, n)), directed=False)

# 6. gap linking
cnt, mx, my, elong, ang = comp_stats(lab, nl, ys, xs)
ux, uy = np.cos(ang), np.sin(ang)
proj = (xs - mx[lab]) * ux[lab] + (ys - my[lab]) * uy[lab]
pmin = np.full(nl, np.inf); pmax = np.full(nl, -np.inf)
np.minimum.at(pmin, lab, proj); np.maximum.at(pmax, lab, proj)
L = np.nonzero(cnt >= 4)[0]
E = np.concatenate([np.stack([mx[L] + ux[L] * pmin[L], my[L] + uy[L] * pmin[L]], 1),
                    np.stack([mx[L] + ux[L] * pmax[L], my[L] + uy[L] * pmax[L]], 1)])
EL = np.concatenate([L, L])
cosL = np.cos(np.radians(a.link_ang))
lr, lc = [], []
for p, q in cKDTree(E).query_pairs(a.gap, output_type='ndarray'):
    A_, B_ = EL[p], EL[q]
    if A_ == B_ or abs(np.cos(ang[A_] - ang[B_])) < cosL: continue
    v = E[q] - E[p]
    if abs(v[0] * uy[A_] - v[1] * ux[A_]) > 3.0: continue       # lateral offset
    lr.append(A_); lc.append(B_)
nlinks = len(lr)
if lr:
    nl, remap = connected_components(coo_matrix((np.ones(len(lr)), (lr, lc)), shape=(nl, nl)), directed=False)
    lab = remap[lab]
cnt = np.bincount(lab, minlength=nl)
keepL = cnt >= a.min_len
# unit-level step test (patch seams): one side consistently brighter along the whole unit -> not a scratch
sm8 = ndimage.uniform_filter(res, 5)
o = 6.0
s1 = ndimage.map_coordinates(sm8, [ys + o * ny[ys, xs], xs + o * nx[ys, xs]], order=1, mode='nearest')
s2 = ndimage.map_coordinates(sm8, [ys - o * ny[ys, xs], xs - o * nx[ys, xs]], order=1, mode='nearest')
okl = lab >= 0
asym = np.bincount(lab[okl], (s1 - s2)[okl], nl) / np.maximum(np.bincount(lab[okl], minlength=nl), 1)
contr = np.bincount(lab[okl], (d[ys, xs] - 0.5 * (s1 + s2))[okl], nl) / np.maximum(np.bincount(lab[okl], minlength=nl), 1)
seamU = (np.abs(asym) > 0.6 * np.maximum(contr, 1e-6)) & (not clean) & (not a.no_seam)
keepL &= ~seamU
newid = -np.ones(nl, np.int64); newid[keepL] = np.arange(keepL.sum())
lab = newid[lab]; okp = lab >= 0
nLine = int(keepL.sum())

# 7. seeds (skeleton + dust) -> grow to the scratch width
seed = -np.ones((H, W), np.int64)
seed[ys[okp], xs[okp]] = lab[okp]
dlab, nD = ndimage.label(dustM, structure=np.ones((3, 3)))
seed[dlab > 0] = nLine + dlab[dlab > 0] - 1
nU = nLine + nD
dist, (iy, ix) = ndimage.distance_transform_edt(seed < 0, return_indices=True)
near = seed[iy, ix]
isLineU = np.zeros(nU, bool); isLineU[:nLine] = True
core = (seed >= 0) | ((dist <= 2.5) & isLineU[near] & (d > 2.5 * noise))
fringe = ~core & (dist <= 3.5) & region & (d > 0.5 * noise)
U = np.where(core | fringe, near, -1)

# 8. flatten
py, px = np.nonzero(core); pl = U[py, px]; dv = d[py, px]
order = np.lexsort((dv, pl)); starts = np.searchsorted(pl[order], np.arange(nU)); ends = np.append(starts[1:], len(order))
rep = np.array([dv[order[s + int(0.8 * max(e - s - 1, 0))]] if e > s else 0.0 for s, e in zip(starts, ends)])
R = np.zeros((H, W), np.float32)
R[py, px] = rep[pl] * (dv / np.maximum(rep[pl], 1e-6)) ** a.gamma
fy, fx = np.nonzero(fringe); fl = U[fy, fx]
R[fy, fx] = np.minimum(d[fy, fx], rep[fl]) * 0.6
norm = np.percentile(R[R > 0], 99.9); R = np.clip(R / norm, 0, 1)

# keep-color (section 110): the author's texture already holds the detail -> R is the drawn value as is (no background
# removal, no flattening). Units: scratches (skeleton) + dust as above, then every remaining speck (residual above
# SPECK_K x noise, 8-connected) is its own unit; all other lit pixels join the nearest unit (they appear with it).
if a.keep_color:
    spec = (res > a.speck_k * noise) & region & (U < 0)
    slab, nS = ndimage.label(spec, structure=np.ones((3, 3)))
    seedAll = U.copy(); seedAll[slab > 0] = nU + slab[slab > 0] - 1
    nU = nU + nS
    isLineU = np.concatenate([isLineU, np.zeros(nS, bool)])
    lit = img > 0
    _, (jy, jx) = ndimage.distance_transform_edt(seedAll < 0, return_indices=True)
    U = np.where(lit, seedAll[jy, jx], -1)
    R = np.clip(img / max(img.max(), 1e-6), 0, 1)
    R = np.clip((R - a.floor) / max(1.0 - a.floor, 1e-6), 0, 1).astype(np.float32)   # section 111: cut the faint grain
    core = U >= 0
    print(f'keep-color: specks {nS}, lit px {int(lit.sum())}')

# 9. appearance threshold per unit
uy_, ux_ = np.nonzero(U >= 0); ul = U[uy_, ux_]
ucnt = np.maximum(np.bincount(ul, minlength=nU), 1)
umx = np.bincount(ul, ux_, nU) / ucnt; umy = np.bincount(ul, uy_, nU) / ucnt
key = np.random.default_rng(a.seed).random(nU)
key -= a.bias_centre * (1.0 - np.clip(np.hypot((umx / W - 0.5) * 2, (umy / H - 0.5) * 2), 0, 1)) * 0.5
key -= a.bias_bottom * np.clip(umy / H, 0, 1) * 0.5
Au = (np.argsort(np.argsort(key)) + 1.0) / nU
Aimg = np.ones((H, W), np.float32); Aimg[uy_, ux_] = Au[ul]

# direction: from the nearest skeleton pixel (lines), 0 vector for dust
thN = theta[iy, ix]; cN = lineness[iy, ix]
cvec = np.where((U >= 0) & isLineU[np.maximum(U, 0)], cN, 0.0)
G = 0.5 + 0.5 * np.cos(2 * thN) * cvec; B = 0.5 + 0.5 * np.sin(2 * thN) * cvec
out = np.stack([R, G, B, Aimg], -1)
cv2.imwrite(os.path.join(a.out, 'coat_scratch_rgba16.png'), (out[..., [2, 1, 0, 3]] * 65535 + 0.5).astype(np.uint16))

# previews
def save8(x, name): Image.fromarray(np.clip(x * 255 + 0.5, 0, 255).astype(np.uint8)).save(os.path.join(a.out, name))
pal = np.random.default_rng(3).random((nU, 3)) * 0.8 + 0.2; pal[nLine:] = 0.35
pv = np.zeros((H, W, 3)); pv[uy_, ux_] = pal[ul] * np.where(core[uy_, ux_], 1.0, 0.5)[:, None]
save8(pv, 'preview_labels.png')
for w in (0.25, 0.5, 0.75, 1.0):
    save8(np.clip(R * (Aimg <= w), 0, 1) ** 0.6, 'preview_W%03d.png' % int(w * 100))
save8(np.concatenate([np.clip(d / norm, 0, 1) ** 0.6, R ** 0.6], 0), 'preview_flatten_before_after.png')
print(f'seam units rejected {int(seamU.sum())}; noise {noise*65535:.0f}/65535  units {nU}: scratches {nLine}, dust {nD}; gap links {nlinks}; '
      f'covered px {int((U >= 0).sum())} ({(U >= 0).sum() / region.sum() * 100:.1f} % of the visor)')
