"""build_visor_scratch_dds.py -- S1 runtime texture for the COAT scratch / dust (docs/RAINFX_V2_TRAIL_REVIEW3.md section 106).

Input : coat_scratch_rgba16.png from build_visor_scratch.py (R strength, G/B 2-theta direction x lineness, A threshold).
Output: coat_scratch.dds  DXGI R8G8B8A8_UNORM (linear), full custom mip chain.

R is stored as sqrt(R) (section 110: faint authored grain keeps 8-bit precision); the shader squares it.
Custom mips (a box mip would break the per-unit gate):
  R  = mean R                           (energy conserved -> the defocus lod spreads a scratch and dims it)
  GB = R-weighted mean of the signed 2-theta vector (empty texels do not shorten it; crossing directions do -> isotropic)
  A  = R-weighted mean threshold        (the background's A = 1 must not drag a feature's threshold up); empty -> 1
"""
import struct, sys
import cv2
import numpy as np

src, dst = sys.argv[1], sys.argv[2]
im = cv2.imread(src, cv2.IMREAD_UNCHANGED).astype(np.float64) / 65535.0   # BGRA
R, G, B, A = im[..., 2], im[..., 1], im[..., 0], im[..., 3]
vx, vy = G * 2 - 1, B * 2 - 1
levels = []
while True:
    w = R
    sw = np.maximum(w, 0)
    g = 0.5 + 0.5 * np.where(sw > 1e-6, vx, 0); b = 0.5 + 0.5 * np.where(sw > 1e-6, vy, 0)
    a = np.where(sw > 1e-6, A, 1.0)
    lvl = np.stack([np.sqrt(np.clip(R, 0, 1)), g, b, a], -1)   # section 110: R stored as sqrt (8-bit precision for faint grain); the shader squares it
    levels.append(np.clip(np.round(lvl * 255), 0, 255).astype(np.uint8))
    H, W = R.shape
    if H == 1 and W == 1: break
    h2, w2 = max(H // 2, 1), max(W // 2, 1)
    def pool(x):
        x = x[:h2 * (H // h2), :w2 * (W // w2)]
        return x.reshape(h2, H // h2, w2, W // w2).sum((1, 3))
    n = (H // h2) * (W // w2)
    sR = pool(R)
    Rn = sR / n
    wvx = pool(R * vx); wvy = pool(R * vy); wA = pool(R * A)
    has = sR > 1e-9
    vx = np.where(has, wvx / np.maximum(sR, 1e-12), 0); vy = np.where(has, wvy / np.maximum(sR, 1e-12), 0)
    A = np.where(has, wA / np.maximum(sR, 1e-12), 1.0)
    R = Rn

H0, W0 = levels[0].shape[:2]
DDSD_CAPS, DDSD_HEIGHT, DDSD_WIDTH, DDSD_PITCH, DDSD_PIXELFORMAT, DDSD_MIPMAPCOUNT = 0x1, 0x2, 0x4, 0x8, 0x1000, 0x20000
flags = DDSD_CAPS | DDSD_HEIGHT | DDSD_WIDTH | DDSD_PITCH | DDSD_PIXELFORMAT | DDSD_MIPMAPCOUNT
pf = struct.pack('<II4sIIIII', 32, 0x4, b'DX10', 0, 0, 0, 0, 0)
caps = 0x1000 | 0x8 | 0x400000   # TEXTURE | COMPLEX | MIPMAP
hdr = struct.pack('<IIIIIII', 124, flags, H0, W0, W0 * 4, 0, len(levels)) + b'\0' * 44 + pf + struct.pack('<IIIII', caps, 0, 0, 0, 0)
dx10 = struct.pack('<IIIII', 28, 3, 0, 1, 0)   # R8G8B8A8_UNORM, TEXTURE2D, misc 0, array 1, alpha straight
with open(dst, 'wb') as f:
    f.write(b'DDS ' + hdr + dx10)
    for l in levels: f.write(l.tobytes())
print(f'{dst}: {W0}x{H0}, {len(levels)} mips, {sum(l.nbytes for l in levels) / 1e6:.1f} MB')
