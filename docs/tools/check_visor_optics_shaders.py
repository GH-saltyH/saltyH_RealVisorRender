#!/usr/bin/env python3
"""Compile the H1 / H2 visor-optics shaders (visor_optics.lua) the way CSP Lua does, with Microsoft FXC.

Same template source as check_rainfx2_shaders.py (CSP shader-tpl inside dwrite.dll). Covers the passes the H1 fill /
H2a sun path adds; the older E1 / E7 optics shaders compile in game only. Value types are inferred from the names
below (keep in sync with visor_optics.lua). Output: tmp/visor_optics_shaders/<pass>.hlsl (+ .log on failure).

    python docs/tools/check_visor_optics_shaders.py
"""
import os, re, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_rainfx2_shaders as base

ROOT = base.ROOT
SRC = os.path.join(ROOT, 'shaders')
OUT = os.path.join(ROOT, 'tmp', 'visor_optics_shaders')
MESHES = ['Frame', 'Rubber', 'Fabric', 'Face', 'Balaklava', 'Cam', 'CamCover', 'CamFabric', 'Band']
SCENE_TEX = ['txOptGeometry']   # bindScene
PASSES = [  # name, template, defines, files, textures
    ('direct0', 'fullscreen.fx', '#define OPT_DIRECT_PASS 0\n', ['visorOpticsTrace.hlsl', 'visorOpticsDirect.hlsl'], SCENE_TEX),
    ('fillvis', 'fullscreen.fx', '', ['visorOpticsTrace.hlsl', 'visorOpticsVisibility.hlsl'],
     SCENE_TEX + ['txOptBandDiffuse', 'txOptPrevious', 'txOptHit', 'txOptSurface']),
    ('sunvis', 'fullscreen.fx', '', ['visorOpticsTrace.hlsl', 'visorOpticsSunVis.hlsl'],
     SCENE_TEX + ['txOptBandDiffuse', 'txFillHit', 'txFillSurface', 'txH2Previous']),
    ('fill', 'mesh.fx', '', ['visorHousingFill.hlsl'],
     ['txFillHit', 'txFillSurface', 'txFillSH', 'txFillAO', 'txFillDiffuse', 'txH2SunVis', 'txH2External', 'txH2Maps', 'txH2FiberA', 'txH2FiberB']),
    ('vdefocus', 'fullscreen.fx', '', ['visorDefocus.hlsl'], ['txVDSource', 'txVDBack', 'txVDDepth', 'txVDGeom']),   # V-D1a (section 146)
    ('vdgbuf', 'mesh.fx', '#define VD_GBUFFER 1\n', ['visorDefocus.hlsl'], ['txVDRim']),
    ('tintext', 'mesh.fx', '', ['visorTintExterior.hlsl'], ['txTintBand', 'txTintInterior']),   # sections 263, 266
    ('film', 'mesh.fx', '', ['visorStickerFilm.hlsl'], ['txFilmMask', 'txFilmPattern', 'txFilmNormal']),   # section 266b
    ('framerain', 'mesh.fx', '', ['frameRainCSP.hlsl'], ['txRfxDiffuse', 'txRfxLatch']),   # sections 268c, 268d
    ('rainlatch', 'fullscreen.fx', '', ['frameRainLatch.hlsl'], []),   # section 268d
]
MATRIX = re.compile(r'^gOpt(Pose|PoseInverse|BakePose|BakeView|BakeProjection|BakeProjectionInverse|BakeViewInverse|BakePoseInverse|(%s)Inverse)$' % '|'.join(MESHES))
FLOAT3 = re.compile(r'^(gH2CamPos|gH2CamLook|gH2CamUp|gH2CamSide|gOptEye|gOptBakeEye|gOptEyeLocal|gOpt(%s)Records|gH2LightWorld|gH2LightW|gH2Sun|gTintBody|gTintMirrorTop|gTintMirrorBottom|gTintSunColor|gTintSunDir|gFilmSunColor|gFilmSunDir|gRfxCarPosC|gRfxOriginShift|gRfxCarSide|gRfxCarUp|gRfxCarLook|gRfxOrigin|gRfxAxX|gRfxAxY|gRfxAxZ)$' % '|'.join(MESHES))


FLOAT2 = {'gH2SunSize', 'gVDInvSize', 'gTintGradV', 'gTintScreenInv'}


def values(code):
    out = []
    names = set(re.findall(r'\bg(?:Opt|Fill|H2|VD|Tint|Film|Probe|Rfx)[A-Za-z0-9]+\b', code))
    if 'OPT_MESH(' in code:   # gOpt##KEY##Visible / Records / Inverse are built by the OPT_MESH macro
        names |= {'gOpt%s%s' % (m, k) for m in MESHES for k in ('Visible', 'Records', 'Inverse')}
    for n in sorted(names):
        t = 'float4x4' if MATRIX.match(n) else 'float3' if FLOAT3.match(n) else 'float2' if n in FLOAT2 else 'float'
        out.append('  %s %s;' % (t, n))
    return '\n'.join(out)


def main():
    tpl = base.load_templates()
    os.makedirs(OUT, exist_ok=True)
    fxc = base.find_fxc(None)
    failed = 0
    for name, template, defines, files, textures in PASSES:
        code = defines + ''.join(open(os.path.join(SRC, f), encoding='utf-8').read() + '\n' for f in files)
        text = tpl[template]
        rep = {'$DEFINES~': '', '$TEXTURES~': '\n'.join('Texture2D %s : register(t%d);' % (t, i) for i, t in enumerate(textures)),
               '$INCLUDE_TEXTURES~': tpl['include_textures.fx'], '$INCLUDE_GENERIC~': tpl['include_generic.fx'],
               '$INCLUDE_SCENE~': tpl['include_scene.fx'], '$VALUES~': values(re.sub(r'//[^\n]*', '', code)),
               '$INCLUDE_PIN_METHODS~': tpl['include_pin_methods.fx'],
               '$INCLUDE_PIN_METHODS_GEOMETRY~': tpl['include_pin_methods_geometry.fx'],
               '$CODE~': code, '$INCLUDE_ENTRY~': tpl['include_entry.fx']}
        for k, v in rep.items():
            text = text.replace(k, v)
        path = os.path.join(OUT, name + '.hlsl')
        open(path, 'w', encoding='utf-8').write(text)
        r = subprocess.run([fxc, '/nologo', '/T', 'ps_5_0', '/E', 'entryPoint', '/O3', '/Fo', path[:-5] + '.cso', path],
                           capture_output=True, text=True)
        log = (r.stdout or '') + (r.stderr or '')
        ok = r.returncode == 0
        failed += not ok
        warnings = [l for l in log.splitlines() if 'warning' in l.lower()]
        print('%-10s %s%s' % (name, 'OK' if ok else 'FAILED', ('  (%d warnings)' % len(warnings)) if warnings else ''))
        if not ok or warnings:
            open(path[:-5] + '.log', 'w', encoding='utf-8').write(log)
            for l in log.splitlines()[:10]:
                print('   ', l)
    sys.exit(1 if failed else 0)


if __name__ == '__main__':
    main()
