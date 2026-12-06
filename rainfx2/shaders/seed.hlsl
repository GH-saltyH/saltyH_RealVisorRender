// Physics test (rev7): replaces the cell state with a "drop ladder" — one drop every
// 6 cells in both directions, radius rising from gR2LadderMinMM (left, u = 0) to
// gR2LadderMaxMM (right, u = 1) in 8 bands. With rain frozen this shows directly
// which sizes stay pinned and which slide (and where) under the current gravity,
// car acceleration and airflow. Target: S (gR2Cells, RGBA32F).

float4 main(PS_IN pin) {
    int2 c = int2(pin.PosH.xy);
    // rev45: right half = life cycle; static test drops are fully grown (age 10 s)
    if (c.x >= 3 * (int)gR2Cells.x) return float4(0, 0, 0, 0);   // B1: tail quarter (static test drops: no tail)
    bool shapeThird = c.x >= 2 * (int)gR2Cells.x;   // rev48-S1: shape third, same drop as the left third
    if (shapeThird) c.x -= 2 * (int)gR2Cells.x;
    else if (c.x >= (int)gR2Cells.x) return float4(10, 0, 0, 0);
    uint2 u = uint2(c);
    float2 t = (float2(c) + 0.5) / gR2Cells;
    float4 none = float4(0.4995, 0.4995, 0, r2PackMove(float2(0, 0), 0));
    // rev23 look lab (docs/RAINFX_V2_DROP_PIPELINE_PLAN.md step 1): a static drop set with the
    // reference size distribution (counts x0.7 per 1.5x size bin -> pdf ~ r^-1.88), random
    // position, seed and occupancy. Nothing moves; only the look is judged.
    float4 res = none;                              // single exit (FXC X4000)
    uint k = (uint)gR2Frame;
    bool valid = r2Valid(t) > 0.5;
    if (gR2SeedMode > 0.5) {
        if (valid && r2Rand(uint3(u.x, u.y, k * 5u + 1u)) <= gR2LabOcc) {
            // inverse CDF of pdf ~ r^-(1+a): r = (lo + (hi - lo) x)^(-1/a), via exp2/log2 (r > 0)
            float a = 0.88;
            float lo = exp2(-a * log2(max(gR2LabRMinMM, 1e-3)));
            float hi = exp2(-a * log2(max(gR2LabRMaxMM, 1e-3)));
            float x = lerp(lo, hi, r2Rand(uint3(u.x, u.y, k * 5u + 2u)));
            float rr = exp2(-log2(max(x, 1e-6)) / a);
            float2 q = float2(r2Rand(uint3(u.x, u.y, k * 5u + 3u)), r2Rand(uint3(u.x, u.y, k * 5u + 4u))) * 0.999;
            float sd = floor(r2Rand(uint3(u.y, u.x, k * 5u + 5u)) * R2_SEEDS);
            res = float4(q, gR2ShapeK * rr * rr * rr, r2PackMove(float2(0, 0), sd));
            if (shapeThird) res = r2ShapeBirth(u, k * 5u + 77u, rr, t, 0.0);
        }
    } else if (gR2SeedMode < -0.5) {
        // B4g (section 78) TAIL MERGE TEST: lanes every 12 cells; in each a large drop (ladder max radius, it runs) with medium drops
        // (0.6 x) 5 and 10 cells above and below it on the same lane -- whichever way the visor's gravity / air drives it, the
        // runner meets a resting drop with its tail grown (debug 1: tail centre line; debug 12: tail raster owner)
        uint ly = u.y % 40u;
        bool lane = u.x % 12u == 6u && valid;
        if (lane && ly == 20u) res = float4(0.5, 0.5, gR2ShapeK * gR2LadderMaxMM * gR2LadderMaxMM * gR2LadderMaxMM, r2PackMove(float2(0, 0), (float)(u.x % 64u)));
        float rm = 0.6 * gR2LadderMaxMM;
        if (lane && (ly == 10u || ly == 15u || ly == 25u || ly == 30u)) res = float4(0.5, 0.5, gR2ShapeK * rm * rm * rm, r2PackMove(float2(0, 0), (float)((u.y + 7u) % 64u)));
    } else if (u.x % 6u == 3u && u.y % 6u == 3u && valid) {
        float band = floor(saturate(t.x) * 8.0) / 7.0;
        float r = lerp(gR2LadderMinMM, gR2LadderMaxMM, saturate(band));
        res = float4(0.5, 0.5, gR2ShapeK * r * r * r, r2PackMove(float2(0, 0), (float)((u.y / 6u) % 64u)));
    }
    if (shapeThird && res.z <= 0) res = float4(0, 0, r2PackHarm(0, 0), 0);
    else if (shapeThird && gR2SeedMode < 0.5) res = float4(0, 0, r2PackHarm(0, 0), 0);   // ladder: round
    return res;
}
