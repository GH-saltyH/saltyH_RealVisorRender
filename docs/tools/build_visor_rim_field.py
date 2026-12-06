"""R1 rim field for the INT convex rim (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 90, 90a, 91).

Input : texture/GLASS/FX/int_outline.png (the existing INT rim mask: a closed band / ring in the INT mesh UV).
Output: texture/GLASS/FX/int_rim.dds (DX10 R16G16B16A16_FLOAT, same size) + docs/images/rim_review/int_rim_preview.png
  R, G = outward unit direction in UV (+u, +v of the texture; away from the visor centre, toward the frame / Zylon side)
  B    = s: 0 at the band's OUTER edge (the crease / step, frame side) .. 1 at its INNER edge (toward the visor centre)
  A    = R2c / R2d: signed distance to the band boundary in texels (> 0 inside the band) of the SMOOTHED contour (4x
         supersampled, sigma 1.5 texels); the shader turns it into a screen-space anti-aliased coverage 0.5 + sd / fwidth(sd)
Inner / outer: the non-band regions are split into connected components; those touching the texture border are OUTSIDE,
the enclosed ones are the visor centre (INSIDE). s = d_out / (d_out + d_in) from Euclidean distance transforms, smoothed;
the direction is -grad(s) (toward the crease), extended to the AA fringe by nearest-band lookup.
Usage: python docs/tools/build_visor_rim_field.py [root]
"""
import sys, os
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

root = sys.argv[1] if len(sys.argv) > 1 else '.'
src = os.path.join(root, 'texture/GLASS/FX/int_outline.png')
dst = os.path.join(root, 'texture/GLASS/FX/int_rim.dds')
prev = os.path.join(root, 'docs/images/rim_review/int_rim_preview.png')

cov = np.asarray(Image.open(src).convert('L')).astype(np.float32) / 255.0
H, W = cov.shape
# R2d (section 95): the 2048 x 512 outline is a pixel-stepped shape; distance fields of the binary mask kept the staircase and
# the near side of the visor showed it on the inner liner. The mask is supersampled F x, smoothed (sigma 1.5 texels) and
# re-thresholded -> a smooth contour; s, the signed distance and the regions are computed there and box-filtered back.
F = 4
hi = np.asarray(Image.fromarray((cov * 255).astype(np.uint8)).resize((W * F, H * F), Image.BILINEAR)).astype(np.float32) / 255.0
hi = ndi.gaussian_filter(hi, 1.5 * F)
band_h = hi > 0.5
# R2g (section 99, user: the hand-drawn outline wobbles on its long straight runs; corners are fine): each boundary contour
# (outer, inner) is smoothed ALONG ITSELF -- a long gaussian (STRAIGHT_SIGMA texels of arc) on the straight runs and the short
# one in the corners (curvature-weighted blend) -- and the band is re-rasterised between the two smoothed polygons.
STRAIGHT_SIGMA, CORNER_SIGMA = 48.0, 2.0
try:
    from skimage import measure
    from PIL import ImageDraw
    cs = sorted(measure.find_contours(hi, 0.5), key=len, reverse=True)[:2]
    if len(cs) == 2:
        polys = []
        for c in cs:
            c = c[:-1] if np.allclose(c[0], c[-1]) else c
            seg = np.hypot(*np.diff(np.vstack([c, c[:1]]), axis=0).T)
            t = np.concatenate([[0], np.cumsum(seg)])
            L = t[-1]
            n = int(L)                                   # 1 hi-res px spacing
            tt = np.linspace(0, L, n, endpoint=False)
            cc = np.vstack([c, c[:1]])
            ru = np.stack([np.interp(tt, t, cc[:, 0]), np.interp(tt, t, cc[:, 1])], -1)
            sm_s = ndi.gaussian_filter1d(ru, CORNER_SIGMA * F, axis=0, mode='wrap')
            sm_l = ndi.gaussian_filter1d(ru, STRAIGHT_SIGMA * F, axis=0, mode='wrap')
            # curvature of a mid smoothing
            sm_m = ndi.gaussian_filter1d(ru, 6.0 * F, axis=0, mode='wrap')
            d1 = np.gradient(sm_m, axis=0); d2 = np.gradient(d1, axis=0)
            kap = np.abs(d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]) / np.maximum(np.hypot(d1[:, 0], d1[:, 1]) ** 3, 1e-9)
            kap = ndi.gaussian_filter1d(kap, 8.0 * F, mode='wrap')
            # corners (radius below ~150 texels) keep the short smoothing; the mask is widened along the contour so the long
            # smoothing of the neighbouring straight run cannot pull the corner in
            rc = 1.0 / (150.0 * F)
            wc = np.clip((kap - 0.3 * rc) / (0.7 * rc), 0.0, 1.0)
            wc = np.clip(ndi.maximum_filter1d(wc, int(3 * STRAIGHT_SIGMA * F), mode='wrap'), 0.0, 1.0)
            wc = ndi.gaussian_filter1d(wc, STRAIGHT_SIGMA * F * 0.5, mode='wrap')[:, None]
            out = sm_l * (1 - wc) + sm_s * wc
            dev = np.hypot(*(out - ru).T) / F
            print('contour', len(ru), 'max shift %.2f texels, mean %.2f' % (dev.max(), dev.mean()))
            polys.append(out)
        img = Image.new('L', (W * F, H * F), 0)
        dr = ImageDraw.Draw(img)
        a0 = abs(np.sum(polys[0][:, 1] * np.roll(polys[0][:, 0], -1) - np.roll(polys[0][:, 1], -1) * polys[0][:, 0]))
        a1 = abs(np.sum(polys[1][:, 1] * np.roll(polys[1][:, 0], -1) - np.roll(polys[1][:, 1], -1) * polys[1][:, 0]))
        outer, inner = (polys[0], polys[1]) if a0 > a1 else (polys[1], polys[0])
        dr.polygon([(float(x), float(y)) for y, x in outer], fill=255)
        dr.polygon([(float(x), float(y)) for y, x in inner], fill=0)
        band_h = np.asarray(img) > 127
    else:
        print('straighten: expected 2 contours, got', len(cs), '-- kept the smoothed mask')
