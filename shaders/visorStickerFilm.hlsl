// Section 266b: the clear tear-off tabs at the visor pivots (GLASS_STICKER_MRR), seen from outside and in the car mirrors.
// 266c: the same pass draws GLASS_COAT_MRR (the tear-off sheet over the whole visor): one film look for both. Mask G = the
// printed logo on the sheet. 266d: the logo is engraved (clearer than the slightly hazy film around it, not white ink);
// mask B = shown: the sheet's edge zones only (where the KN5 normal is bumpy), the centre stays clean unless the adhesion
// option fills it with txFilmPattern (266e: a hand-made map in the MRR UV square, sampled as is: dark centre with round
// pressed spots and tension streaks; brighter = lifted film -> a faint air-gap reflection + haze, x gFilmAdh).
// The KN5 paints them white at alpha ~0.3 on an additive material: an opaque-looking matte white over the band. A real tab is
// a thin clear PET film: it passes almost everything, reflects like glass (Fresnel), its slightly wavy surface makes the
// reflections and light glints ripple, and its cut edge catches light as a thin bright line.
// Coverage: texture/GLASS/MRR/sticker_film_mask.png (KN5 diffuse alpha / its 95th percentile). The native diffuse gets
// alpha 0 under MRR clean, so only this pass shows. Premultiplied: dst x (1 - a) + rgb.
// 266h: COAT maps are user-baked in the COAT_MRR UV (mask G = engraved print, txFilmPattern = adhesion, txFilmNormal =
// the sheet's normal map: tension creases at the tabs). No tangents in the template: a cotangent frame from screen
// derivatives (PosC, Tex) carries the tangent-space normal.
// Textures: txFilmMask (t0), txFilmPattern (t1), txFilmNormal (t2); the template cubemap (t13) and txNoise.

float3 filmPerturb(float3 N, float3 P, float2 uv, float3 tn) {
    float3 dp1 = ddx(P), dp2 = ddy(P);
    float2 du1 = ddx(uv), du2 = ddy(uv);
    float3 dp2p = cross(dp2, N), dp1p = cross(N, dp1);
    float3 T = dp2p * du1.x + dp1p * du2.x;
    float3 B = dp2p * du1.y + dp1p * du2.y;
    float k = rsqrt(max(max(dot(T, T), dot(B, B)), 1e-20));
    return normalize(T * k * tn.x + B * k * tn.y + N * tn.z);
}

float4 main(PS_IN pin) {
    float3 mk = txFilmMask.Sample(samLinearSimple, pin.Tex).rgb;
    float m = mk.r;
    if (m < 0.01) discard;
    float vis = mk.b;
    if (gFilmAdh > 0.0) {
        float lift = txFilmPattern.Sample(samLinearSimple, pin.Tex).r;
        vis += (1.0 - vis) * saturate(gFilmAdh * lift);
    }
    if (vis < 0.003) discard;
    float3 V = normalize(-pin.PosC);
    float3 N = normalize(pin.NormalW);
    if (dot(N, V) < 0.0) N = -N;                             // a film: either side faces the camera
    if (gFilmNormal > 0.0) {
        float3 tn = txFilmNormal.Sample(samLinearSimple, pin.Tex).xyz * 2.0 - 1.0;
        tn.xy *= gFilmNormal;
        N = filmPerturb(N, pin.PosC, pin.Tex, normalize(tn));
    }
    if (gFilmDebug > 0.5) return float4(float3(0, 1, 1) * m * vis, m * vis);
    // wavy film: a stronger, finer ripple than the moulded visor
    float3 w = txNoise.Sample(samLinearSimple, pin.Tex * gFilmWaveScale).xyz - 0.5;
    float3 Nh = normalize(N + w * gFilmWave);
    float c = saturate(dot(Nh, V));
    float F = gFilmR0 + (1.0 - gFilmR0) * pow(1.0 - c, 5.0);
    float3 Rw = reflect(-V, Nh);
    float3 Rc = float3(-Rw.x, Rw.y, Rw.z);
    const float3 LUMW = float3(0.2126, 0.7152, 0.0722);
    float3 env = max(txReflectionCubemap.SampleLevel(samLinearSimple, Rc, gFilmMip).rgb, 0.0);
    float3 envB = max(txReflectionCubemap.SampleLevel(samLinearSimple, Rc, gFilmHlMip).rgb, 0.0);
    float la = dot(max(txReflectionCubemap.SampleLevel(samLinearSimple, float3(-N.x, N.y, N.z), gFilmEnvMip).rgb, 0.0), LUMW);
    float lb = dot(envB, LUMW);
    float3 hl = envB * min(max(lb / max(gFilmHlRel * la, 1e-6) - 1.0, 0.0), gFilmHlMax) * gFilmHlGain;
    float sunCos = saturate(dot(Rw, gFilmSunDir));
    float3 sun = gFilmSunColor * (pow(sunCos, gFilmSunExp) * gFilmSunGain + pow(sunCos, gFilmSunExp2) * gFilmSunGain2);
    // cut edge: the mask's screen-space gradient -> a 1-2 px line along the outline, lit by the blurred surroundings + sun
    float edge = saturate(length(float2(ddx(m), ddy(m))) * gFilmEdgePx) * gFilmEdge * vis;
    float3 refl = env * F + (hl + sun) * F + (envB + sun * 0.05) * edge;
    // absorbed / scattered share (haze) + reflected share covers the scene behind
    // engraved print: the letters are clearer than the film around them (less absorption / haze, the reflection stays)
    float eng = 1.0 - saturate(mk.g * gFilmInk);
    m *= vis;
    float a = m * saturate(F + (1.0 - F) * (1.0 - gFilmT) * eng);
    // haze: scattered light, neutral (the film is clear; its colour comes from the reflection only)
    float3 haze = (float3)dot(envB, LUMW) * gFilmHaze * (1.0 - gFilmT) * eng;
    return float4(refl * m + haze * m, a);
}
