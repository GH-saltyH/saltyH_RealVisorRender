// P1: drop cell update (birth + move + 5x5 gather/merge). Target: S_next (gR2Cells, RGBA32F).
// Reads txR2State = S_prev. Mass is conserved by the gather except edge exits,
// trail/evaporation losses and shed drops (see r2Predict).
// Output w = volume-weighted displacement of this step (cells), packed by r2PackMove,
// so the field pass can draw the swept segment without re-running r2Predict.

// rev40 r2FragX (fragment size law) lives in hazenuc.hlsl (included before this file; N1 uses it too)

float4 main(PS_IN pin) {
    // rev45: the target is twice the cell width; the second third writes the life cycle L of the same
    // cell (identical gather, so L follows the drop that wins the cell).
    int2 px = int2(pin.PosH.xy);
    // rev48-S1: cell widths [drop | life | shape | tail (B1)], same gather for all four
    int third = px.x >= 3 * (int)gR2Cells.x ? 3 : (px.x >= 2 * (int)gR2Cells.x ? 2 : (px.x >= (int)gR2Cells.x ? 1 : 0));
    bool lifeHalf = third == 1;
    int2 c = px - int2(third * (int)gR2Cells.x, 0);
    float4 shape = float4(0, 0, r2PackHarm(0, 0), 0);
    bool bigMoved = false;
    bool bigSplit = false;                        // rev48-S6c E8: the winner shed its tail this step
    R2ShapeAcc sacc = r2ShapeAccInit();           // rev48-S3: drops landing in one cell merge footprints
    int2 size = int2(gR2Cells);
    float4 life = float4(0, 0, 0, 0);
    float accV = 0, accW = 0;                     // rev48-S4b: accW = footprint-area weight (position, winner)
    float2 accP = float2(0, 0);
    float2 accD = float2(0, 0);
    float bigV = 0, seed = 0;          // shape seed follows the largest contributor
    float4 tailW = float4(0, 0, 0, 0);            // B1: the winner's tail, its old centre (cells) and this step's speed
    float tailBestL = 0.0;                                            // B4e: length of the tail chosen so far
    float2 tailOld = float2(0, 0);
    float tailV = 0.0;
    // rev48-S6c: [loop] -- with the E8 split in r2Predict the unrolled 5x5 body exceeded FXC's unroll limit (X3511)
    [loop] for (int y = -2; y <= 2; ++y) {
        [loop] for (int x = -2; x <= 2; ++x) {
            int2 s = c + int2(x, y);
            if (any(s < int2(0, 0)) || any(s >= size)) continue;
            float4 st = txR2State.Load(int3(s, 0));
            if (st.z <= 0) continue;
            float4 shs = r2Shape(s);
            // PERF-3: the prediction of source s was computed once by predict.hlsl (same function, same inputs)
            float4 pr0 = txR2Pred.Load(int3(s, 0));
            R2Move m;
            m.dest = pr0.xy; m.vol = pr0.z; m.alive = pr0.w > 0.5 ? 1.0 : 0.0; m.moved = max(pr0.w - 1.0, 0.0);
            m.life = txR2Pred.Load(int3(s + int2(size.x, 0), 0));
            float4 pr2 = txR2Pred.Load(int3(s + int2(2 * size.x, 0), 0));
            m.cDest = pr2.xy; m.cVol = pr2.z; m.cPhi = pr2.w;
            // rev48-S6c E8: the tail piece split off by source s lands here -> a resting drop (or it merges with
            // what is here); it is existing water: drawn at once, not swept back into its parent (life.w -5)
            if (m.cVol > 0 && all(int2(floor(m.cDest)) == c)) {
                float4 shC = r2ShapeMake(1.2, m.cPhi, 0.0, 0.0, 0.0, r2UnpackBF(shs.w).y);
                float waC = r2FootW(m.cVol, shC);
                accV += m.cVol;
                accW += waC;
                accP += (m.cDest - float2(c)) * waC;
                r2ShapeAccAdd(sacc, shC, m.cVol, (m.cDest - float2(c)) * gR2CellSizeMM);
                if (waC > bigV) {
                    bigV = waC; seed = fmod(r2UnpackSeed(st.w) + 17.0, R2_SEEDS);
                    float thP = atan2(-sin(m.cPhi), -cos(m.cPhi));   // direction to the parent (visor neck)
                    life = float4(0, 0, 0, -5.0 + 0.1 * thP / 3.14159265);
                    shape = shC; bigMoved = false; bigSplit = false;
                    if (tailBestL <= 0.0) { tailW = float4(0, 0, 0, 0); tailOld = m.cDest; tailV = 0.0; }   // B1: a split piece has no
                                                                  // tail (B4e: it no longer erases a tailed drop's tail)
                }
            }
            if (m.alive < 0.5) continue;
            if (any(int2(floor(m.dest)) != c)) continue;
            float wa = r2FootW(m.vol, shs);
            float4 tlS = r2Tail(s);                                       // B4a: the source's tail water travels with it
            accV += m.vol + r2TailVt(tlS);
            // B4e (section 66): the tail goes with the drop that HAS the longest one (was: the widest footprint -- a flat splat or
            // a merged pinned drop took the cell and the running drop's tail vanished, regrown next frame on a new path)
            float tLen = r2TailUnpack(tlS).L;
            if (tLen > tailBestL || (tailBestL <= 0.0 && wa > bigV)) {
                tailBestL = tLen;
                tailW = tlS;
                tailOld = float2(s) + st.xy;
                tailV = length((m.dest - tailOld) * gR2CellSizeMM) * 1e-3 / max(gR2Dt, 1e-5);   // m/s, this substep
            }
            accW += wa;
            accP += (m.dest - float2(c)) * wa;
            r2ShapeAccAdd(sacc, shs, m.vol, (m.dest - float2(c)) * gR2CellSizeMM);
            accD += (m.dest - (float2(s) + st.xy)) * m.vol;
            if (gR2Sub > 1.5) accD += r2UnpackMove(st.w) * m.vol;   // accumulate within the frame
            if (wa > bigV) {
                bigV = wa; seed = r2UnpackSeed(st.w); life = m.life; shape = shs; bigMoved = m.moved > 1e-3; bigSplit = m.cVol > 0;

            }
        }
    }
    if (third == 2 && accV > 0) shape = r2ShapeCompose(sacc, bigMoved);   // rev48-S4: moving head keeps its shape
    // rev48-S6c E8: a parent that shed its tail is shorter (e x 0.55) and straight (the hook / bow went with it)
    if (third == 2 && bigSplit) shape = float4(shape.xy * 0.55, shape.z, r2PackBF(0.0, r2UnpackBF(shape.w).y));
    float2 p = accW > 0 ? accP / accW : float2(0.5, 0.5);
    float2 disp = accV > 0 ? accD / accV : float2(0, 0);

    float2 t = (float2(c) + 0.5) / gR2Cells;
    float wetB = third >= 2 ? r2Wet(txR2Field.SampleLevel(samLinearClamp, t, 0)) : 0.0;   // rev48-S4 shape births / equilibrium
    if (third == 2) r2CoatSet(t, txR2Field.SampleLevel(samLinearClamp, t, 0));            // S-fix: coat state for the rim angle (f)
    float3 gI = third == 2 ? r2GravInfo(t) : float3(0, 1, 0);                              // rev48-S5 E7 sag target
    // rev44 COUPLED IMPACT EVENTS (rev43 sprint recording: ~2.7 drops appeared and ~2.7 vanished per
    // frame in a 900 x 300 px sky crop, at unrelated places -> 'ticking'). rev22-43 cleared small
    // drops and placed fragments by two independent per-cell random draws, so a drop vanished with no
    // visible cause and another popped up elsewhere. Now an impact is ONE event at an impact point
    // (hash of the impact cell and the substep); every cell inside its lamella (radius Rs, splashing
    // impacts K > K0) loses its small drop AND may receive one of that impact's fragments -- a local
    // splash replaces a patch of drops at once, cause and effect together. Expected rates equal the
    // rev41 rates (fragments per covered cell = min(nFrag, fragMax) / covered cells).
    // Fragments below the smallest stable radius are not born (rev43: they lived exactly one frame).
    // rev48-U1 ONE RAINDROP = ONE EVENT (docs/RAINFX_V2_UNIFIED_IMPACT_PLAN.md): the impacts of this frame come from the
    // registry (lam.hlsl), same hash as the field / visor. A dry landing is the raindrop itself: its stuck share
    // fRes (R2: Bird oblique halves, deposition = whole drop) of the raindrop volume pi d^3 / 6 is born as ONE splat drop at the impact point (S2'
    // spread f0 -> recoil = the lamella and its residual, one entity, no pop); the splashed rest throws satellites
    // (half of it, rim / downstream fan) and leaves as spray / haze. Landing on fed or connected sheet water: the field
    // takes it. Landing on a drop: merges with it (+ push). Once per frame (the registry is per frame).
    if (third != 3 && gR2ImpactRate > 0 && r2Valid(t) > 0.5 && gR2Sub < 1.5) {
        float cellMM2 = gR2CellSizeMM.x * gR2CellSizeMM.y;
        float exposure = r2Exposure(t);
        uint seed0 = (uint)gR2Frame * 8u + 1u;
        float4 ig = r2ImpactGeom(t);                    // rev48-S2 oblique impact (Vt direction, aspect)
        float sqA = sqrt(ig.z);
        float bestV = 0.0, bestK = 1.0, bestD = 0.0, bestVI = 0.5;
        bool bestWhole = false;
        bool swept = false;
        float2 bestP = float2(0.5, 0.5);
        [loop] for (int ey = -2; ey <= 2; ++ey) {
            [loop] for (int ex = -2; ex <= 2; ++ex) {
                int2 e = c + int2(ex, ey);
                if (any(e < int2(0, 0)) || any(e >= int2(gR2Cells))) continue;
                float encI = txR2Lam.Load(int3(e, 0)).x;
                R2Impact im;
                if (!r2ImpactAt(e, encI, im) || floor(encI) - 1.0 != gR2Frame) continue;
                float d = im.d;
                R2Outcome oc = r2ImpactOutcome(d, exposure, ig);          // R2 / R4 (common, shared with the field F-layer)
                float vImpD = oc.vImp, We = oc.We, Re = oc.Re, K = oc.K, Kdn = oc.Kdn, Kup = oc.Kup;
                float lDn = oc.lDn, lUp = oc.lUp, fRes = oc.fRes, Rs = oc.Rs;
                float2 dm = (float2(c) + 0.5 - im.ip) * gR2CellSizeMM;
                float2 dl = float2(dot(dm, ig.xy) - gR2ShpLamShift * Rs * (ig.z - 1.0), dot(dm, float2(-ig.y, ig.x)));
                dl *= float2(1.0 / sqA, sqA);
                bool impactCell = all(int2(floor(im.ip)) == c);
                if (!impactCell && dot(dl, dl) > Rs * Rs) continue;                 // lamella misses c
                float dmA = dot(dm, ig.xy);
                float Kside = dmA >= 0.0 ? Kdn : Kup;                                // R2: this cell's half of the lamella
                if (Kside > gR2SplashK0 && accV > 0 && r2RadiusMM(accV) < gR2ClearMaxMM && !impactCell
                    && r2Rand(uint3(c.x, c.y, im.sk + 4242u)) < gR2ClearK) {
                    swept = true;                                                    // swept by the splash
                }
                if (impactCell) {
                    // the raindrop itself: its stuck share, one splat drop at the impact point
                    // rev48-F6 (F5 review: every landing stamped a CLUSTER -- F1 spread a sub-fineRMM residue as fine water over
                    // a 1-cell disc, drawn as several micro-grid droplets): a raindrop's residue is one drop where it hit
                    // (F9: the fine layer is gone)
                    // SZ2 (2026-11-06, SZ1 review: a hard size cap / a fixed residue share gives one uniform size -- the reference
                    // shows a SHAPE: small most common, large ever rarer). Deposition (no half splashes) keeps the whole raindrop.
                    // A splashing raindrop keeps at most its stuck share fRes (Bird halves, resA = the film share) and that share
                    // breaks with the receding lamella: the piece left at the impact point follows the ONE fragment size law of
                    // the satellites (d (K0/K)^resB x X, pdf(X) ~ X^-(1+fragA), reference counts x0.7 per 1.5x bin), so most
                    // residues are small and a large one is rare, never a fixed ceiling. Same draw in all three thirds.
                    float bv = fRes * 0.5235988 * d * d * d;
                    if (lDn + lUp > 0.0) {
                        float dC = d * pow(saturate(gR2SplashK0 / max(K, 1e-3)), gR2ResB)
                                 * r2FragX(r2Rand(uint3(c.y, c.x, im.sk + 3131u)));
                        bv = min(0.5235988 * dC * dC * dC, bv);
                    }
                    if (r2RadiusMM(bv) >= gR2MinRadiusMM && bv > bestV) {   // F6: the raindrop's residue is ONE drop at any size
                        bestV = bv; bestK = K / max(gR2SplashK0, 1e-3); bestWhole = true; bestD = d; bestVI = vImpD;
                        bestP = saturate(im.ip - float2(c));
                    }
                    continue;
                }
                if (Kside <= gR2SplashK0) continue;                                  // R2: this half does not splash
                // R2 satellites: half of this half's splashed water, in fragments of the size law (dRes = d (K0/K_side)^resB),
                // detached from the RIM of the splashing half (ring 0.75-1.1 Rs; corona / prompt splash leave the lamella edge)
                float krS = gR2SplashK0 / Kside;
                float dRes = d * pow(abs(krS), gR2ResB);
                float lS = dmA >= 0.0 ? lDn : lUp;
                float nFrag = 0.25 * lS * pow(d / max(dRes, 1e-3), 3.0) / max(gR2FragM3, 1e-3);   // 0.5 half x 0.5 satellites
                // the rim is only reachable within the +-2 cell impact gather: a wider lamella (Laan: 8 mm at 120 km/h) puts
                // its satellites on the reachable ring (they fly off the rim; most land inside it)
                float Rr = min(Rs, 1.9 * gR2CellMM);
                float rr = length(dl) / max(Rr, 1e-3);
                float ringW = smoothstep(0.55, 0.8, rr) * (1.0 - smoothstep(1.0, 1.2, rr));
                float nRim = max(0.5 * 3.14159265 * 2.0 * Rr * 0.4 * Rr / cellMM2, 1.0);         // cells on the half ring
                float pf = min(nFrag, gR2FragMax) / nRim * ringW;
                uint k = im.sk + 505u + (uint)(ex + 2) * 5u + (uint)(ey + 2);
                float dF = min(dRes * r2FragX(r2Rand(uint3(c.y, c.x, k + 606u))), 0.7 * d);
                if (r2Rand(uint3(c.x, c.y, k)) >= pf || r2RadiusMM(0.5235988 * dF * dF * dF) < max(gR2MinRadiusMM, gR2FineRMM)) continue;   // F9: sub-entity satellites leave as mist
                float bv = 0.5235988 * dF * dF * dF;
                if (bv > bestV && !bestWhole) {
                    bestV = bv; bestK = K / max(gR2SplashK0, 1e-3);
                    bestP = float2(r2Rand(uint3(c.x, c.y, k + 202u)), r2Rand(uint3(c.x, c.y, k + 303u)));
                }
            }
        }
        // M1b birth cap removed (M3, 2026-11-06): capping every newborn at the aerodynamic limit made one uniform top size;
        // the residue size now follows the fragment law (SZ2) and a drop above We_c sheds pieces once it runs (r2Predict M3)
        // rev45: a swept drop is replaced by the splash fragment when one lands here (one event), else
        // it fades out over gR2FadeTime instead of vanishing (rev22-44 deleted it at once).
        // rev47b IMPACT MERGE (rev47 review): an impact on a small drop mostly merges with it; a share
        // gR2ImpactLoss splashes off (rev44-47 removed the whole drop -> water lost with every impact).
        // Only a drop left below the stable size fades out.
        if (swept) {
            float left = accV * (1.0 - gR2ImpactLoss);
            if (r2RadiusMM(left + bestV) < gR2MinRadiusMM) {
                if (life.z <= 0 && life.y <= 0) life.z = gR2FadeTime;
            } else {
                accV = left;
            }
        }
        if (bestV > 0) {
            p = (p * accV + bestP * bestV) / (accV + bestV);
            if (bestV > accV) {
                seed = floor(r2Rand(uint3((uint)c.x, (uint)c.y, seed0 + 404u)) * R2_SEEDS);
                life = float4(0, 0, 0, 0);                                         // newborn: grows in
                // rev48-S2' SPREAD: the newborn is first a thin splat f0 x its final radius (normal Weber number
                // We_n = rho Vn^2 d / gamma, f0 1.8-3.2 with spread), recoiling in the visor as
                // f(age) = fS + (f0 - fS) exp(-age / tau), tau = r2SplatTau (R1). life.w = -(10 + f0) marks it (flight unused).
                // rev48-U2 (U1 review: no visible splat at rest, f0 ~ 1.8): the lamella spreads with the TOTAL impact
                // speed and the raindrop's own diameter (an oblique drop spreads as an elongated sheet, Vt stretches
                // it -- r2ShapeImpact; Yeh 2013 / Almohammadi 2017: beta_max ~ We^1/4 of the full velocity on
                // inclined walls). U1 used the normal speed of the stuck residue's size -> f0 pinned at the minimum.
                float weN = 1000.0 * bestVI * bestVI * (1e-3 * (bestWhole ? bestD : 2.0 * r2RadiusMM(bestV))) / 0.072;
                float f0 = clamp(gR2ShpSpreadMin + 0.45 * log2(max(weN / 30.0, 1.0)) * 0.5
                                 + 0.4 * r2Rand(uint3((uint)c.y, (uint)c.x, seed0 + 4141u)), gR2ShpSpreadMin, gR2ShpSpreadMax);
                // rev48-G B-2: only the raindrop itself spreads as a lamella (splat f0 + recoil, torn rims); a
                // secondary drop of a splash is born compact (S2' gave every satellite the f0 3.2 splat -> rings
                // of C-shaped splats at speed, the 'firework' of the rev48 review)
                if (bestWhole) {
                    life.w = -(10.0 + f0);
                    shape = r2ShapeImpact(uint2(c), seed0 + 4040u, r2RadiusMM(bestV), t, ig, wetB, f0, bestK);   // rev48-S4 arrest
                } else {
                    shape = r2ShapeImpact(uint2(c), seed0 + 4040u, r2RadiusMM(bestV), t, ig, wetB, 1.0, 1.0);
                    life.w = -7.0;                                  // R2b: splash satellite (review highlight only)
                }
            }
            // rev48-S2 skid (newborn) / rev48-S2' PUSH (merged into an existing drop): the tangential impact
            // momentum moves the drop by its mass share; the kinetic pinning (pinKinetic) of a pushed drop near
            // its threshold then lets it run on -- the reference's 'drop pushed off by an impact'.
            float vSk = min(gR2ShpSkidK * ig.w * gR2SpeedRel / sqrt(1.0 + ig.w * ig.w), gR2ShpSkidMax);
            float share = bestV / (accV + bestV);
            // rev48-U2: a NEWBORN splat does not skid (U1 review: 'bouncing' at speed) -- it sticks and recoils
            // (r2Predict ramp); only a drop that is hit is pushed.
            if (bestV > accV) vSk = 0.0;
            disp = (bestV > accV ? float2(0, 0) : disp) + ig.xy * (vSk * share * 1000.0 * gR2Dt) / gR2CellSizeMM;
            accV += bestV;
        }
    }
    // rev47j DEWETTING + PEARLING (docs/RAINFX_V2_REV47J_REVIEW.md, mass-conserving): once per frame
    //  - a thin film on the partially wetting visor gathers into a bead: an event cell whose mean film depth
    //    is >= gR2FilmBeadMM turns all of it (depth x cell area) into a drop, or feeds the drop already there;
    //  - a rivulet section beads up (Plateau-Rayleigh): an event cell turns the rivulet section whose centre
    //    line runs through it ((4/3) h0 hw x cell length, h0 >= gR2PearlMM) into a bead ON the line.
    // The field pass removes exactly that water (same hash of cell and frame, same F_prev / TG_prev).
    if (third != 3 && gR2Sub < 1.5 && r2Valid(t) > 0.5) {
        float vBead = 0;
        bool pearlB = false;                                                   // review marker: -2 = trail pearl
        float2 pBead = float2(r2Rand(uint3((uint)c.x, (uint)c.y, (uint)gR2Frame * 8u + 9003u)),
                              r2Rand(uint3((uint)c.y, (uint)c.x, (uint)gR2Frame * 8u + 9004u)));
        float vCapF;
        if (gR2FilmOn > 0.5) {
            // FILM S2-2: a film body shrunk into this cell (none in the 8 around) becomes one cap at its centroid (field: same test)
            if (r2FilmCapCell(c, vCapF)) { vBead += vCapF; pBead = r2CellFilmCentroid(c, pBead); }
        } else if (r2DewetEvent(c)) {
            float hC = r2CellFilmMM(c);
            if (r2DewetFilmOK(hC, c)) {
                vBead += hC * gR2CellSizeMM.x * gR2CellSizeMM.y;
            }
        }
        // (B5, docs/RAINFX_V2_TRAIL_REVIEW3.md section 71: the trail-line pearl / mobile-bead births are retired with the trail pass)
        bool patchBead = false;                                  // FILM S2-0: patch beads (bead.hlsl) removed
        if (vBead > 0) {
            if (accV > 0) {
                accV += vBead;
            } else if (r2RadiusMM(vBead) >= gR2MinRadiusMM) {
                accV = vBead;
                p = pBead;
                seed = floor(r2Rand(uint3((uint)c.x, (uint)c.y, (uint)gR2Frame * 8u + 9005u)) * R2_SEEDS);
                shape = r2ShapeBirth(uint2(c), (uint)gR2Frame * 8u + 9100u, r2RadiusMM(vBead), t, wetB);
                disp = float2(0, 0);
                life = float4(patchBead ? gR2GrowTime : 0.0, 0, 0, pearlB ? -2.0 : -3.0);   // W1t: no grow-in for patch water; -3 = born from
                                                                          // field water (dewet / pearl / patch), not an impact (review marker, FW1)
            }
        }
    }
    // S1b SPRAY DEPOSITION (docs/RAINFX_V2_SPRAY_RAIN_REF.md section 9; S1 review: a uniform reservoir crossed its nucleation
    // threshold in every empty cell in the same frame -> equal drops at equal spacing, which then only grew in place).
    // Road spray arrives as DISCRETE droplets of a broad size distribution (lognormal, number median sprayDiamMM, sigma_g
    // sprayDsdSigma): the visible ones (cap radius >= minRadiusMM) land one by one at random times / places (Poisson per cell
    // and frame) -- a new drop in an empty cell, a merge (mass-weighted centre shift) on an existing one; the merge pass
    // then joins drops that touch. Only the SUB-visible share goes to field G, which existing / new drops take up
    // (no threshold births: they made the lattice). Last substep, once per frame; the field clears G where S_next has a drop.
    // SP1 (section 17): a spray droplet lands with the same impact outcome as a raindrop (Mundo K at the spray impact speed
    // = SpeedRel x sprayVRelK x exposure): it keeps at most its stuck share fRes (resA) and the piece left is d (K0/K)^resB X
    // (one fragment law). A piece below the drawn size is haze (Lua puts its expectation into G); the splashed rest leaves.
    // H1: the haze G a drop takes up is the water under its swept contact disc (r2SweepFrac, same function as the field).
    // N2: + the wipe halo; N3: texels below gR2HazeMinMM are skipped here AND in the haze pass (same set).
    if (third != 3 && gR2Sub > gR2SubN - 0.5 && r2Valid(t) > 0.5) {
        float lamS = gR2SprayFineOn > 0.5 ? gR2SprayVisRate * r2Exposure(t) * gR2Exposure * gR2CellSizeMM.x * gR2CellSizeMM.y * gR2SimDt : 0.0;
        uint ks = (uint)gR2Frame * 8u + 9301u;
        if (lamS > 0 && r2Rand(uint3((uint)c.x, (uint)c.y, ks)) < 1.0 - exp(-lamS)) {
            float u0 = 1.0 / (1.0 + exp(-1.702 * gR2SprayZmin));                     // Phi(zmin), logistic approximation
            float u = lerp(u0, 0.99995, r2Rand(uint3((uint)c.y, (uint)c.x, ks + 1u)));
            float z = log(u / (1.0 - u)) / 1.702;
            float dS = min(exp(gR2SprayLnDn + gR2SprayS * z), gR2SprayDMaxMM);
            float vS = 0.5235988 * dS * dS * dS;
            float vI = max(gR2SpeedRel * gR2SprayVRelK * r2Exposure(t), 0.3);          // SP1 impact speed (m/s)
            float KS = sqrt(13.8889 * vI * vI * dS) * pow(max(1000.0 * vI * dS, 1e-3), 0.25);
            if (KS > gR2SplashK0) {
                float krS = gR2SplashK0 / KS;
                float dC = dS * pow(abs(krS), gR2ResB) * r2FragX(r2Rand(uint3((uint)c.x, (uint)c.y, ks + 6u)));   // FXC X3571
                vS = min(0.5235988 * dC * dC * dC, max(pow(abs(krS), gR2ResA), gR2StickMin) * vS);   // S1 floor
            }
            if (r2RadiusMM(vS) >= max(gR2MinRadiusMM, gR2MicroSplitMM)) {   // H3-3: smaller pieces are atlas water (haze G_c)
                float2 pE = float2(r2Rand(uint3((uint)c.x, (uint)c.y, ks + 2u)), r2Rand(uint3((uint)c.y, (uint)c.x, ks + 3u)));
                if (accV > 0) {
                    p = (p * accV + pE * vS) / (accV + vS);                           // coalescence: the centre moves
                    accV += vS;
                } else {
                    accV = vS;
                    p = pE;
                    seed = floor(r2Rand(uint3((uint)c.x, (uint)c.y, ks + 4u)) * R2_SEEDS);
                    shape = r2ShapeBirth(uint2(c), ks + 5u, r2RadiusMM(vS), t, wetB);
                    disp = float2(0, 0);
                    life = float4(0, 0, 0, -8.0);                                    // grows in; -8 = spray impact (review marker)
                }
            }
        }
        // H1b / N1: haze above the breath-figure saturation coalesces into a drawn drop on a defect site (hazenuc.hlsl;
        // the haze pass removes the same water through the hzm ratio). Before the take-up below: a drop born here sweeps
        // its disc in the haze pass this frame (S_next) and so takes up the same water here.
        {
            float4 nz = r2HazeNucleus(c);
            float vB = nz.x;
            if (vB > 0.0) {
                uint kn = (uint)gR2Frame * 8u + 9611u;
                float2 pN = nz.zw;
                if (accV > 0) {
                    p = (p * accV + pN * vB) / (accV + vB);
                    accV += vB;
                } else {
                    accV = vB;
                    p = pN;
                    seed = floor(r2Rand(uint3((uint)c.x, (uint)c.y, kn + 2u)) * R2_SEEDS);
                    shape = r2ShapeBirth(uint2(c), kn + 3u, r2RadiusMM(vB), t, wetB);
                    disp = float2(0, 0);
                    life = float4(0, 0, 0, -4.0);                                     // grows in; -4 = haze coalescence (marker)
                }
            }
        }
        if (accV > 0 && third == 0) {                                                // N2b: only the drop third needs vG
            // H1c: haze under the drop's swept disc this frame, on the haze grid (2x field) -- the texels of the 5x5-cell
            // window the haze pass gathers from; the haze pass removes the same water (r2SweepFrac, same S_next geometry)
            float2 bC = float2(c) + min(saturate(p), 0.9995);
            float2 mvC = r2UnpackMove(r2PackMove(disp, seed));
            float rS = r2RadiusMM(accV);
            float2 texC = gR2HazeSize / gR2Cells;                                     // haze texels per cell
            float rH = r2HaloOut(rS);                                                 // N2: the wipe halo reach
            float2 lo = (min(bC, bC - mvC) - rH / gR2CellSizeMM) * texC;
            float2 hi = (max(bC, bC - mvC) + rH / gR2CellSizeMM) * texC;
            int2 f0 = max(int2(floor(lo)), max((c - 2) * int2(texC), int2(0, 0)));
            int2 f1 = min(int2(floor(hi)), min((c + 3) * int2(texC) - 1, int2(gR2HazeSize) - 1));
            float2 texMM2 = gR2CellSizeMM / texC;
            float vG = 0;
            [loop] for (int fy = f0.y; fy <= f1.y; ++fy) {
                [loop] for (int fx = f0.x; fx <= f1.x; ++fx) {
                    float2 g2 = max(txR2Haze.Load(int3(fx, fy, 0)).rg, 0.0);   // H3-3: fine + coarse
                    float g = g2.x + g2.y;
                    if (g * gR2FineMaxMM > gR2HazeMinMM) vG += g * r2SweepFrac(int2(fx, fy), gR2HazeSize, bC, mvC, rS);
                }
            }
            // T1 (H3 spec 8m): the haze pass removes the WHOLE path (substep wipe mask); this window sees only the part of a
            // long path within +-2 cells -> scale by (full / seen) swept length (mass of the haze water, << the drop)
            float2 wLo = float2(c - 2), wHi = float2(c + 3);
            float2 pA = bC - mvC, dAB = mvC;
            float u0 = 0.0, u1 = 1.0;
            [unroll] for (int ax = 0; ax < 2; ++ax) {
                if (abs(dAB[ax]) > 1e-6) {
                    float v0 = (wLo[ax] - pA[ax]) / dAB[ax], v1 = (wHi[ax] - pA[ax]) / dAB[ax];
                    u0 = max(u0, min(v0, v1)); u1 = min(u1, max(v0, v1));
                }
            }
            float lenF = length(mvC * gR2CellSizeMM);
            float lenIn = max(u1 - u0, 0.0) * lenF;
            vG *= (lenF + 2.0 * rH) / max(lenIn + 2.0 * rH, 1e-4);
            accV += vG * gR2FineMaxMM * texMM2.x * texMM2.y;                          // micro droplets join the drop
        }
    }
    // rev48-F9: F1 fine coalescence removed with the fine layer (it made drops out of the fine water G)
    // Excess beyond the largest stable cap runs off (keeps one-drop-per-cell bounded).
    float vMax = gR2ShapeK * gR2MaxRadiusMM * gR2MaxRadiusMM * gR2MaxRadiusMM;
    if (!(gR2FilmOn > 0.5 && gR2Spill > 0.5)) accV = min(accV, vMax);   // R1: with the film on the excess spills (field), not lost
    // rev41: clamp, not scale. rev1-rev40 wrote saturate(p) * 0.999: every substep moved every drop
    // 0.1 % of its in-cell position toward the cell origin (-u, -v) -> the slow drift of resting drops
    // toward one offset that the user saw since the first v2 build (~1 mm over a few seconds).
    if (accV <= 0) life = float4(0, 0, 0, 0);
    // B4a (docs/RAINFX_V2_TRAIL_REVIEW3.md section 63): the winner's tail update runs in EVERY quarter (same inputs -> same result):
    // quarter 3 stores it, the others split the gathered TOTAL water into head (S z) + tail water (Vt in the tail state).
    float4 tailN = float4(0, 0, 0, 0);
    if (accV > 0 && bigV > 0) {
        float2 hNew = float2(c) + min(saturate(p), 0.9995);
        float wetT = r2Wet(txR2Field.SampleLevel(samLinearClamp, t, 0));
        r2CoatSet(hNew / gR2Cells, txR2Field.SampleLevel(samLinearClamp, hNew / gR2Cells, 0));   // B1d: coat state at the head
        tailN = r2TailUpdate(tailW, (tailOld - hNew) * gR2CellSizeMM, r2RadiusMM(accV), tailV,
                             hNew / gR2Cells, gR2Dt, wetT, r2HazePhiAround(hNew / gR2Cells, r2RadiusMM(accV)), accV);
        if (third == 2) r2CoatSet(t, txR2Field.SampleLevel(samLinearClamp, t, 0));            // back to the cell's coat (shape)
    }
    float accH = max(accV - r2TailVt(tailN), 0.0);                   // head water
    // M1 ORPHAN TAIL (docs/RAINFX_V2_TRAIL_REVIEW3.md section 84; made by merge.hlsl): an empty cell holding a headless tail lets it
    // recede toward its old head over tailTau (its water already went into the merged drop) and keeps the old centre (the path's
    // origin). A drop arriving here replaces it (that cell then has a winner of its own).
    float2 pOut = min(saturate(p), 0.9995);
    if (accV <= 0 && (third == 0 || third == 3)) {
        float4 tlC = r2Tail(c);
        float ohw, orr;
        float4 stC = txR2State.Load(int3(c, 0));
        if (stC.z <= 0 && r2TailOrphan(tlC, ohw, orr)) {
            R2Tail T = r2TailUnpack(tlC);
            T.L *= exp(-gR2Dt / max(gR2TailTau, 1e-3));
            if (T.L >= 0.05) { tailN = r2TailPackOrphan(T, ohw, orr); pOut = stC.xy; }
        }
    }
    // single exit (FXC X4000 with the rev48 third-section early return)
    float4 res = lifeHalf ? life : float4(pOut, accH, r2PackMove(disp, seed));
    if (third == 2) {
        // rev48-S4: motion morph from this step's displacement; pinned shapes are held (arrested splats keep
        // their state -- the S2 recoil flag is gone, the visor recoil f0 -> f is purely visual)
        float2 dMM = disp * gR2CellSizeMM;
        float vms = length(dMM) * 1e-3 / max(gR2Dt * max(gR2Sub, 1.0), 1e-5);
        bool mov = vms > 2e-3 && !(life.w < -9.5 && life.x < 0.3);   // a fresh splat's skid does not erase its arrest
        float rNow = r2RadiusMM(accH);                                // B4a: the head's own radius
        float3 aI = accV > 0 ? r2AirTopInfo((float2(c) + p) / gR2Cells, rNow) : float3(1, 0, 0);   // rev48-S5 E6
        res = accV > 0 ? r2ShapeRelax(shape, rNow, mov, gR2Dt, dMM, vms, r2PinAt(t), wetB, gI, aI)
                       : float4(0, 0, r2PackHarm(0, 0), 0);
    }
    if (third == 3) {
        // B1 (docs/RAINFX_V2_TRAIL_REVIEW3.md section 11.2): the winner's tail stays where it lies on the visor and is re-laid on
        // the path behind the new centre. The quarter skips the impact / bead / spray / haze births (a cell they create anew
        // has no winner here -> no tail; one they merge into keeps the winner's tail, centre = the gathered one).
        res = tailN;                                                  // B4a: computed above for every quarter
    }
    return res;
}