except ImportError:
    print('straighten: scikit-image missing -- kept the smoothed mask')
lab, n = ndi.label(~band_h)
border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
outside_h = np.isin(lab, list(border))
inside_h = (~band_h) & (~outside_h)
del lab
if not inside_h.any():
    raise SystemExit('no enclosed region: the outline is not a closed ring')
def down(a):
    return a.reshape(H, F, W, F).mean(axis=(1, 3)).astype(np.float32)
d_out = ndi.distance_transform_edt(~outside_h).astype(np.float32)
d_in = ndi.distance_transform_edt(~inside_h).astype(np.float32)
s_h = np.where(band_h, d_out / np.maximum(d_out + d_in, 1e-6), np.where(outside_h, 0.0, 1.0)).astype(np.float32)
del d_out, d_in
d_inb = ndi.distance_transform_edt(band_h).astype(np.float32)
sd_h = np.where(band_h, d_inb - 0.5, 0.0)
del d_inb
d_outb = ndi.distance_transform_edt(~band_h).astype(np.float32)
sd_h = np.where(band_h, sd_h, -(d_outb - 0.5)) / F          # low-res texels
del d_outb
s = down(s_h); sd = np.clip(down(sd_h), -16.0, 16.0)
band = sd > 0.0
outside = down(outside_h.astype(np.float32)) > 0.5
inside = down(inside_h.astype(np.float32)) > 0.5
del s_h, sd_h, hi
sm = ndi.gaussian_filter(s, 2.0)
gy, gx = np.gradient(sm)                       # d/dv (rows), d/du (cols)
dx, dy = -gx, -gy                              # outward = decreasing s
ln = np.hypot(dx, dy)
ok = band & (ln > 1e-6)
idx = ndi.distance_transform_edt(~ok, return_distances=False, return_indices=True)
dx = dx[idx[0], idx[1]]; dy = dy[idx[0], idx[1]]; ln = np.maximum(np.hypot(dx, dy), 1e-6)
dx /= ln; dy /= ln
s_f = np.where(band, s, s[idx[0], idx[1]])     # s continues into the fringe from the nearest band texel
rgba = np.stack([dx, dy, s_f, sd], -1).astype(np.float16)
cov = np.clip(sd + 0.5, 0.0, 1.0)              # preview coverage

hdr = bytearray(148)
hdr[0:4] = b'DDS '
import struct
struct.pack_into('<7I', hdr, 4, 124, 0x1 | 0x2 | 0x4 | 0x8 | 0x1000, H, W, W * 8, 0, 1)
struct.pack_into('<I', hdr, 76, 32)                       # pixel format size
struct.pack_into('<I', hdr, 80, 0x4)                      # DDPF_FOURCC
hdr[84:88] = b'DX10'
struct.pack_into('<I', hdr, 108, 0x1000)                  # caps: texture
struct.pack_into('<5I', hdr, 128, 10, 3, 0, 1, 0)         # R16G16B16A16_FLOAT, TEXTURE2D, misc, array 1, alpha mode
with open(dst, 'wb') as f:
    f.write(hdr); f.write(rgba.tobytes())

# preview: red = crease (s 0) .. blue = inner edge (s 1), white arrows = outward direction
p = np.zeros((H, W, 3), np.float32)
p[..., 0] = (1 - s_f) * cov; p[..., 2] = s_f * cov; p[..., 1] = 0.15 * cov
img = Image.fromarray((p * 255).astype(np.uint8))
from PIL import ImageDraw
d = ImageDraw.Draw(img)
ys, xs = np.nonzero(band & (np.abs(s - 0.5) < 0.05))
for k in range(0, len(xs), max(len(xs) // 60, 1)):
    x, y = xs[k], ys[k]
    d.line([(x, y), (x + 24 * dx[y, x], y + 24 * dy[y, x])], fill=(255, 255, 255), width=3)
os.makedirs(os.path.dirname(prev), exist_ok=True)
img.resize((W // 2, H // 2)).save(prev)
yc, xc = np.nonzero(inside)
print('visor centre uv (RAIN_VISOR_LAYER_RIM_CENTRE_UV) = %.4f, %.4f' % ((xc.mean() + 0.5) / W, (yc.mean() + 0.5) / H))
print('band texels', int(band.sum()), 'inside', int(inside.sum()), 'outside', int(outside.sum()), '->', dst)
