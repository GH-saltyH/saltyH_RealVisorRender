"""Check a slimmed visor KN5 against the original (release plan, asset slimming).

Passes only when the geometry contract is unchanged and the only textures that differ are the ones listed in
ALLOWED (KN5 textures that the app replaces at runtime in every user-mode state, see
docs/RELEASE_PLAN_USER_EDITION.md section 2.3, groups A1 and A2). With --write-verify it puts the new KN5 SHA-256 on the first line of
the three hash stamps the app checks (RainFX surface.verify, spawn.verify, FX atlas.verify); the other lines are kept.

usage: python docs/tools/kn5_slim_check.py ORIGINAL.kn5 SLIM.kn5 [--write-verify]
"""
import argparse, hashlib, struct, sys
from pathlib import Path
import numpy as np
sys.path.insert(0, str(Path(__file__).resolve().parent))
from kn5_assets import KN5

ROOT = Path(__file__).resolve().parents[2]
ALLOWED = {   # texture name -> (material.slot, runtime replacement)
    'COAT_reflective_diffuse.dds': ('mtGLASS_COATING.txDiffuse', 'MRR/coat_diffuse_film.png | coat_diffuse_clean.png'),
    'COAT_normal.dds': ('mtGLASS_COATING.txNormal', 'MRR/coat_normal_clean.png'),
    'GLASS_COAT_NOISE1.png': ('mtGLASS_COATING.txDetail', 'MRR/coat_detail_clean.png'),
    'INT_txDiffuse.dds': ('mtGLASS_INT.txDiffuse', 'MRR/int_diffuse_band.png'),
    'GLASS_INT_txDetail.png': ('mtGLASS_INT.txDetail', 'constant rgbm (mrr_clean.json int_detail_rgba)'),
    'EXT_dark_diffuse.dds': ('mtGLASS_EXT.txDiffuse', 'MRR/ext_diffuse_clear.png'),
    'STICKER_balanced_diffuse.dds': ('mtGLASS_STICKER.txDiffuse', 'MRR/sticker_diffuse_clear.png'),
    # section 274: E-1 cloth kept with the optics off; BODY_FABRIC_CULL (same material) is fully occluded in every view
    'BODY_FABRIC_4K_txNormal.dds': ('mtBODY_FABRIC.txNormal', 'E-1 cloth: flat normal (CSP_CLEAN_NORMAL) + fleece detail'),
    'BODY_FABRIC_2K_txDiff.dds': ('mtBODY_FABRIC.txDiffuse', 'E-1 cloth: flat albedo (CSP_INPUT >= 1, INPUT_ALBEDO)'),
    'BODY_FABRIC_2K_txMaps_alcantara_v1.png': ('mtBODY_FABRIC.txMaps', 'E-1 cloth: neutral maps (CSP_NEUTRAL_MAPS)'),
    'balaclava_txMaps.png': ('mtBalaklava.txMaps', 'E-1 cloth: neutral maps (BALA_NEUTRAL_MAPS)'),
}
STAMPS = ['texture/RAIN_GEOMETRY/surface.verify', 'texture/RAIN_GEOMETRY/spawn.verify', 'texture/GLASS/FX/atlas.verify']


def dds_info(b):
    if b[:4] != b'DDS ':
        return b[:4].decode('latin1', 'replace')
    h, w = struct.unpack_from('<II', b, 12)
    return f'{w}x{h} {b[84:88].decode("latin1", "replace")}'


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('original', type=Path)
    ap.add_argument('slim', type=Path)
    ap.add_argument('--write-verify', action='store_true')
    a = ap.parse_args()
    o, s = KN5(a.original), KN5(a.slim)
    errors = []
    if list(o.meshes) != list(s.meshes):
        errors.append('mesh list / order differs')
    for name, m in o.meshes.items():
        n = s.meshes.get(name)
        if n is None:
            continue
        if not (np.array_equal(m['vertices'], n['vertices']) and np.array_equal(m['indices'], n['indices'])):
            errors.append(f'geometry differs: {name}')
        if m['material'] != n['material'] or not np.allclose(m['transform'], n['transform']):
            errors.append(f'material index / transform differs: {name}')
    if [x['name'] for x in o.materials] != [x['name'] for x in s.materials]:
        errors.append('material list / order differs')
    saved, done = 0, set()
    for x, y in zip(o.materials, s.materials):
        if (x['shader'], x['properties'], x['blend'], x['alpha_test'], x['depth']) != \
                (y['shader'], y['properties'], y['blend'], y['alpha_test'], y['depth']):
            errors.append(f'material shader / properties / flags differ: {x["name"]}')
        if set(x['slots']) != set(y['slots']):
            errors.append(f'material slot set differs: {x["name"]}')
        for slot, t in x['slots'].items():
            u = y['slots'].get(slot)
            if u is None:
                continue
            same = (t == u and o.textures.get(t) == s.textures.get(u))
            if same:
                continue
            if t not in ALLOWED:   # a slot may change (new name or new content) only where the original is replaced
                errors.append(f'{x["name"]}.{slot} changed ({t} -> {u}) but {t} is NOT in the replaced list')
                continue
            if (x['name'], slot) in done:
                continue
            done.add((x['name'], slot))
            a_, b_ = o.textures[t], s.textures.get(u, b'')
            saved += len(a_) - len(b_)
            print(f'  slimmed {x["name"]}.{slot:10s} {t} {len(a_) / 1e6:.2f} MB -> {u} {len(b_) / 1e3:.1f} KB '
                  f'({dds_info(b_)})  [-> {ALLOWED[t][1]}]')
    still = sorted({t for m in s.materials for t in m['slots'].values()} & set(ALLOWED))
    still = [t for t in still if s.textures.get(t) == o.textures.get(t)]
    if still:
        print('  not slimmed (allowed): ' + ', '.join(still))
    digest = hashlib.sha256(a.slim.read_bytes()).hexdigest()
    print(f'size {a.original.stat().st_size / 1e6:.1f} MB -> {a.slim.stat().st_size / 1e6:.1f} MB '
          f'(textures -{saved / 1e6:.1f} MB) | slim sha256 {digest}')
    if errors:
        print('FAILED:\n  ' + '\n  '.join(errors))
        return 1
    print('OK: geometry and materials unchanged; only slots whose original texture is replaced at runtime differ')
    if a.write_verify:
        for rel in STAMPS:
            p = ROOT / rel
            lines = p.read_text(encoding='utf-8').splitlines()
            lines[0] = digest
            p.write_text('\n'.join(lines) + '\n', encoding='utf-8')
            print(f'  stamped {rel}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
