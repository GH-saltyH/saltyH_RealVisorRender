"""Section 264: clean surface textures for the native exterior visor meshes (*_MRR: external cameras + car mirrors).

Input : the visor KN5 (default visors/visor_lando_2025Champion_maxquality_diet_face.kn5)
Output: texture/GLASS/MRR/
  coat_diffuse_clean.png   GLASS_COAT_MRR txDiffuse: the blotchy centre colour -> one flat colour (alpha untouched)
  coat_normal_clean.png    GLASS_COAT_MRR txNormal : edge patterns kept, centre noise -> flat, a film lip bevel on the
                           outline (the film's thickness catches reflections / sun along its top and bottom edges)
  coat_detail_clean.png    GLASS_COAT_MRR txDetail : centre noise -> its median (edges kept, same weight as the normal)
  sticker_film_mask.png    GLASS_STICKER_MRR film coverage (266b: diffuse alpha / its 95th percentile)
  coat_film_mask.png       GLASS_COAT_MRR film (266c/h): R = sheet outline minus cut marks (266i), G = engraved print, B = shown (edge zones)
  coat_adhesion.png        COAT centre adhesion (266h; from src/coat_adhesion_src.png, user-baked in COAT_MRR UV)
  coat_film_normal.png     COAT film normal map (266h; from src/coat_normal_src.png)
  coat_diffuse_film.png    GLASS_COAT_MRR txDiffuse with alpha 0 (the film shader draws the sheet)
  sticker_diffuse_clear.png GLASS_STICKER_MRR txDiffuse with alpha 0 (the film shader draws the tabs instead)
  ext_diffuse_clear.png    GLASS_EXT_MRR txDiffuse : the band untouched, the glass alpha (0.7 black = dark smoke) -> 0;
                           the exterior tint pass (visorTintExterior.hlsl) draws the glass tone + reflection instead
  orig/<KN5 name>          the replaced originals, byte for byte (runtime A/B restore without reloading the KN5)
  mrr_clean.json           the measured constants (INT flat colours, the keep zone)
GLASS_INT_MRR needs no file: its txNormal is the riser only (kept); txDiffuse (flat rgb, grunge alpha) and txDetail
(grunge + a painted riser line) become solid colours at their medians (rgbm in Lua).

Keep zone: the COAT edge patterns begin at the INT riser's left / right ends. The riser ends are found in the INT
normal map (u ~0.23-0.245 / 0.749-0.764), moved to world space through the INT mesh and back to COAT UV through the
nearest COAT vertices (u ~0.245-0.258 / 0.741-0.754); the pattern fades out by ~u 0.29 / 0.71 (measured).
"""
import sys, os, json
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

sys.path.insert(0, str(Path(__file__).parent))
from kn5_assets import KN5

ROOT = Path(__file__).resolve().parents[2]
# 275: the TEXTURE source stays the full-resolution original (the release KN5 has these slots slimmed); mrr_clean.json
# names the KN5 the app loads (realvisor.lua MODEL_PATH), which is what mrrCleanUpdate matches
KN5_PATH = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / 'visors/visor_lando_2025Champion_maxquality_diet_face.kn5'
RUNTIME_KN5 = 'visor_release_include_face&valaklava.kn5'
OUT = ROOT / 'texture/GLASS/MRR'


