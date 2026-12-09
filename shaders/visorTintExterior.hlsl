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
// Textures: txTintBand (t0) only; the template cubemap (t13) is read for the reflection.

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
        float sinT2 = (1.0 - c * c) / max(gTintN * gTintN, 1.0);
        float cosT = sqrt(saturate(1.0 - sinT2));
        // 264: the interior seen from outside is lit through the visor: in and back out = the path twice
        // (gTintPathK 2) x the helmet shell's own shade -> a mirror visor hides the housing as in the references
        float3 T = pow(max(gTintBody, 1e-4), gTintPathK / max(cosT, 0.05)) * pow(1.0 - R, gTintPathK) * gTintShade;
        T /= max(gTintClearT, 1e-3);                         // the native clear glass already passes ~T(clear)
        return float4(lerp(float3(1, 1, 1), saturate(T), glass), 1);
    }
    float3 Rn = gTintBare + (1.0 - gTintBare) * f;          // the native mesh's own dielectric reflection
    float3 add = max(R - Rn * gTintNativeSub, 0.0);
    float3 Rw = reflect(-V, N);
    float3 env = max(txReflectionCubemap.SampleLevel(samLinearSimple, float3(-Rw.x, Rw.y, Rw.z), gTintMip).rgb, 0.0);
    // 264: sun glint (the native glass alpha is 0 under the clear EXT texture: its own sun specular is gone)
    float3 sun = gTintSunColor * pow(saturate(dot(Rw, gTintSunDir)), gTintSunExp) * gTintSunGain;
    float3 Rs = max(R - Rn * gTintNativeSub, 0.0);
    return float4((env * add * gTintGain + sun * Rs) * glass, 1);   // 263a: alpha 1 (BlendAdd may weight by source alpha)
}
