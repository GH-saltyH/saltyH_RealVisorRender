// rev48-R7a BIG-DROP TILES (docs/RAINFX_V2_PHYSICS_AUDIT.md H / R7a). Target: BG (ceil(cells / 4), RGBA32F).
// A drop is drawn by the pixels of +-2 cells (5 x 5 gather, ~2.3 mm), so a large / merged / elongated drop was fitted
// (shrunk) into that window. Each 4 x 4 cell tile names its LARGEST drop of drawn radius >= gR2BigRMM: the visor draws
// that one from the 3 x 3 tiles around a pixel (reach >= 4 cells = 4.6 mm), the claim / merge passes use the same
// window for its footprint (contact with drops up to 5 cells away). Built on the frame's final state (visor) = the
// state the next frame's claim / merge run on. Output: xy = cell, z = 1 present, w = M1 orphan tail of the tile (section 84):
// 1 + cell index (x + cells.x y) of its longest headless tail, 0 = none (w was the volume, read by no other pass).
float4 main(PS_IN pin) {
    int2 tl = int2(pin.PosH.xy);
    int2 size = int2(gR2Cells);
    float4 best = float4(0, 0, 0, 0);
    float orphI = 0.0, orphL = 0.0;
    [unroll] for (int y = 0; y < 4; ++y) {
        [unroll] for (int x = 0; x < 4; ++x) {
            int2 s = tl * 4 + int2(x, y);
            if (any(s >= size)) continue;
            float4 st = txR2State.Load(int3(s, 0));
            if (st.z <= 0) {
                // M1 (section 84): the tile's longest headless tail (tailtex draws it from TP slot tile + tiles.x)
                float4 tlO = r2Tail(s);
                float ohw, orr;
                if (r2TailOrphan(tlO, ohw, orr)) {
                    float oL = r2TailUnpack(tlO).L;
                    if (oL > orphL) { orphL = oL; orphI = 1.0 + (float)(s.x + s.y * size.x); }
                }
                continue;
            }
            // B4e (section 66): rank by the TOTAL water (head + tail, B4a) -- the head alone shrinks while its tail grows, so a
            // tailed drop lost the tile to a neighbour for a frame and its tail (drawn through the tile only) vanished
            float4 tl = r2Tail(s);
            float vT = st.z + r2TailVt(tl);
            if (vT <= best.w) continue;
            float4 L = r2Life(s);
            if (L.y > 0 || L.z > 0) continue;                     // flying / fading drops stay in the fine window
            // B4h (docs/RAINFX_V2_TRAIL_REVIEW3.md section 79; debug 12 game capture 2026-11-29: a thin tail's WHOLE raster vanished for a
            // frame): tails are drawn only through the big tiles, and the size test used the HEAD water -- a drop near bigRMM whose
            // head shrinks as its tail grows (B4a) dropped out of the tiles and back. Now the TOTAL water decides, and a drop that
            // already has a tail stays a big drop down to 0.85 bigRMM (hysteresis against the frame-to-frame size noise).
            float rThr = tl.w > 0.5 ? 0.85 * gR2BigRMM : gR2BigRMM;
            if (r2RadiusMM(vT) < rThr) continue;
            best = float4((float2)s, 1, vT);
        }
    }
    return float4(best.xyz, orphI);
}
