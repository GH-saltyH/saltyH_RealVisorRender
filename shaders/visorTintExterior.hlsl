// Section 263: tinted / mirror-coated visor seen from OUTSIDE (GLASS_EXT_MRR, external cameras).
// The native mesh (ksPerPixelMultiMap_emissive) keeps drawing the band (alpha-separated, matte gloss + normal map) and the
// clear glass. This pass is drawn twice over the same mesh, only on the GLASS part left by the band (band has priority):
//   gTintPass 0, BlendMultiply : dst *= lerp(1, T(theta), glass)   -> coloured transmission, the interior is blocked
//     (264: T over the in-and-out path, gTintPathK = 2, x gTintShade; the native EXT glass alpha is 0 under
//      texture/GLASS/MRR/ext_diffuse_clear.png, so this pass owns the glass tone for every preset, clear included)
//   gTintPass 1, BlendAdd      : += glass * (R(theta) - native R) * env(reflect)  -> coloured mirror on top
// R0 = the outer coating's normal reflectance (RGB, a top -> bottom gradient along the visor's v), Schlick to grazing;
// T = body transmittance at normal incidence ^ (1 / cos theta_t) x (1 - R). Seen from inside (first person) the faces
// point away and are discarded: the R-2' stack owns the cockpit view.
// Textures: txTintBand (t0), txTintInterior (t1, section 266); the template cubemap (t13) is read for the reflection.
//
// Section 266 interior luminance cap (pass 0): CSP's night / tunnel point lights have no shadows, so they light the face
// and housing through the helmet shell (the sun is shadowed, which SHADE was tuned for). The through-view interior can
// not be brighter than the light that reaches it from outside: L_max = K x (env radiance around the visor + sun / pi).
// txTintInterior = the frame's luminance just before this pass (1/8 res); the multiply gets min(1, L_max / L_int).
// Daylight interior (sun shadowed by the shell) stays under L_max -> unchanged. Face materials are not touched, so the
// first-person stack and its inner reflection keep their input.

float tintBandGlass(float2 uv) {
    float a = txTintBand.Sample(samAnisotropic, uv).a;
    float band;
    if (gTintBandSDF > 0.5) band = saturate((a - 0.5) / max(fwidth(a), 1e-4) + 0.5);   // BAND-SDF-1 edge, 1 px
    else band = smoothstep(gTintBandLo, min(gTintBandLo + 0.04, 1.0), a);
    return 1.0 - band;
}

