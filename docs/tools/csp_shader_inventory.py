"""csp_shader_inventory.py -- read the BUILT-IN shaders of the adopted CSP build from its dwrite.dll
(docs/RAINFX_V2_TRAIL_REVIEW3.md section 130).

acc-shaders-master is a public snapshot and may not match the paid build; the adopted build is
lights-patch-v0.3.1-preview2-full. Its dwrite.dll carries a zip with shaders.zip: compiled DXBC blobs named by hash and
__packed_data.ini mapping "<mode>/<shader>_<stage>.fxo" -> hash. The DXBC RDEF chunk keeps the reflection data: constant
buffers with variable names (cbMaterial = the material properties a KN5 / material editor can set), bound textures and
samplers. This reads that reflection only (no disassembly, nothing executed).

    python docs/tools/csp_shader_inventory.py [shader ...]          (default: housing candidates)
    python docs/tools/csp_shader_inventory.py --list                (all main_fx shader names)
"""
import io, os, re, struct, sys, zipfile, json

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DLL = os.path.join(ROOT, 'lights-patch-v0.3.1-preview2-full', 'dwrite.dll')
CANDIDATES = ['ksPerPixelMultiMap', 'ksPerPixelNM', 'nePBR_MultiMap', 'nePBR_MultiMap_Cloth', 'nePBR_MultiMap_ClearCoat',
              'nePBR_MultiMap_NMDetail', 'nePerPixelMultiMap_NMDetail_fur', 'smHumanSurface', 'fuPBR', 'stPerPixelMultiMap_specular']


def shaders_zip():
    data = open(DLL, 'rb').read()
    for m in re.finditer(b'PK\x05\x06', data):
        e = m.start()
        cdsize, cdoff = struct.unpack('<II', data[e + 12:e + 20]); cd = e - cdsize
        if cd < 0 or data[cd:cd + 4] != b'PK\x01\x02': continue
        try: z = zipfile.ZipFile(io.BytesIO(data[cd - cdoff:e + 22 + 65536]))
        except zipfile.BadZipFile: continue
        if 'shaders.zip' in z.namelist():
            return zipfile.ZipFile(io.BytesIO(z.read('shaders.zip')))
    sys.exit('shaders.zip not found in ' + DLL)


def cstr(b, o):
    return b[o:b.index(b'\0', o)].decode('latin1')


def rdef(blob):
    """-> {'cbuffers': {name: [(var, size)]}, 'bindings': [(name, type, point)]}"""
    n = struct.unpack_from('<I', blob, 28)[0]
    offs = struct.unpack_from('<%dI' % n, blob, 32)
    for o in offs:
        if blob[o:o + 4] != b'RDEF': continue
        r = blob[o + 8:o + 8 + struct.unpack_from('<I', blob, o + 4)[0]]
        cbc, cbo, bc, bo = struct.unpack_from('<IIII', r, 0)
        types = {0: 'cbuffer', 1: 'tbuffer', 2: 'texture', 3: 'sampler', 4: 'uav', 5: 'struct', 6: 'uav', 7: 'byteaddr'}
        bindings = []
        for i in range(bc):
            nm, tp, rt, dim, ns, bp, cnt, fl = struct.unpack_from('<8I', r, bo + i * 32)
            bindings.append((cstr(r, nm), types.get(tp, tp), bp))
        cbs = {}
        for i in range(cbc):
            nm, vc, vo, sz, fl, tp = struct.unpack_from('<6I', r, cbo + i * 24)
            vars_ = []
            for j in range(vc):
                vn, so, vs, vf, vt, dv = struct.unpack_from('<6I', r, vo + j * 40)[:6]
                vars_.append((cstr(r, vn), vs, bool(vf & 2)))   # flag 2 = used by the shader
            cbs[cstr(r, nm)] = vars_
        return {'cbuffers': cbs, 'bindings': bindings}
    return None


def main():
    z = shaders_zip()
    ini = z.read('__packed_data.ini').decode('utf-8', 'replace')
    files = dict(re.findall(r'^([^=\[\n]+\.fxo)=(\S+)', ini, re.M))
    if '--list' in sys.argv:
        print(' '.join(sorted({re.sub(r'_(ps|vs|vss)\.fxo$', '', k.split('/')[-1]) for k in files if k.startswith('main_fx/')})))
        return
    names = [a for a in sys.argv[1:] if not a.startswith('--')] or CANDIDATES
    report = {}
    for name in names:
        key = 'main_fx/%s_ps.fxo' % name
        if key not in files: print(name, ': not in this build'); continue
        info = rdef(z.read(files[key]))
        modes = sorted({k.split('/')[0] for k in files if re.search(r'/%s_ps\.fxo$' % re.escape(name), k)})
        mat = [(v, s, u) for v, s, u in info['cbuffers'].get('cbMaterial', [])]
        tex = [b[0] for b in info['bindings'] if b[1] == 'texture']
        cbs = list(info['cbuffers'])
        report[name] = {'modes': modes, 'material': mat, 'textures': tex, 'cbuffers': cbs}
        print('=' * 100); print(name, '| modes:', ', '.join(modes))
        print('  cbuffers :', ', '.join(cbs))
        print('  textures :', ', '.join(tex))
        print('  material :', ', '.join('%s%s' % (v, '' if u else '(unused)') for v, s, u in mat))
    out = os.path.join(ROOT, 'tmp', 'csp_shader_inventory.json')
    os.makedirs(os.path.dirname(out), exist_ok=True)
    json.dump(report, open(out, 'w'), indent=1)


if __name__ == '__main__':
    main()
