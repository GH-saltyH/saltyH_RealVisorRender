// B2 TAIL RASTER (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 11.4, 20, B3a 22). Target: TT (HALF the field size, RGBA32F), once per frame on the final
// state, after the big-drop tiles. A tail (S quarter 3: head-relative centre-line points q1..q3, length L) is part of its drop
// and reaches up to ~14 r -- beyond the drop's own draw window -- so its surface is rasterised here and the visor adds it to
// the drop union (one water surface: head + tail, W0 prototype B). Tails of the big drops (r >= gR2BigRMM, one per 4 x 4 tile)
// within +-3 tiles (~14 mm). Profile (W0): half-width w = 0.75 r (1 - xi)^0.8, centre height h = 0.55 h_cap (1 - xi)^0.6,
// xi = 0 at the head's rear edge .. 1 at the end; parabolic section. The highest tail at the texel is kept as a LINE (nearest
// centre-line point, direction, w, h) so the visor draws it sub-texel sharp (the 0.59 mm texel only holds the geometry).
// Output (B3g, section 29): raster rows x = packQ(centre-line point - texel centre, +-8 mm), y = tile index + 4096 x arc a
// (12 bit, -8..56 mm), z = direction (rad), w = 1; TP rows (below the raster, one texel per big-drop tile) = the tail constants
// (r2TailTPPack). The visor evaluates r2TailProf exactly at its own arc position (B3d slope extrapolation drew spikes).
// Former output (B3d/e): x = packQ(centre-line point - texel centre, +-8 mm; neck fraction nk), y = pack((dw/ds, dh/ds), 2), z = direction (rad) + 8 x end arc,
// w = 1 + r2TailPack2((w, h), 4) (0 = no tail).
// B3a (section 22, reference flow study section 21): the head goes over a NECK (one head radius) into a thin RIVULET of nearly
// constant width, not a tadpole taper: neck 0.6 r -> w_r, rivulet half-width / depth = the trail rule at the head's speed and coat
// (r2TrailRule: hw = 0.5 trailWidthK r sqrt(1 - 1/s), h = trailLL r Ca^2/3 <= edge slope), end taper over the last 15 %, a
// Rayleigh-Plateau varicose +-15 % (spacing 9 w_r, phase fixed on the visor). TT is half resolution (1.18 mm texels, reach
// +-4 tiles ~19 mm): a texel keeps the line nearest to it within w + 1 texel (the visor evaluates the line exactly per pixel).
// B3c (section 24; B3b game test: debug 4 shows the VOLUME radius r, the visor draws the head larger -- cap scale of its flatness,
// aspect ellipse, sliding rear stretch 1 + k): the tail was laid out in r, so its neck lay under the drawn head and only a thin
// rivulet stuck out (tadpole / stick). The tail is now measured from the DRAWN head (r2DrawnRadiiMM, = the visor silhouette):
// it starts at the drawn rear edge (the drawn rear beyond r is tail water already: visible length L - (R_rear - r)), the neck
// leaves the head outline at its own width (ellipse) and narrows over 2.1 W to the rivulet; rivulet half-width scales with the
// drawn half-width W: 0.5 tailWidthK W sqrt(1 - 1/s) >= 0.2 W (B3d default tailWidthK 0.6: <= 0.3 W, flow study 0.2-0.3 D).
// B3g: the constants of one tail (head s), in two parts so the raster can reject by arc before the trail rule (field samples):
// r2TailHead = drawn head (rear R_rear, side W), visible length Lv, dIn; r2TailRiv = neck / rivulet (trail rule, coat state).
// B4e (docs/RAINFX_V2_TRAIL_REVIEW3.md section 66: the 3-crumb path drew a bent line -- two straight pieces with a corner --
// wherever the head had turned): two passes of Chaikin corner cutting with the end points kept, 4 -> 6 -> 10 points. Pure
// averaging of FIXED crumbs (no overshoot, no loops: uniform Catmull-Rom curled where the newest segment is short) -> the
// smoothed path is as stable on the visor as the crumbs; only the part next to the head follows it.
void r2TailChaikin6(float2 a, float2 b, float2 c, float2 d, out float2 o[6]) {
    o[0] = a;
    o[1] = 0.25 * a + 0.75 * b;
    o[2] = 0.75 * b + 0.25 * c;
    o[3] = 0.25 * b + 0.75 * c;
    o[4] = 0.75 * c + 0.25 * d;
    o[5] = d;
}
void r2TailSmooth(float2 a, float2 b, float2 c, float2 d, out float2 P[10]) {
    float2 o[6];
    r2TailChaikin6(a, b, c, d, o);
    P[0] = o[0];
    P[1] = 0.25 * o[0] + 0.75 * o[1];
    [unroll] for (int i = 1; i < 4; ++i) {
        P[2 * i] = 0.75 * o[i] + 0.25 * o[i + 1];
        P[2 * i + 1] = 0.25 * o[i] + 0.75 * o[i + 1];
    }
    P[8] = 0.75 * o[4] + 0.25 * o[5];
    P[9] = o[5];
}
float4 r2TailHead(int2 s, float4 st, R2Tail T, out float vms, out float dRr) {      // -> (dIn, W, R_rear, Lv)
    float rmm = r2RadiusMM(st.z);
    vms = length(r2UnpackMove(st.w) * gR2CellSizeMM) * 1e-3 / max(gR2SimDt, 1e-5);
    float2 dR0 = length(T.q1) > 1e-4 ? normalize(T.q1) : float2(0, -1);
    float2 RW2 = r2DrawnRadiiMM(s, st, dR0, vms, true);          // s = the tile's big drop (big-tile window)
    dRr = max(RW2.x - rmm, 0.0);                                 // drawn rear beyond r = tail water under the head
    // B4d (section 65): the crumb path may still be shorter than r + L (a tail just born) -> the visible end is its last crumb
    float arcTot = length(T.q1) + length(T.q2 - T.q1) + length(T.q3 - T.q2);
    return float4(0.5 * min(RW2.y, RW2.x), RW2.y, RW2.x, min(T.L, arcTot - rmm) - dRr);
}
void r2TailRiv(int2 s, float4 st, float4 HD, float vms, float2 totMM, float vt, bool shrink, out float4 PP, out float4 PH, out float vph) {
    float rmm = r2RadiusMM(st.z);
    float2 h0 = (float2(s) + st.xy) * gR2CellSizeMM;
    // L2b: the head's REAR rim angle (theta_drop - hysteresis / 2: the sliding head recedes at its rear)
    float c30 = cos(radians(gR2TailNeckDeg)), s30 = max(sin(radians(gR2TailNeckDeg)), 1e-3);
    float dIn = HD.x, Ws = HD.y, Rr = HD.z;
    // the rivulet of the trail rule at this head (speed of the frame's move, coat state at the head)
    float2 tH = h0 / totMM;
    float4 Fh = txR2Field.SampleLevel(samLinearClamp, tH, 0);
    r2CoatSet(tH, Fh);
    float hwR = 0.0;
    float hR = r2TrailRule(rmm, vms, r2Wet(Fh), hwR);
    // B3c: the rivulet scales with the DRAWN head half-width W (trail rule: hw = 0.5 trailWidthK r sqrt(1 - 1/s))
    hwR *= (gR2TailWidthK / max(gR2TrailWidthK, 1e-3)) * (Ws / max(rmm, 1e-3));
    hwR = max(hwR, 0.2 * Ws);                                    // a slowing head keeps a rivulet (it decays with L)
    hR = max(hR, 0.25 * hwR * gR2TrailSlopeMax);
    // F3 WATER-CARRYING SECTION (docs/RAINFX_V2_TRAIL_REVIEW3.md section 76): the rivulet is as wide as the water it holds -- the
    // tail water Vt (B4a) over its length gives the section area A = Vt / L; a circular-arc section of the receding angle
    // (h = hw tan(theta_r / 2), A = (4/3) h hw) -> hw = sqrt(3 A / (4 tan(theta_r / 2))). The Landau-Levich rule above stays the
    // floor (a thin deposit); a drop that has gathered much water runs a broad stream (reference: 5-10 % of the frame).
    float tR = tan(0.5 * r2RecedeRad(r2Wet(Fh)));
    float aSec = vt / max(HD.w + max(HD.z - rmm, 0.0), 0.5);
    float hwV = min(sqrt(max(3.0 * aSec / (4.0 * max(tR, 0.02)), 0.0)), 0.7 * Ws);
    hwR = max(hwR, hwV);
    hR = max(hR, hwV * tR);
    // L2 (section 57): the neck starts at the head centre with half-width W. L2b (section 58): its height is the head cap's own
    // height at rho_n = gR2TailNeckRho of the radius (L2 used the full apex W tan(theta / 2): the cylinder then lay ABOVE the
    // whole rear half of the spherical head, which vanished under its tail -- user 2026-11-25). Now the head stays on top over
    // rho < rho_n and the tail rises out of it only on the rear rim (the neck), laterally the steeper head rim stays higher.
    float rn = saturate(gR2TailNeckRho);
    float hc = Ws * (sqrt(max(1.0 - rn * rn * s30 * s30, 0.0)) - c30) / s30;
    vph = 1.7 * (float)(s.x + 3 * s.y);
    // B4c (section 64): the left-behind rivulet beyond Lb is drawn breaking up (r2TailProf)
    // B4f (section 77): the break-up zone exists only while the cells flagged the tail as left behind (stored, hysteresis); it is
    // then the far half of the visible tail (the end recedes over tailBreakT through it) -- no per-frame L_eq any more
    float LbF = shrink ? 0.5 : 1.0;
    PP = float4(Rr, Ws, 8.0 * LbF, hwR);                         // L2: x = distance rear edge -> head centre; B4c: z = 8 Lb / Lv
    PH = float4(hc, hR, HD.w, 1.0 / max(9.0 * hwR, 0.05));
}
// M1 ORPHAN TAIL (docs/RAINFX_V2_TRAIL_REVIEW3.md section 84): constants of a headless tail (cell s, S z = 0, tgshared
// r2TailPackOrphan) -- a plain rivulet of its stored half-width hw (no neck: PP.x = 0, PP.y = PP.w = hw), depth = the circular
// arc of the receding angle here, from the old head's rear edge (rr behind the old centre) to the receding end L.
float4 r2TailOrphanTP(int2 s, float4 st, R2Tail T, float hw, float rr, float2 totMM, out float4 PP, out float4 PH, out float vph) {
    float2 h0 = (float2(s) + st.xy) * gR2CellSizeMM;
    float2 tH = h0 / totMM;
    float4 Fh = txR2Field.SampleLevel(samLinearClamp, tH, 0);
    r2CoatSet(tH, Fh);
    float tR = tan(0.5 * r2RecedeRad(r2Wet(Fh)));
    float hR = max(hw * tR, 0.002);
    float arcTot = length(T.q1) + length(T.q2 - T.q1) + length(T.q3 - T.q2);
    float Lv = min(T.L, arcTot - rr);
    PP = float4(0.0, hw, 8.0, hw);
    PH = float4(hR, hR, Lv, 1.0 / max(9.0 * hw, 0.05));
    vph = 1.7 * (float)(s.x + 3 * s.y);
    return float4(0.0, hw, 0.0, Lv);                            // HD: no head (dIn, W, R_rear = 0, Lv)
}
// One tail candidate (big drop or orphan) of the raster texel: B4g score, keeps the best line in res (orph: w = 2 -> TP slot
// tile + tiles.x). Called twice per tile (no nested loop: FXC /O3 stack overflow).
void r2TTCand(int2 s, bool orph, int tIdx, float2 pMM, float texMM, float2 totMM, inout float bestS, inout float4 res) {
    float4 st = txR2State.Load(int3(s, 0));
    if (orph ? st.z > 0 : st.z <= 0) return;
    float4 tl = r2Tail(s);
    R2Tail T = r2TailUnpack(tl);
    if (!T.on || T.L < 0.05) return;
    float ohw, orr;
    if (r2TailOrphan(tl, ohw, orr) != orph) return;
    float rmm = orph ? 0.0 : r2RadiusMM(st.z);
    float2 h0 = (float2(s) + st.xy) * gR2CellSizeMM;
    float reach = (orph ? orr : rmm) + T.L + 4.0 + texMM;          // B3c: + the widest drawn neck (w <= 3.9)
    if (dot(pMM - h0, pMM - h0) > reach * reach) return;
    float2 P[10];
    r2TailSmooth(h0, h0 + T.q1, h0 + T.q2, h0 + T.q3, P);
    float rear = orph ? orr : rmm;                                 // B4d: the tail starts r behind the centre (crumbs run on)
    float bd = 1e9, bArc = 0.0;
    float2 bQ = h0, bT = float2(1, 0);
    float acc = 0.0;
    [unroll] for (int k = 0; k < 9; ++k) {
        float2 ab = P[k + 1] - P[k];
        float l2 = dot(ab, ab);
        float u = l2 > 1e-10 ? saturate(dot(pMM - P[k], ab) / l2) : 0.0;
        float2 q = P[k] + ab * u;
        float d = length(pMM - q);
        if (d < bd && l2 > 1e-10) { bd = d; bArc = acc + u * sqrt(l2); bQ = q; bT = ab * rsqrt(l2); }
        acc += sqrt(l2);
    }
    if (bd > 4.0 + texMM) return;                                  // beyond any neck / rivulet (w <= 3.9)
    float vms = 0.0, dRr = 0.0;
    float4 PP = float4(0, 0, 0, 0), PH = float4(0, 0, 0, 0); float vph = 0.0;
    float4 HD = float4(0, 0, 0, 0);
    if (orph) HD = r2TailOrphanTP(s, st, T, ohw, orr, totMM, PP, PH, vph);
    else HD = r2TailHead(s, st, T, vms, dRr);
    if (HD.w < 0.05) return;
    float a = bArc - rear - dRr;                                   // B3c: mm behind the DRAWN rear edge
    if (a < -HD.z || a > HD.w) return;                             // L2: from the head centre / past the end
    if (!orph) r2TailRiv(s, st, HD, vms, totMM, T.Vt, T.shrink, PP, PH, vph);
    float2 wh = r2TailProf(a, dot(bQ, bT) * PH.w, vph, PP, PH, 0.0);   // (selection only: the static profile)
    float w = wh.x, h = wh.y;
    if (w < 0.02 || bd > w + texMM) return;
    // B4g (docs/RAINFX_V2_TRAIL_REVIEW3.md section 78): ONE tail line per texel. A texel outside every tail used to go to the
    // tail with the nearest EDGE (-(d - w)): a broad stream / neck 1-2 mm away beat a thin rivulet 0.5 mm away, and as the
    // heads moved the owner of the texels around a thin tail flipped frame to frame -> its pieces blinked. Outside every
    // tail the nearest CENTRE LINE owns the texel now (a broad tail still owns the texels inside it: positive score).
    float sc = bd < w ? h * (1.0 - (bd / w) * (bd / w)) : -bd;
    if (sc > bestS) {
        bestS = sc;
        float aq = clamp(round((a + 8.0) / 64.0 * 4095.0), 0.0, 4095.0);
        res = float4(r2TailPackQ(bQ - pMM, 0.0), (float)tIdx + 4096.0 * aq, atan2(bT.y, bT.x), orph ? 2.0 : 1.0);
    }
}
float4 main(PS_IN pin) {
    int2 f = int2(pin.PosH.xy);
    float2 ttSize = floor(gR2FieldSize * 0.5);
    int2 tn = int2((uint2(gR2Cells) + 3u) >> 2);
    float2 totMM = gR2CellSizeMM * gR2Cells;
    float4 res = float4(0, 0, 0, 0);
    bool on = gR2TailOn > 0.5 && gR2BigOn > 0.5 && tn.x * tn.y <= 4096;
    bool oOn = on && 2 * tn.x <= (int)ttSize.x;                     // M1: orphan TP slots beside the tile slots
    if (f.y >= (int)ttSize.y) {
        // B3g TP rows: the constants of the tail of big-drop tile (f.x, f.y - raster rows)
        int2 tt = int2(f.x, f.y - (int)ttSize.y);
        if (oOn && tt.x >= tn.x && tt.x < 2 * tn.x && tt.y < tn.y) {
            // M1 (section 84): TP slot tile + tiles.x = the constants of the tile's headless tail
            float4 b = txR2Big.Load(int3(tt.x - tn.x, tt.y, 0));
            uint oi = (uint)(b.w - 1.0 + 0.5);
            int2 s = int2((int)(oi % (uint)max(gR2Cells.x, 1.0)), (int)(oi / (uint)max(gR2Cells.x, 1.0)));
            float4 st = txR2State.Load(int3(s, 0));
            float4 tl = r2Tail(s);
            R2Tail T = r2TailUnpack(tl);
            float ohw, orr;
            if (b.w > 0.5 && st.z <= 0 && r2TailOrphan(tl, ohw, orr) && T.L >= 0.05) {
                float4 PP, PH; float vph;
                float4 HD = r2TailOrphanTP(s, st, T, ohw, orr, totMM, PP, PH, vph);
                // the left water drains toward the old head at the film-law speed of its depth (F1 waves keep moving)
                float2 dT = length(T.q1) > 1e-4 ? -normalize(T.q1) : float2(0, 1);
                float2 tH = ((float2(s) + st.xy) * gR2CellSizeMM) / totMM;
                float vF = clamp(dot(r2FilmVelocity(tH, max(PH.y, 0.005)) * totMM, dT), 0.0, 150.0);
                if (HD.w >= 0.05) res = r2TailTPPack(PP, PH, vph, vF);
            }
        }
        if (on && all(tt < tn)) {
            float4 b = txR2Big.Load(int3(tt, 0));
            int2 s = int2(b.xy);
            float4 st = txR2State.Load(int3(s, 0));
            R2Tail T = r2TailUnpack(r2Tail(s));
            if (b.z > 0.5 && st.z > 0 && T.on && T.L >= 0.05) {
                float vms, dRr;
                float4 HD = r2TailHead(s, st, T, vms, dRr);
                float4 PP = float4(0, 0, 0, 0), PH = float4(0, 0, 0, 0); float vph = 0.0;
                r2TailRiv(s, st, HD, vms, totMM, T.Vt, T.shrink, PP, PH, vph);
                // F1 (section 74): the water of the rivulet runs toward the head at the film-law speed of its depth (air shear +
                // gravity, projected on the tail, toward the head), never faster than the head itself
                float2 dT = length(T.q1) > 1e-4 ? -normalize(T.q1) : float2(0, 1);      // tail -> head direction
                float2 tH = ((float2(s) + st.xy) * gR2CellSizeMM) / totMM;
                float vF = clamp(dot(r2FilmVelocity(tH, max(PH.y, 0.005)) * totMM, dT), 0.0, vms * 1000.0);
                if (HD.w >= 0.05) res = r2TailTPPack(PP, PH, vph, vF);
            }
        }
    }
    float2 t = (float2(f) + 0.5) / ttSize;
    if (f.y < (int)ttSize.y && on && r2Valid(t) > 0.5) {            // (no early return: FXC X4000 on main)
        float2 pMM = t * totMM;
        float texMM = max(totMM.x / ttSize.x, totMM.y / ttSize.y);
        int2 tc = int2((uint2)int2(t * gR2Cells) >> 2);
        float bestS = -1e9;
        uint cX = (uint)max(gR2Cells.x, 1.0);
        // B4j (docs/RAINFX_V2_TRAIL_REVIEW3.md section 82): the search window is +-R tiles around the texel (1 tile = 4 cells, about
        // 4.6 mm). R = 4 covered only 18.4-23 mm (Chebyshev, tile aligned): a texel farther from the head than that never found the
        // tail -> the far end of a long tail (r + L + neck up to about 29 mm) was cut along a tile edge (a straight line) and the cut
        // jumped one tile (4.6 mm) whenever the head crossed a tile row (game 2026-11-29: stair-step tail motion, flat cut ends).
        // R = 7 covers >= 32 mm (crumbs <= 24 mm + neck 4 + texel). Default 5 (user 2026-11-29: 5 already relieves it, 0.137 ms vs 0.206 at 7).
        uint sR = (uint)clamp(gR2TailSearch, 4.0, 8.0), sN = 2u * sR + 1u;
        [loop] for (uint it = 0u; it < sN * sN; ++it) {          // B3c: one flat loop over the tiles (FXC /O3 stack overflow on the nested pair)
            int tx = (int)(it % sN) - (int)sR, ty = (int)(it / sN) - (int)sR;
            int2 tt = tc + int2(tx, ty);
            if (any(tt < int2(0, 0)) || any(tt >= tn)) continue;
            float4 b = txR2Big.Load(int3(tt, 0));
            int tIdx = tt.x + tn.x * tt.y;
            if (b.z > 0.5) r2TTCand(int2(b.xy), false, tIdx, pMM, texMM, totMM, bestS, res);
            if (b.w > 0.5 && oOn) {                                     // M1 (section 84): the tile's headless tail
                uint oi = (uint)(b.w - 1.0 + 0.5);
                r2TTCand(int2((int)(oi % cX), (int)(oi / cX)), true, tIdx, pMM, texMM, totMM, bestS, res);
            }
        }
    }
    return res;
}