float4 main(PS_IN pin) {
    float3 V = normalize(-pin.PosC);
    float3 N = normalize(pin.NormalW) * gTintNormalSign;
    float c = dot(N, V);
    if (c <= 0.0) discard;                                   // inside view: not ours
    float glass = gTintUseBand > 0.5 ? tintBandGlass(pin.Tex) : 1.0;
    if (gTintDebug > 0.5) return float4(gTintPass < 0.5 ? lerp(float3(1, 1, 1), float3(1, 0, 1), glass) : 0, 1);
    if (glass <= 1e-3) discard;
    glass *= gTintAmount;
    c = saturate(c);
    float f = pow(1.0 - c, 5.0);
    float v = saturate((pin.Tex.y - gTintGradV.x) / max(abs(gTintGradV.y - gTintGradV.x), 1e-4)
        * sign(gTintGradV.y - gTintGradV.x + 1e-6));
    float3 R0 = lerp(gTintMirrorTop, gTintMirrorBottom, smoothstep(0.0, 1.0, v));
    float3 R = R0 + (1.0 - R0) * f;
    if (gTintPass < 0.5) {
        if (gTintHlDebug > 0.5) return float4(1, 1, 1, 1);   // 266c: highlight debug shows pass 1 only
        float sinT2 = (1.0 - c * c) / max(gTintN * gTintN, 1.0);
        float cosT = sqrt(saturate(1.0 - sinT2));
        // 264: the interior seen from outside is lit through the visor: in and back out = the path twice
        // (gTintPathK 2) x the helmet shell's own shade -> a mirror visor hides the housing as in the references
        // 266c: what a coloured mirror does not reflect it passes: (1 - R) is the mirror's complement (red -> teal). Over
        // the bright shell / car behind the visor that read as a teal stain -> its chroma is a knob (0 = grey loss).
        float3 Tm = pow(max(1.0 - R, 0.0), gTintPathK);
        Tm = lerp((float3)dot(Tm, float3(0.2126, 0.7152, 0.0722)), Tm, gTintTChroma);
        float3 T = pow(max(gTintBody, 1e-4), gTintPathK / max(cosT, 0.05)) * Tm * gTintShade;
        T /= max(gTintClearT, 1e-3);                         // the native clear glass already passes ~T(clear)
        float cap = 1.0;
        if (gTintLumCap > 0.5) {
            const float3 LUM = float3(0.2126, 0.7152, 0.0722);
            float Lint = txTintInterior.SampleLevel(samLinearClamp, pin.PosH.xy * gTintScreenInv, 0).r;
            float3 env = max(txReflectionCubemap.SampleLevel(samLinearSimple, float3(-N.x, N.y, N.z), gTintEnvMip).rgb, 0.0);
            float Lin = dot(env, LUM) + dot(gTintSunColor, LUM) * saturate(dot(N, gTintSunDir)) * 0.31830989;
            cap = saturate(gTintLumK * Lin / max(Lint, 1e-6));
            if (gTintLumDebug > 0.5) return float4(lerp(float3(1, 1, 1), float3(1, cap, cap), glass), 1);
        }
        T *= cap;
        return float4(lerp(float3(1, 1, 1), saturate(T), glass), 1);
    }
    if (gTintLumDebug > 0.5) return float4(0, 0, 0, 1);
    float3 Rn = gTintBare + (1.0 - gTintBare) * f;          // the native mesh's own dielectric reflection
    float3 add = max(R - Rn * gTintNativeSub, 0.0);
    // 266b: a moulded visor is not optically flat: a faint low-frequency waviness (txNoise) bends the reflection, so
    // lights and edges in it shimmer with the view instead of sliding as one sharp picture.
    float3 Nh = N;
    if (gTintWave > 0.0) Nh = normalize(N + (txNoise.Sample(samLinearSimple, pin.Tex * gTintWaveScale).xyz - 0.5) * gTintWave);
    float3 Rw = reflect(-V, Nh);
    float3 Rc = float3(-Rw.x, Rw.y, Rw.z);
    float3 env = max(txReflectionCubemap.SampleLevel(samLinearSimple, Rc, gTintMip).rgb, 0.0);
    // 264: sun glint (the native glass alpha is 0 under the clear EXT texture: its own sun specular is gone)
    float sunCos = saturate(dot(Rw, gTintSunDir));
    float3 sun = gTintSunColor * (pow(sunCos, gTintSunExp) * gTintSunGain + pow(sunCos, gTintSunExp2) * gTintSunGain2);
    // 266b: light-source highlights. Cubemap texels far above the surroundings (floodlights, lamps, the sun disc, bright
    // sky gaps) get a broad lobe from a blurrier mip: the glints read as light catching the glass, day and night.
    const float3 LUMW = float3(0.2126, 0.7152, 0.0722);
    float3 envB = max(txReflectionCubemap.SampleLevel(samLinearSimple, Rc, gTintHlMip).rgb, 0.0);
    float la = dot(max(txReflectionCubemap.SampleLevel(samLinearSimple, float3(-N.x, N.y, N.z), gTintEnvMip).rgb, 0.0), LUMW);
    float lb = dot(envB, LUMW);
    // 266c: boost = how far above the threshold (lamps at night are small and dim in the cubemap: x HL_MAX at most)
    float hb = min(max(lb / max(gTintHlRel * la, 1e-6) - 1.0, 0.0), gTintHlMax);
    if (gTintHlDebug > 0.5) return float4(0, hb / max(gTintHlMax, 1e-3), 0, 1) * glass;
    float3 hl = envB * hb * gTintHlGain;
    float3 Rs = max(R - Rn * gTintNativeSub, 0.0);
    return float4((env * add * gTintGain + (sun + hl) * Rs) * glass, 1);   // 263a: alpha 1 (BlendAdd may weight by source alpha)
}
