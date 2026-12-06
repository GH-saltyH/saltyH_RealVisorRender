// D0 DRY PROBE (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 195-198). Target: 96x8 RGBA32F, read back by Lua every ~0.5 s.
// Measurement only: it decides nothing by itself. Three 32x8 segments, each texel = one block of the visor:
//   x  0..31 (residue)  : R = number of cell drops (S.z > 0), G = largest field water depth mm (max of film / sheet B and
//                         trail R), B = largest haze water depth mm (G_f + G_c), A = largest wetting memory (field G, 0..1)
//                         + 2 if a mobile film body flag is set (field A >= 1.5)
//   x 32..63 (D1 volume): R = drop volume sum (mm^3), G = largest drop radius (mm), B = moving drops (>= 1 mm/s),
//                         A = film / sheet volume sum (mm^3, field B)
//   x 64..95 (D1 evap)  : R = sum of drop radii (mm), G = sum of radius^2 (mm^2) -> Lua: predicted evaporation
//                         evapDiff sum(r) + evapConv pi sum(r^2) (mm^3/s), the F5 law of common.hlsl
float4 main(PS_IN pin) {
    int2 o = int2(pin.PosH.xy);
    int seg = (int)((uint)o.x / 32u);
    int2 b = int2(o.x - seg * 32, o.y);
    float4 r = float4(0, 0, 0, 0);
    int2 cs = int2(uint2(gR2Cells) / uint2(32u, 8u));
    [loop] for (int cy = 0; cy < cs.y; ++cy) {
        [loop] for (int cx = 0; cx < cs.x; ++cx) {
            float4 st = txR2State.Load(int3(b * cs + int2(cx, cy), 0));
            if (st.z <= 0) continue;
            if (seg == 0) { r.r += 1.0; continue; }
            float rmm = r2RadiusMM(st.z);
            if (seg == 1) {
                float v = length(r2UnpackMove(st.w) * gR2CellSizeMM) * 1e-3 / max(gR2SimDt, 1e-5);
                r.r += st.z;
                r.g = max(r.g, rmm);
                r.b += v >= 1e-3 ? 1.0 : 0.0;
            } else {
                r.r += rmm;
                r.g += rmm * rmm;
            }
        }
    }
    if (seg == 2) return r;
    int2 fs = int2(uint2(gR2FieldSize) / uint2(32u, 8u));
    float2 texMM = gR2CellSizeMM * gR2Cells / gR2FieldSize;
    float aF = texMM.x * texMM.y;
    float mob = 0.0;
    [loop] for (int y = 0; y < fs.y; ++y) {
        [loop] for (int x = 0; x < fs.x; ++x) {
            float4 F = txR2Field.Load(int3(b * fs + int2(x, y), 0));
            if (seg == 1) { r.a += F.b * gR2FilmMaxMM * aF; continue; }
            r.g = max(r.g, max(F.b * gR2FilmMaxMM, F.r * gR2TrailMaxMM));
            r.a = max(r.a, F.g);
            if (F.a >= 1.5) mob = 2.0;
        }
    }
    if (seg == 1) return r;
    r.a += mob;
    int2 hs = int2(uint2(gR2HazeSize) / uint2(32u, 8u));
    [loop] for (int hy = 0; hy < hs.y; ++hy) {
        [loop] for (int hx = 0; hx < hs.x; ++hx) {
            float2 G = max(txR2Haze.Load(int3(b * hs + int2(hx, hy), 0)).rg, 0.0) * gR2FineMaxMM;
            r.b = max(r.b, G.x + G.y);
        }
    }
    return r;
}