def img(k, name):
    from io import BytesIO
    return np.asarray(Image.open(BytesIO(k.textures[name])).convert('RGBA')).astype(np.float64)


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def riser_ends(k):
    """INT riser u ends -> COAT u (inner and outer, left and right)."""
    mi = k.material('GLASS_INT_MRR')['slots']['txNormal']
    n = img(k, mi)
    H, W = n.shape[:2]
    dev = np.hypot(n[..., 0] - 128, n[..., 1] - 128) * (n[..., 3] > 128)
    mid = (dev[int(H * .45):int(H * .55)] > 25).any(0)
    cols = np.where(mid[int(W * .15):int(W * .85)])[0] + int(W * .15)
    ui = [cols.min() / W, cols[cols < W // 2].max() / W, cols[cols > W // 2].min() / W, cols.max() / W]
    vi = k.meshes['GLASS_INT_MRR']['vertices']; vc = k.meshes['GLASS_COAT_MRR']['vertices']
    vmid = (vi[:, 7].min() + vi[:, 7].max()) / 2
    m = np.abs(vi[:, 7] - vmid) < .15
    uc = []
    for u in ui:
        p = vi[m][np.argsort(np.abs(vi[m, 6] - u))[:8], :3].mean(0)
        uc.append(float(vc[np.argsort(np.linalg.norm(vc[:, :3] - p, axis=1))[:6], 6].mean()))
    return ui, sorted(uc)


def keep_weight(W, H, uc, fade):
    """1 = keep the original (edge pattern), 0 = flatten. Left keep ends fade past the riser end."""
    u = (np.arange(W) + .5) / W
    lo, hi = uc[1], uc[2]   # riser inner ends (COAT u)
    w = 1 - smooth(lo, lo + fade, u) * (1 - smooth(hi - fade, hi, u))
    return np.broadcast_to(w[None, :], (H, W))


def raster_positions(v, idx, W, H):
    """Object-space position per texel of a mesh's UV layout (v wraps: row = frac(v) * H)."""
    pos = np.zeros((H, W, 3)); ok = np.zeros((H, W), bool)
    uv = np.stack([v[:, 6] * W, (v[:, 7] - np.floor(v[:, 7].min())) % 1.0 * H], 1)
    for tri in idx:
        p = uv[tri]
        x0, y0 = np.floor(p.min(0)).astype(int); x1, y1 = np.ceil(p.max(0)).astype(int)
        x0, y0 = max(x0, 0), max(y0, 0); x1, y1 = min(x1, W - 1), min(y1, H - 1)
        if x1 < x0 or y1 < y0: continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + .5, np.arange(y0, y1 + 1) + .5)
        a, b, c = p
        den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(den) < 1e-12: continue
        w0 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / den
        w1 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / den
        w2 = 1 - w0 - w1
        m = (w0 >= -1e-3) & (w1 >= -1e-3) & (w2 >= -1e-3)
        if not m.any(): continue
        q = w0[m, None] * v[tri[0], :3] + w1[m, None] * v[tri[1], :3] + w2[m, None] * v[tri[2], :3]
        yy = (ys[m] - .5).astype(int); xx = (xs[m] - .5).astype(int)
        pos[yy, xx] = q; ok[yy, xx] = True
    return pos, ok


def int_band_mask(k, ext_diffuse, W=2048, H=512, grow_mm=1.0):
    from scipy.spatial import cKDTree
    iv, ii = k.mesh('GLASS_INT_MRR'); ev, ei = k.mesh('GLASS_EXT_MRR')
    pos, ok = raster_positions(iv, ii, W, H)
    # dense EXT surface samples (barycentric grid per triangle) with their uv
    g = [(a / 3, b / 3) for a in range(4) for b in range(4 - a)]
    S = []
    for a, b in g:
        w = np.array([a, b, 1 - a - b])
        S.append(w[0] * ev[ei[:, 0]] + w[1] * ev[ei[:, 1]] + w[2] * ev[ei[:, 2]])
    S = np.concatenate(S)
    tree = cKDTree(S[:, :3])
    d, j = tree.query(pos[ok], k=4)
    w = 1 / np.maximum(d, 1e-6); w /= w.sum(1, keepdims=True)
    uv = (S[j, 6:8] * w[..., None]).sum(1)
    e = img(k, ext_diffuse); EH, EW = e.shape[:2]
    a = e[..., 3] / 255
    ga = np.argmax(np.bincount(e[..., 3].astype(int).ravel(), minlength=256)[16:255]) + 16   # glass plateau
    bandA = np.clip((a * 255 - ga) / (255 - ga), 0, 1)       # 1 on the band, 0 on the glass
    x = np.clip((uv[:, 0] * EW).astype(int), 0, EW - 1)
    y = np.clip(((uv[:, 1] % 1.0) * EH).astype(int), 0, EH - 1)
    band = np.zeros((H, W)); band[ok] = bandA[y, x]
    # grow by ~1 mm (viewing parallax over the ~2 mm gap at grazing angles), soft edge
    texel_mm = 280.0 / W
    r = max(1, int(round(grow_mm / texel_mm)))
    band = ndi.grey_dilation(band, size=(2 * r + 1, 2 * r + 1))
    band = ndi.gaussian_filter(band, .8)
    # pad outside the islands so bilinear / mips never pull 0 into the edge
    filled = ndi.grey_dilation(band * ok, size=(5, 5))
    return np.clip(np.where(ok, band, filled), 0, 1)


def main():
    k = KN5(KN5_PATH)
    OUT.mkdir(parents=True, exist_ok=True); (OUT / 'orig').mkdir(exist_ok=True)
    coat = k.material('GLASS_COAT_MRR')['slots']; ext = k.material('GLASS_EXT_MRR')['slots']
    intm = k.material('GLASS_INT_MRR')['slots']
    stk = k.material('GLASS_STICKER_MRR')['slots']
    for name in {coat['txDiffuse'], coat['txNormal'], coat['txDetail'], ext['txDiffuse'], intm['txDiffuse'], intm['txDetail'], intm['txMaps'],
                 stk['txDiffuse']}:
        (OUT / 'orig' / name).write_bytes(k.textures[name])
    ui, uc = riser_ends(k)
    FADE = .045   # measured: the pattern is gone ~0.04 inside the riser end (u .29 / .71)
    meta = {'kn5': RUNTIME_KN5, 'int_riser_u': ui, 'coat_riser_u': uc, 'fade_u': FADE}

    # COAT diffuse: centre colour flat, alpha (the coating's transparency gradient) untouched
    d = img(k, coat['txDiffuse']); H, W = d.shape[:2]
    w = keep_weight(W, H, [0, uc[0], uc[3], 1], .012)   # the colour step sits at the riser's outer end: short blend
    inner = (w < .01) & (d[..., 3] > 0)
    flat = np.median(d[inner][:, :3], 0)
    d[..., :3] = d[..., :3] * w[..., None] + flat * (1 - w[..., None])
    # the centre alpha (~0.045) carries the same blotches at +-1/255..9/255: smoothed (mask-normalised blur), gradient kept
    m = (d[..., 3] > 0).astype(np.float64)
    blur = ndi.gaussian_filter(d[..., 3] * m, 8) / np.maximum(ndi.gaussian_filter(m, 8), 1e-3)
    d[..., 3] = np.where(m > 0, d[..., 3] * w + blur * (1 - w), 0)
    Image.fromarray(np.clip(d + .5, 0, 255).astype(np.uint8)).save(OUT / 'coat_diffuse_clean.png', optimize=True)
    meta['coat_flat_rgb'] = flat.tolist()

    # COAT normal: centre flat + film lip bevel on the outline
    n = img(k, coat['txNormal']); H, W = n.shape[:2]
    w = keep_weight(W, H, uc, FADE)
    x = (n[..., 0] - 128) / 127; y = (n[..., 1] - 128) / 127
    x *= w; y *= w
    inside = n[..., 3] > 128
    dist = ndi.distance_transform_edt(inside)
    B = 10.0 * W / 2048          # ~1.4 mm at this UV scale
    gy, gx = np.gradient(ndi.gaussian_filter(dist, 1.5))
    g = np.hypot(gx, gy) + 1e-6
    lip = .45 * np.clip(1 - dist / B, 0, 1) ** 1.5 * inside
    x += -gx / g * lip; y += -gy / g * lip     # outward tilt (convention of the INT riser map: +R = +col, +G = +row)
    z = np.sqrt(np.clip(1 - x * x - y * y, .05, 1))
    s = np.sqrt(x * x + y * y + z * z)
    out = np.stack([128 + 127 * x / s, 128 + 127 * y / s, 128 + 127 * z / s, n[..., 3]], -1)
    Image.fromarray(np.clip(out + .5, 0, 255).astype(np.uint8)).save(OUT / 'coat_normal_clean.png', optimize=True)

    # COAT detail (4096 x 1024): centre -> median, edges kept
    t = img(k, coat['txDetail']); H, W = t.shape[:2]
    w = keep_weight(W, H, uc, FADE)
    med = np.median(t[(w < .01) & (t[..., 3] > 128)][:, :3], 0)
    t[..., :3] = t[..., :3] * w[..., None] + med * (1 - w[..., None])
    Image.fromarray(np.clip(t + .5, 0, 255).astype(np.uint8)).save(OUT / 'coat_detail_clean.png', optimize=True)
    meta['coat_detail_median'] = med.tolist()

    # EXT diffuse: glass alpha -> 0, band (alpha 1) and its anti-aliased edge kept, remapped linearly
    e = img(k, ext['txDiffuse'])
    a = e[..., 3]
    hist = np.bincount(a.astype(int).ravel(), minlength=256); hist[255] = 0; hist[:16] = 0
    ga = float(np.argmax(hist))                # the glass alpha plateau (~180)
    a2 = np.where(a >= ga, (a - ga) / max(255 - ga, 1) * 255, 0)
    # only the visible glass under the band: not the mount ears (u < .14 / > .88), the lower-right mount tab, the strip
    # above the band (under the brow rubber) or the small separate islands (washers)
    H, W = a.shape
    u = (np.arange(W) + .5) / W; v = (np.arange(H) + .5) / H
    wx = smooth(.12, .16, u) * (1 - smooth(.86, .90, u))
    band = a > 250
    bottom = np.array([np.where(band[:, i])[0].max() if band[:, i].any() else -1 for i in range(W)])
    top = np.array([np.where(band[:, i])[0].min() if band[:, i].any() else H for i in range(W)])
    # columns without band (near the ends): extend the nearest band column
    have = bottom >= 0
    idx = np.arange(W)
    bottom = np.interp(idx, idx[have], bottom[have]); top = np.interp(idx, idx[have], top[have])
    rows = np.arange(H)[:, None]
    below = rows >= top[None, :]               # the band and everything under it (the band maps to itself)
    tab = smooth(.75, .79, u)[None, :] * smooth(.76, .80, v)[:, None]
    main = ndi.label(a > 16)[0]; main = ndi.binary_dilation(main == np.bincount(main[main > 0]).argmax(), iterations=3)
    clear = np.clip(wx[None, :] * below * (1 - tab) * main, 0, 1)
    a2 = a * (1 - clear) + a2 * clear
    e[..., 3] = a2
    Image.fromarray(np.clip(e + .5, 0, 255).astype(np.uint8)).save(OUT / 'ext_diffuse_clear.png', optimize=True)
    meta['ext_glass_alpha'] = ga

    # INT: solid colours (medians over the glass)
    di = img(k, intm['txDiffuse']); de = img(k, intm['txDetail'])
    meta['int_diffuse_rgba'] = np.median(di[di[..., 3] > 16], 0).tolist()
    meta['int_detail_rgba'] = np.median(de[de[..., 3] > 128], 0).tolist()

    # 264a: INT under the band. INT sits ~2 mm behind EXT and is drawn after it, so its alpha-blended dark diffuse and
    # its specular / reflection painted over the opaque band (lost its matte print). Band coverage moved to INT UV:
    # INT texels rasterised to object space -> nearest EXT surface sample -> EXT uv -> the EXT diffuse alpha (band = 1).
    band = int_band_mask(k, ext['txDiffuse'])
    Image.fromarray((band * 255 + .5).astype(np.uint8)).save(OUT / 'int_band_mask.png', optimize=True)
    rgba = np.array(meta['int_diffuse_rgba'])
    out = np.zeros(band.shape + (4,)); out[..., :3] = rgba[:3]; out[..., 3] = rgba[3] * (1 - band)
    Image.fromarray(np.clip(out + .5, 0, 255).astype(np.uint8)).save(OUT / 'int_diffuse_band.png', optimize=True)
    mp = img(k, intm['txMaps']).reshape(-1, 4)[0]   # solid 4x4 (spec, gloss, reflection)
    out = np.zeros(band.shape + (4,)); out[...] = mp
    out[..., 0] *= 1 - band; out[..., 2] *= 1 - band   # no specular / reflection under the band
    Image.fromarray(np.clip(out + .5, 0, 255).astype(np.uint8)).save(OUT / 'int_maps_band.png', optimize=True)
    meta['int_maps_rgba'] = mp.tolist(); meta['int_band_fraction'] = float(band[band > 0].size / band.size)
    # 266b: STICKER (the clear tear-off tabs at the pivots). The KN5 paints them white at alpha ~0.3 on an additive material
    # -> an opaque-looking matte white over the band. The film is drawn by shaders/visorStickerFilm.hlsl (outside view and
    # car mirrors) from this mask; the native diffuse gets alpha 0 (and its light props 0 in Lua) so only the film shows.
    sd = img(k, stk['txDiffuse'])
    sa = sd[..., 3]; peak = float(np.percentile(sa[sa > 8], 95)) if (sa > 8).any() else 255.0
    mask = np.clip(sa / max(peak, 1.0), 0, 1)
    rgb = np.zeros(mask.shape + (3,)); rgb[..., 0] = mask; rgb[..., 2] = 1   # R = coverage, G = print (none), B = shown
    Image.fromarray((rgb * 255 + .5).astype(np.uint8)).save(OUT / 'sticker_film_mask.png', optimize=True)
    clear = sd.copy(); clear[..., 3] = 0
    Image.fromarray(np.clip(clear + .5, 0, 255).astype(np.uint8)).save(OUT / 'sticker_diffuse_clear.png', optimize=True)
    meta['sticker_alpha_peak'] = peak; meta['sticker_fraction'] = float((mask > .02).mean())

    # 266c / 266h: COAT is the same clear tear-off film (one sheet over the visor, tabs at the pivots, a printed logo).
    # 266h: the user baked the sheet maps in this model's COAT_MRR UV (src/coat_*_src.png, 2000 x 500 RGBA, outline IoU
    # 0.995 with the KN5 alpha): adhesion (white = film shown at the edges, dark centre: pressed circles 3/255 in a lifted
    # field 9/255), print (grey letters on white) and a normal map. Film mask: R = the sheet outline (src alpha), G = the
    # engraved print, B = shown (the adhesion map's white edge zones). coat_adhesion.png = the centre field normalised
    # (1 = lifted, 0 = pressed; 1 under the edge zones). coat_film_normal.png = the src normal, flat outside the sheet.
    SRC = OUT / 'src'
    def src(name):
        return np.asarray(Image.open(SRC / name).convert('RGBA').resize((2048, 512), Image.LANCZOS)).astype(np.float64)
    ad = src('coat_adhesion_src.png'); pr = src('coat_print_src.png'); nm = src('coat_normal_src.png')
    sheet = ad[..., 3] / 255
    # 266i: cut marks (src/coat_cut_src.png: white = cut out of the sheet: the slits at the outer tab holes and small
    # notches) -> no film there, as if cut
    cut = src('coat_cut_src.png'); cutL = cut[..., :3].mean(2) / 255 * (cut[..., 3] / 255)
    cover = ndi.gaussian_filter((sheet > .5).astype(np.float64) * (1 - np.clip((cutL - .25) / .5, 0, 1)), .7)
    adL = ad[..., :3].mean(2)
    shown = np.clip((adL - 20) / 230, 0, 1) * (sheet > .5)
    prL = pr[..., :3].mean(2); inside = pr[..., 3] > 128
    lo = np.percentile(prL[inside], .2)
    ink = np.clip((250 - prL) / max(250 - lo, 1), 0, 1) * inside
    rgb = np.zeros(adL.shape + (3,)); rgb[..., 0] = cover; rgb[..., 1] = ink; rgb[..., 2] = shown
    Image.fromarray((rgb * 255 + .5).astype(np.uint8)).save(OUT / 'coat_film_mask.png', optimize=True)
    adS = ndi.gaussian_filter(adL, 1.5)   # the centre has 7 grey levels (3..9): smooth the steps before stretching
    lift = np.where(adL < 40, np.clip((adS - 3) / 6, 0, 1), 1.0)
    Image.fromarray((lift * 255 + .5).astype(np.uint8)).save(OUT / 'coat_adhesion.png', optimize=True)
    n3 = nm[..., :3].copy(); out_ = nm[..., 3] < 128; n3[out_] = (128, 128, 255)
    Image.fromarray(np.clip(n3 + .5, 0, 255).astype(np.uint8)).save(OUT / 'coat_film_normal.png', optimize=True)
    cd = np.asarray(Image.open(OUT / 'coat_diffuse_clean.png').convert('RGBA')).astype(np.float64); cd[..., 3] = 0
    Image.fromarray(np.clip(cd + .5, 0, 255).astype(np.uint8)).save(OUT / 'coat_diffuse_film.png', optimize=True)
    meta['coat_film_fraction'] = float((cover > .5).mean()); meta['coat_ink_fraction'] = float((ink > .2).mean())
    meta['coat_lift_centre_mean'] = float(lift[(adL < 40) & (sheet > .5)].mean())

    (OUT / 'mrr_clean.json').write_text(json.dumps(meta, indent=1))
    print(json.dumps(meta, indent=1))


if __name__ == '__main__':
    main()
