/*
    rainVisorLayer.hlsl - visor KN5 parts drawn inside the post overlay
    (docs/RAINFX_VISOR_LAYER.md).

    Drawn by realvisor.lua with render.mesh({mesh = <KN5 SceneReference>,
    transform = 'original'}) inside the visor overlay GeometryShot, after
    post-processing. Output is LDR and PREMULTIPLIED (rgb * a, a):
    housing is opaque (a = 1, depth write), glass layers are blended
    back to front with BlendPremultiplied (depth read-only).

    gLayerKind
      0 housing  : V2 material (gLayerMat 0 frame, 1 glossy rubber,
                   2 alcantara fabric), a = 1
      1 GLASS_EXT: band where txLayerDiffuse.a ~ 1 (blocks the scene by
                   gLayerBandOpacity), faint film elsewhere (V1)
      2 glass    : faint film (GLASS_COATING) (V1)
      3 inner    : E2/E3 masked scene refraction

    Light model (LDR, the frame is already tone mapped), s45:
      ambient = hemisphere chroma (horizon -> sky, from WeatherFX colours,
                luminance-normalised and desaturated in Lua) x LUMINANCE of
                the final-frame mean x gain x up/down occlusion.
                (s44 used the frame mean colour itself: against a bright
                sky the parts glowed in the sky tone, even when backlit.)
      sun     = light colour normalised x gain x N.L. gLayerLightDir points
                TOWARD the light (Lua negates sim.lightDirection, which
                points from the light into the scene: s44 lit the back).
    PS_IN has no tangent (docs/RAINFX_VISOR_GLASS.md §6): normal maps use
    a derivative cotangent frame.
*/

float2 rainLayerWrapUV(float2 uv) { return frac(uv); }

// Mesh UV is authored on a negative V tile. CSP sampler bindings can clamp
// even nominal wrap samplers, so repeat texel addresses explicitly. The UV
// from pin is unchanged; this is texture addressing, not a fitted UV region.
float4 rainLayerTextureRepeat(Texture2D tx, float2 uv)
{
    uint width, height, levels;
    tx.GetDimensions(0, width, height, levels);
    float2 size = float2(width, height);
    float footprint = max(length(ddx(uv) * size), length(ddy(uv) * size));
    uint mip = (uint)clamp(floor(log2(max(footprint, 1.0))), 0.0, (float)levels - 1.0);
    uint unusedLevels;
    tx.GetDimensions(mip, width, height, unusedLevels);
    float2 extent = float2(width, height);
    float2 texel = uv * float2(width, height) - 0.5;
    float2 p = floor(texel);
    float2 weight = frac(texel);
    int2 p0 = (int2)(p - floor(p / extent) * extent);
    int2 p1 = (int2)((p + 1.0) - floor((p + 1.0) / extent) * extent);
    float4 a = tx.Load(int3(p0, mip));
    float4 b = tx.Load(int3(p1.x, p0.y, mip));
    float4 c = tx.Load(int3(p0.x, p1.y, mip));
    float4 d = tx.Load(int3(p1, mip));
    return lerp(lerp(a, b, weight.x), lerp(c, d, weight.x), weight.y);
}

// Reconstruct the outer-band material at each refracted sample. This avoids
// framebuffer feedback and keeps opaque-band pixels from sampling outside.
float rainLayerBandCoverage(float alpha)
{
    // BAND-SDF-1: ext_txBand_sdf alpha = 0.5 + signed distance / 12 texels (edge at 0.5)
    if (gLayerBandSDF > 0.5) return step(0.5, alpha);
    float lo = saturate(gLayerBandAlphaMin);
    return smoothstep(lo, min(lo + 0.04, 1.0), alpha);
}
float3 rainLayerOpticsScene(float2 uv, float2 origin, float2 tex,
    float2 texDx, float2 texDy, float3 bandLight, float bandFloor)
{
    float2 deltaPixels = (uv - origin) / max(gLayerInvShotSize, 1e-8);
    float2 materialUV = tex + texDx * deltaPixels.x + texDy * deltaPixels.y;
    float4 band = txLayerBand.SampleGrad(samLinearClamp, frac(materialUV), texDx, texDy);
    float opacity = max(bandFloor, rainLayerBandCoverage(band.a)) * saturate(gLayerBandOpacity);
    float3 scene = txLayerSource.SampleLevel(samLinearClamp, uv, 0).rgb;
    return lerp(scene, band.rgb * bandLight, opacity);
}

// Samplers are effectively clamp (docs/RAINFX_SMEAR_MASK.md): wrap by
// hand and keep the derivatives of the unwrapped UV for correct mips.
float4 rainLayerSample(Texture2D tx, float2 uv)
{
    return tx.SampleGrad(samLinearClamp, frac(uv), ddx(uv), ddy(uv));
}

// Schüler cotangent frame from screen derivatives.
float3x3 rainLayerTBN(float3 n, float3 p, float2 uv)
{
    float3 dp1=ddx(p),dp2=ddy(p);
    float2 q1=ddx(uv),q2=ddy(uv);
    float det=q1.x*q2.y-q1.y*q2.x;
    float safeDet=abs(det)>1e-12 ? det : (det<0 ? -1e-12 : 1e-12);
    float3 t=(dp1*q2.y-dp2*q1.y)/safeDet;
    float3 rawB=(dp2*q1.x-dp1*q2.x)/safeDet;
    t-=n*dot(t,n);
    if(dot(t,t)<1e-12)t=cross(abs(n.y)<.9?float3(0,1,0):float3(1,0,0),n);
    t*=rsqrt(max(dot(t,t),1e-12));
    float3 b=cross(n,t);b*=dot(b,rawB)<0 ? -1 : 1;
    return float3x3(t,b,n);
}

float3 rainLayerNormal(float3 n, float3 p, float2 uv)
{
    if (gLayerUseNormal < 0.5 || gLayerNormalStrength <= 0.0)
        return n;
    float2 xy = (gLayerKind < 0.5 && gLayerReferenceHousing > 0.5
        ? rainLayerTextureRepeat(txLayerNormal, uv)
        : rainLayerSample(txLayerNormal, uv)).rg * 2.0 - 1.0;
    if (gLayerNormalFlipG > 0.5)
        xy.y = -xy.y;
    xy *= gLayerNormalStrength;
    // Reconstruct z: works for RGB and two-channel (BC5) normal maps.
    float3 tn = float3(xy, sqrt(saturate(1.0 - dot(xy, xy))));
    float3x3 tbn = rainLayerTBN(n, p, uv);
    // s53 NaN guard: a degenerate derivative frame falls back to n.
    float3 rn = mul(tn, tbn);
    return dot(rn, rn) > 1e-12 ? normalize(rn) : n;
}

// s49 scene-shadow probe: a second copy of the visor housing is drawn IN
// THE SCENE with a dark, unlit-ambient, spec-free material, so CSP lights
// it with its real shadow maps (trees, buildings, car). Its HDR pixels are
// copied at the drop stage (txLayerProbe: rgb HDR, a = linear depth m).
// shadow = probe luminance / (albedo x sun luminance x N.L).
float rainLayerProbeShadow(float2 posH, float3 n)
{
    if (gLayerProbeOn < 0.5)
        return 1.0;
    float nl = dot(n, gLayerLightDir);
    if (nl < gLayerProbeMinNL)
        return 1.0;                 // grazing / back-facing: no signal
    float2 uv = saturate(posH * gLayerInvShotSize);
    float4 p = txLayerProbe.SampleLevel(samLinearClamp, uv, 0.0);
    if (p.a > gLayerProbeMaxDepth)
        return 1.0;                 // not the probe (edge / jitter)
    float lum = dot(p.rgb, float3(0.2126, 0.7152, 0.0722));
    float expected = gLayerProbeAlbedo * gLayerSunHDRLum * nl
        * gLayerProbeGain;
    float s = saturate(lum / max(expected, 1e-5));
    return lerp(1.0, s, saturate(gLayerProbeStrength));
}

float3 rainLayerAmbient(float3 n, float frameLum)
{
    float up = saturate(n.y * 0.5 + 0.5);
    float3 hemi = lerp(gLayerAmbHorizon, gLayerAmbSky, up);
    return hemi * frameLum * gLayerAmbientGain
        * lerp(gLayerAmbFloor, 1.0, up);
}

// Local ksPerPixelMultiMap reference: utils_ps.fx LightingParams.applyTxMaps
// and ext_lighting_models default Blinn-Phong. Engine AO, cubemap and local
// light/shadow resources are not exposed here; keep the existing light inputs.
float3 rainLayerReferenceHousing(PS_IN pin,float3 ng,float3 view,float frameLum,float3 sunL)
{
    float3 n=rainLayerNormal(ng,pin.PosC,pin.Tex);
    float3 diffuse=gLayerUseDiffuse>0.5
        ? rainLayerTextureRepeat(txLayerDiffuse,pin.Tex).rgb : gLayerColor;
    float3 maps=gLayerUseMaps>0.5
        ? rainLayerTextureRepeat(txLayerMaps,pin.Tex).rgb : float3(1,1,1);
    float nl=saturate(dot(n,gLayerLightDir));
    float nv=saturate(dot(n,view));
    // Keep the user's gloss control, but map G multiplies the base exponent
    // linearly (+1), rather than being squared inside an invented lobe gain.
    float baseExponent=lerp(4,256,saturate(gLayerGloss));
    float exponent=saturate(maps.g)*baseExponent+1;
    float3 halfVector=view+gLayerLightDir;
    float halfLength=dot(halfVector,halfVector);
    float nh=halfLength>1e-12 ? saturate(dot(n,halfVector*rsqrt(max(halfLength,1e-12)))) : 0;
    float specular=pow(nh,exponent)*nl*max(gLayerSpec,0)*max(maps.r,0);
    float3 ambient=rainLayerAmbient(n,frameLum)+gLayerBounce
        +gLayerAmbHorizon*(gLayerBounceFrame*frameLum);
    float3 direct=sunL*nl;
    float3 result=diffuse*(ambient+direct)+sunL*specular;
    if(gLayerMat>1.5) {
        // Fabric's optional fibre term remains a material extension. It no
        // longer creates wrapped direct light on the light-facing opposite side.
        float sheen=pow(1-nv,max(gLayerSheenPower,0.001))*max(gLayerSheen,0);
        result+=sheen*(ambient+direct)*lerp(diffuse,1,0.35)*saturate(maps.g);
        result+=sunL*nl*max(gLayerFabricLitLift,0)*max(gLayerSpec,0)*max(maps.r,0);
    } else {
        float fresnel=0.04+0.96*pow(1-nv,5);
        // B scales reflection directly, including zero; this is an ambient
        // environment proxy until directional cubemap lighting is connected.
        result+=ambient*fresnel*max(gLayerSpec,0)*max(maps.b,0);
    }
    return max(result,0);
}

float4 rvLayerMain(PS_IN pin)   // O1 (docs/RAINFX_V2_TRAIL_REVIEW3.md section 89): the colour path; main() below wraps it
{
    if(gLayerNativeOn>.5 && gLayerKind>.5) {
        float depth=txLayerNativeDepth.Load(int3((int2)(pin.PosH.xy*gLayerNativePixelScale),0)).r;
        // Exterior ownership is coverage, not translucent depth blending.
        // FX and native meshes are independently modelled and can interleave.
        clip(depth>0 ? -1 : 1);
    }
    float3 toEye = normalize(-pin.PosC);
    float3 outwardNormal = normalize(pin.NormalW);
    float3 ng = outwardNormal;
    if (dot(ng, toEye) < 0.0)
        ng = -ng;                       // two-sided
    float frameLum = dot(txLayerSource.SampleLevel(samLinearClamp,
        float2(0.5, 0.4), gLayerAmbientMip).rgb,
        float3(0.2126, 0.7152, 0.0722));
    float3 amb = rainLayerAmbient(ng, frameLum);

    float4 d = gLayerUseDiffuse > 0.5
        ? rainLayerSample(txLayerDiffuse, pin.Tex)
        : float4(gLayerColor, 1.0);

    // s50: the scene-shadow probe is the only shadow source (s48 self-
    // shadow and ray shadow removed to avoid conflicts).
    float shadow = rainLayerProbeShadow(pin.PosH.xy, ng);
    float3 sunL = gLayerSun * shadow;
    if (gLayerProbeDebug > 0.5 && gLayerKind < 0.5)
        return float4(shadow, shadow, shadow, 1.0);

    if (gLayerKind < 0.5)
    {
        if(gLayerReferenceHousing>0.5) {
            float3 result=rainLayerReferenceHousing(pin,ng,toEye,frameLum,sunL);
            return float4(gLayerHDR>0.5 ? result : saturate(result),1);
        }
        float3 n = rainLayerNormal(ng, pin.PosC, pin.Tex);
        amb = rainLayerAmbient(n, frameLum);
        // s47: non-directional scattered light (interior parts): sun light
        // bounced inside the shell / off the face, plus scene light coming
        // in through the visor opening. Zero for exterior parts.
        amb += gLayerBounce + gLayerAmbHorizon * (gLayerBounceFrame * frameLum);
        float3 l = gLayerLightDir;
        float nl = dot(n, l);
        float nv = saturate(dot(n, toEye));
        float4 m = gLayerUseMaps > 0.5
            ? rainLayerSample(txLayerMaps, pin.Tex)
            : float4(1.0, 1.0, 1.0, 1.0);
        // txMaps convention of AC ksPerPixelMultiMap: R spec, G gloss,
        // B reflection.
        float specMask = m.r;
        float gloss = saturate(gLayerGloss * m.g);
        float expo = lerp(4.0, 256.0, gloss * gloss);
        float3 h = normalize(l + toEye + n * 1e-4);   // s53 NaN guard
        float spec = pow(saturate(dot(n, h)), expo) * (nl > 0.0 ? 1.0 : 0.0)
            * gLayerSpec * specMask * (expo + 8.0) / 64.0;
        float fres = pow(1.0 - nv, 5.0);

        float3 c;
        if (gLayerMat > 1.5)
        {
            // Alcantara: wrapped diffuse, no sharp specular, soft sheen at
            // grazing angles (fibres catch the light), strong fuzzy normal.
            float wrap = saturate((nl + 0.45) / 1.45);
            float sheen = pow(1.0 - nv, gLayerSheenPower) * gLayerSheen
                * lerp(0.6, 1.0, m.g);
            float3 lit = amb + sunL * wrap;
            // s51: fibre highlight under DIRECT light only (sunL already
            // carries the probe shadow): a broad lobe (spec, txMaps R mask,
            // txMaps G gloss) plus a lit-zone lift so sunlit patches read
            // crisper than the shaded fabric. s44-s50 scaled spec by 0.15,
            // which is why FABRIC_SPEC had no visible effect.
            float fibre = specMask * gLayerSpec * saturate(nl)
                * gLayerFabricLitLift;
            c = d.rgb * lit + sheen * lit * lerp(d.rgb, 1.0, 0.35)
                + (spec + fibre) * sunL;
        }
        else
        {
            // Frame / glossy rubber: Lambert + Blinn highlight + Fresnel
            // environment (the frame mean stands in for the environment).
            float3 lit = amb + sunL * saturate(nl);
            float env = lerp(0.04, 1.0, fres) * gLayerSpec * 0.6
                * lerp(0.5, 1.0, m.b);
            c = d.rgb * lit + spec * sunL + env * amb;
        }
        // s53: in-scene stack is HDR (post-processing tones it), the
        // archived overlay path is LDR.
        return float4(gLayerHDR > 0.5 ? max(c, 0.0) : saturate(c), 1.0);
    }

    if (gLayerKind > 2.5 && gLayerOptics > 0.5)
    {
        float3x3 tbn = rainLayerTBN(ng, pin.PosC, pin.Tex);
        float2 bandTex = rainLayerTextureRepeat(txLayerBandUV, pin.Tex).rg;
        float2 bandTexDx = ddx(bandTex);
        float2 bandTexDy = ddy(bandTex);
        float4 originBand = txLayerBand.SampleGrad(samLinearClamp, frac(bandTex), bandTexDx, bandTexDy);
        // Any pixel inside the band transition belongs to the band material.
        // A fractional floor would still blend outside-scene taps into it.
        float bandFloor = rainLayerBandCoverage(originBand.a) > 0.0 ? 1.0 : 0.0;
        float3 bandLight = gLayerBandExternalLight > 0.5
            ? amb + sunL * saturate(dot(ng, gLayerLightDir))
            : gLayerBandUnlitBrightness.xxx;
        // R4 (section 101): the legacy E2/E3 rim optics (normal-map bevel, outline mask, interior lens) are removed; the lens
        // field only supplies the authored convex-tint area (a).
        float4 lensField = rainLayerTextureRepeat(txLayerLens, pin.Tex);
        // R1 RIM FIELD (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 90a, 91; docs/tools/build_visor_rim_field.py): rg = outward unit
        // direction (UV, toward the frame / Zylon side), b = s (0 at the crease / step on the band's outer edge .. 1 at its inner
        // edge), a = support. Preview: red = crease .. blue = inner edge, green = outward points UP on screen (top rim), white
        // isolines every 0.1 s.
        float4 rimField = rainLayerTextureRepeat(txLayerRim, pin.Tex);
        // R2c (section 94): a = signed distance (texels) to the band boundary -> coverage anti-aliased in screen space (the binary
        // outline, magnified on the near side of the visor, showed stair steps on the inner liner)
        float rimAA = saturate(0.5 + rimField.a / max(fwidth(rimField.a), 1e-3));
        if (gLayerRimPreview > 0.5)
        {
            float3 rimT = mul(float3(rimField.rg, 0.0), tbn);
            float2 rimScr = float2(dot(rimT, gLayerCameraSide), -dot(rimT, gLayerCameraUp));
            rimScr /= max(length(rimScr), 1e-4);
            float iso = 1.0 - smoothstep(0.0, 0.012, abs(frac(rimField.b * 10.0 + 0.5) - 0.5));
            float3 pc = float3(1.0 - rimField.b, saturate(-rimScr.y), rimField.b);
            pc = lerp(pc, float3(1, 1, 1), iso * 0.6);
            float pa = rimAA;
            return float4(pc * pa, pa);
        }
        // R2 RIM MODEL (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 90a, 92, 93; Bell SE07 3 mm polycarbonate + laminated tear-off stack).
        // R2b (section 93, game review: the step belongs on the band's INNER liner, and the image must JUMP there): going out from
        // the clear window, the curved rim starts with a thin steep STEP at the band's inner edge (u = 1 - s = 0; stacked film
        // edges / the lens rim, risers of gLayerRimStepDeg), right behind it the scene jumps by DevDeg toward the outside (top rim:
        // up to the halo / sky), and the convex lens bends ever more toward the outer edge (R2d): delta(u) = DevDeg + (EndDeg - DevDeg) u'^p.
        // The window inside the band is not deviated (delta 0) -> a visible discontinuity at the step, as in the references. A riser
        // fans the scene over [0, max(StepDeg, DevDeg)] into one line (a light there -> white line, dark -> shadow line) and reflects
        // by Fresnel at its tilted normal (+ sun glint). Transmission comes from the optics capture (COAT tint already in it) ->
        // a tinted visor's line reads brighter by itself. Sign +1 = the scene beyond the rim (outward) is seen.
        // R3: the rim REPLACES the destination (alpha = support) -> the O1 depth claim (section 89) covers it.
        {
            // R2e (section 96, game review): the step is measured from the SMOOTH band edge in texels (signed distance a), not
            // from the normalized s -- the iso-lines of s are not parallel to the edge and the discrete risers drew a chain of
            // bracket-like pieces; the step now starts exactly at the coverage edge (sd = 0) and is ONE smooth refracting
            // ramp (no drawn lines). The lens blur ramps in right behind the step instead of growing with the deviation.
            float ru = 1.0 - saturate(rimField.b);                       // 0 at the inner liner .. 1 at the outer edge
            float sdT = rimField.a;                                       // texels to the nearest band edge (> 0 inside)
            float inner = ru < 0.5 ? 1.0 : 0.0;                           // the step at the inner liner
            // section 255 (reference): the outer edge carries the same step / risers (same shape as the inner liner)
            float outerStep = (ru >= 0.5 && gLayerRimOuter > 0.5) ? 1.0 : 0.0;
            float edgeStep = max(inner, outerStep);
            float stepT = saturate(sdT / max(gLayerRimStepTex, 0.05));    // 0 at the edge .. 1 behind the step
            // R2f (section 97): the risers come back as CONNECTED lines -- their phase is the smooth edge distance (parallel to
            // the edge), not the normalized s (whose iso-lines kinked into bracket pieces); AA by the screen footprint
            float ph = stepT * gLayerRimStepN;
            float aa = max(fwidth(ph), 1e-4);
            float duPix = fwidth(ru);                                     // R2h: u per screen pixel (before any branch)
            float ra = rimAA;
            if (ra <= 0.0) return float4(0.0, 0.0, 0.0, 0.0);
            float3 rimT = mul(float3(rimField.rg, 0.0), tbn);
            rimT -= ng * dot(rimT, ng);
            rimT = dot(rimT, rimT) > 1e-10 ? normalize(rimT) : float3(0, 1, 0);
            float2 rimScr = float2(dot(rimT, gLayerCameraSide), -dot(rimT, gLayerCameraUp));
            rimScr /= max(length(rimScr), 1e-4);
            // R2g (section 99, game review vs the reference: the image is shifted but not BENT -- a vertical halo leg crossing the
            // top rim stays straight because the shift ran along the local edge normal only). The rim is part of a shell curved
            // around the eye: its tilt points away from the visor's optical centre, so the deviation has a lateral component off
            // the centre line -> straight lines kink at the step and curve through the lens. Direction = blend of the edge normal
            // and the radial direction from the visor centre (UV of the window centroid, both in rim-field texels).
            float2 radT = (frac(pin.Tex) - gLayerRimCentreUV) * float2(2048.0, 512.0);   // (the field repeats like the UV)
            radT /= max(length(radT), 1e-4);
            float2 dirT = lerp(rimField.rg, radT, saturate(gLayerRimRadialK));
            float3 dirW = mul(float3(dirT, 0.0), tbn);
            dirW -= ng * dot(dirW, ng);
            float2 dirScr = float2(dot(dirW, gLayerCameraSide), -dot(dirW, gLayerCameraUp));
            dirScr /= max(length(dirScr), 1e-4);
            float cosV = max(saturate(dot(ng, toEye)), 0.3);
            // prism deviation grows with incidence; R2e: exponent gLayerRimIncK (1 = physical 1 / cos, 0 = none) so the grazing
            // top rim does not overshoot while the sides still bend visibly
            float kInc = pow(1.0 / cosV, gLayerRimIncK);
            float2 pixel = gLayerInvShotSize;
            float2 lo = pixel * 0.5, hi = 1.0 - lo;
            float2 uv = clamp(pin.PosH.xy * pixel, lo, hi);
            float2 stepDir = dirScr * gLayerRimSign * gLayerRimTanToUV;   // +1: look outward (top rim: the sky side); R2g radial blend
            // R2c (section 94): soft compression toward the room left on the source in that direction
            float2 room = float2(stepDir.x > 0.0 ? hi.x - uv.x : uv.x - lo.x, stepDir.y > 0.0 ? hi.y - uv.y : uv.y - lo.y);
            float2 adir = max(abs(stepDir), 1e-6);
            float tMax = max(min(room.x / adir.x, room.y / adir.y), 1e-4);
            // R2h CLIFF + GENTLE LENS (section 100, user reading of a low-sun reference: right behind the liner the surface drops
            // like a CLIFF -> violent refraction and smear, like a drop's rim; then a gentle convex stretch toward the outer edge):
            //   delta(u) = CliffDeg exp(-u / CliffW) + GentleDeg u^p
            // the cliff term falls fast (strong minification -> the pixel spans a wide range of deviation = a smear); the gentle
            // term grows outward (magnification -> stretched). Smear = 4 taps over the deviation the pixel footprint covers
            // (|d delta / du| x fwidth(u) x SmearK); blur = CliffBlur in the cliff (thick material) + Blur in the gentle lens.
            float cliff = exp(-saturate(ru) / max(gLayerRimCliffW, 1e-3));
            float gentle = pow(saturate(ru), gLayerRimPower);
            float dDeg = gLayerRimDevDeg * cliff + gLayerRimEndDeg * gentle;
            float dDdu = -gLayerRimDevDeg * cliff / max(gLayerRimCliffW, 1e-3)
                + gLayerRimEndDeg * gLayerRimPower * pow(max(saturate(ru), 1e-3), gLayerRimPower - 1.0);
            float spanDeg = min(abs(dDdu) * duPix * gLayerRimSmearK, 3.0 * max(gLayerRimDevDeg, 1.0));
            float lodB = gLayerRimCliffBlur * cliff + gLayerRimBlur * (1.0 - cliff) * lerp(1.0, smoothstep(0.0, 1.0, stepT), inner);
            float3 body = float3(0, 0, 0);
            float2 uvB = uv;
            [unroll] for (int m = 0; m < 4; ++m)
            {
                float dm = radians(max(dDeg + spanDeg * ((m + 0.5) * 0.25 - 0.5), 0.0)) * kInc;
                float tm = tMax * (1.0 - exp(-tan(dm) / tMax));
                float2 uvM = clamp(uv + stepDir * tm, lo, hi);
                if (m == 1) uvB = uvM;
                float3 cm = gLayerRimBandOverlay > 0.5
                    ? rainLayerOpticsScene(uvM, uv, bandTex, bandTexDx, bandTexDy, bandLight, bandFloor)
                    : txLayerSource.SampleLevel(samLinearClamp, uvM, 0).rgb;
                if (lodB > 0.05) cm = lerp(cm, txLayerSource.SampleLevel(samLinearClamp, uvM, lodB).rgb, saturate(lodB));
                body += cm * 0.25;
            }
            float3 rimC = body;
            // the step zone [0, StepTex) at the inner edge: N risers fanning [0, max(StepDeg, jump)] (R2f)
            float wStep = edgeStep * (stepT < 1.0 ? 1.0 : 0.0);
            if (wStep > 0.5)
            {
                float dStep = radians(max(gLayerRimStepDeg, gLayerRimDevDeg)) * kInc;
                float3 fan = float3(0, 0, 0);
                [unroll] for (int k = 0; k < 4; ++k)
                {
                    float dk = dStep * (k + 0.5) * 0.25;
                    float2 uvK = clamp(uv + stepDir * (tMax * (1.0 - exp(-tan(dk) / tMax))), lo, hi);
                    fan += gLayerRimBandOverlay > 0.5
                        ? rainLayerOpticsScene(uvK, uv, bandTex, bandTexDx, bandTexDy, bandLight, bandFloor)
                        : txLayerSource.SampleLevel(samLinearClamp, uvK, 0).rgb;
                }
                fan *= 0.25;
                // facet normal: tilted outward by the facet angle (prism: deviation ~ (n - 1) x tilt)
                float tilt = min(radians(gLayerRimStepDeg) / 0.49, 1.4);
                float3 nf = normalize(ng * cos(tilt) + rimT * sin(tilt));
                float cf = saturate(dot(nf, toEye));
                float Rf = 0.04 + 0.96 * pow(1.0 - cf, 5.0);
                float3 hR = normalize(gLayerLightDir + toEye);
                float glint = pow(saturate(dot(nf, hR)), 64.0) * saturate(dot(nf, gLayerLightDir));
                float3 stepC = fan * (1.0 - Rf) + (amb * Rf + sunL * glint * gLayerRimSpec) * gLayerRimReflect;
                // N risers inside the step ramp: riser share gLayerRimRiser of each cell (AA; sub-pixel -> the mean share)
                float fr = frac(ph);
                float riser = aa > 0.5 ? gLayerRimRiser
                    : (1.0 - smoothstep(gLayerRimRiser - aa, gLayerRimRiser + aa, fr)) * (1.0 - smoothstep(1.0 - aa, 1.0, fr));
                rimC = lerp(body, stepC, edgeStep * (stepT < 1.0 ? riser : 0.0) * saturate(gLayerRimStepK));
            }
            rimC *= 1.0 - saturate(gLayerOpticsConvexTint) * saturate(lensField.a);
            rimC *= max(gLayerOpticsBrightness, 0.0);
            return float4(max(rimC, 0.0) * ra, ra);
        }
    }
    float a = gLayerGlassAlpha;
    float3 c = amb;
    if (gLayerKind < 1.5)
    {
        float3 bandNormal=rainLayerNormal(ng,pin.PosC,pin.Tex);
        float nl = saturate(dot(bandNormal, gLayerLightDir));
        // s55: block-compressed alpha rarely reaches exactly 1, so the band
        // mask starts at gLayerBandAlphaMin; inside the band the opacity is
        // gLayerBandOpacity (1 = fully opaque, nothing behind shows).
        float bandLo = saturate(gLayerBandAlphaMin);
        float band = smoothstep(bandLo, min(bandLo + 0.04, 1.0), d.a);
        // BAND-SDF-1 (2026-11-06): the band texture's alpha was a binary 2048x512 mask (13 levels, 0.1 % transition
        // texels) thresholded at 0.064 -> texel staircase and painted bumps on screen. ext_txBand_sdf.png holds a
        // signed distance (contour smoothed at 1.5 texels, 4x supersampled); the edge is resolved to one screen
        // pixel with the analytic derivative, at any magnification / mip.
        if (gLayerBandSDF > 0.5)
            band = saturate((d.a - 0.5) / max(fwidth(d.a), 1e-4) + 0.5);
        a = lerp(gLayerGlassAlpha, gLayerBandOpacity, band);
        if (band >= 0.999)
            a = gLayerBandOpacity;
        float3 bandLighting = gLayerBandExternalLight > 0.5
            ? amb + sunL * nl : gLayerBandUnlitBrightness.xxx;
        bandLighting*=1.0-0.35*saturate(length(bandNormal-ng));
        // BAND-EDGE-1 (docs/RAINFX_V2_TRAIL_REVIEW3.md section 98, game review: a bright line along both band edges, seen again in
        // the rim's refracted copy): the colour was lerp(amb, band colour, coverage) AND the alpha lerp(glass alpha, opacity,
        // coverage) -> the premultiplied edge pixel carried ~coverage(1 - coverage) x the HDR AMBIENT (bright sky light) on top
        // of the dark band print = a light fringe one AA pixel wide (spread by DLSS). The two layers are composited as
        // premultiplied coverage instead: glass (amb x glassAlpha) outside, band print x opacity inside, no ambient in the band.
        float3 cPre = amb * gLayerGlassAlpha * (1.0 - band) + d.rgb * bandLighting * gLayerBandOpacity * band;
        c = cPre / max(saturate(a), 1e-4);
    }
    a = saturate(a);
    float3 scat = float3(0.0, 0.0, 0.0);
    // S1 COAT SCRATCH / DUST (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 103-107; docs/tools/build_visor_scratch*.py). The coat's
    // outer surface: txLayerScratch R = strength, GB = 2-theta groove direction x lineness (0 = dust, isotropic), A = the wear
    // level at which the unit appears (one value per scratch: it appears whole, not piece by piece).
    //  - gate: the RainFX2 coat wear W (tear-off resets it) -> a unit is on once W passes its threshold and deepens after
    //  - defocus (S1b, section 107): ANGULAR -- the eye focused far blurs the surface by pupil / eye-to-visor distance (rad);
    //    the footprint in texels is that angle x the rendered distance / metres per texel, so the visor model's own scale /
    //    placement does not matter (S1 used the pupil in model metres: a close, small model blew it up to hundreds of texels)
    //  - a groove scatters into a cone around its tangent T: the eye sees light L when dot(L + V, T) ~ 0; the cone is
    //    normalised (1 / width): narrow cones = bright thin streaks through the sun (glare), same scattered energy
    //  - forward lobe: Lorentzian in the angle to the sun (width GLARE); dust is isotropic
    //  - added on top of the coat (premultiplied): scattered light, the transmission is not reduced
    if (gLayerKind > 1.5 && gLayerKind < 2.5 && gLayerScratchOn > 0.5)
    {
        float2 sUV = frac(pin.Tex);
        float2 dTx = ddx(pin.Tex) * gLayerScratchSize, dTy = ddy(pin.Tex) * gLayerScratchSize;
        float fp = max(max(dot(dTx, dTx), dot(dTy, dTy)), 1e-10);
        float lodHW = max(0.5 * log2(fp), 0.0);
        float mPerTexel = max(length(ddx(pin.PosC)), length(ddy(pin.PosC))) * rsqrt(fp);
        float footT = gLayerScratchBlurRad * length(pin.PosC) / max(mPerTexel, 1e-9);
        float lodDef = log2(max(footT, 1.0));
        float lod = clamp(max(lodHW, lodDef), 0.0, 12.0);
        if (gLayerScratchPreview > 0.5)
        {
            if (gLayerScratchPreview > 1.5)   // S0b: lod (/12): R = used, G = defocus, B = screen footprint
                return float4(saturate(float3(lod, lodDef, lodHW) / 12.0), 1.0);
            // S0: the texture at the SCREEN footprint only (sharp) over the coat UV grid (red every 0.1, yellow at 0.5)
            float4 sp = txLayerScratch.SampleLevel(samLinearClamp, sUV, lodHW);
            float2 gd = abs(frac(sUV * 10.0 + 0.5) - 0.5) / max(fwidth(sUV * 10.0), 1e-4);
            float grid = 1.0 - saturate(min(gd.x, gd.y));
            float2 hd = abs(sUV - 0.5) / max(fwidth(sUV), 1e-5);
            float midL = 1.0 - saturate(min(hd.x, hd.y) * 0.5);
            float3 pc = saturate(sqrt(sp.r) * 1.5).xxx;
            pc = lerp(pc, float3(0.8, 0.1, 0.1), grid * 0.5);
            pc = lerp(pc, float3(1.0, 0.85, 0.1), midL);
            return float4(pc, 1.0);
        }
        float4 sc = txLayerScratch.SampleLevel(samLinearClamp, sUV, lod);
        float strength = sc.r * sc.r;   // S3: R stored as sqrt (section 110)
        // S3b (section 111): runtime floor on top of the baked one -- cuts the faint grain that read as dirt at night
        strength = saturate((strength - gLayerScratchFloor) / max(1.0 - gLayerScratchFloor, 1e-3));
        float wv = gLayerScratchW - sc.a;
        float gw = 0.02 + 0.08 * saturate(lod / 6.0);   // coarse mips average thresholds -> a wider gate
        float m = strength * saturate(wv / gw + 0.5) * (0.4 + 0.6 * saturate(wv / 0.3));
        if (m > 1e-5)
        {
            // S3 GROOVE-WALL FACETS (section 110; the CSP per-pixel NM / alpha shaders' idea: a per-pixel normal decides
            // WHERE a scratch lights up, Fresnel raises its coverage at grazing view). A groove has two walls tilted by beta
            // (per unit: hash of its threshold + position, wobbling along the groove) about its tangent T. Light from
            // OUTSIDE (L) hits the walls: E = n_wall . L is large for oblique light while the flat glass gets ~0 -> scratches
            // stand out exactly when the light is oblique; the refracted ray through a wall reaches the eye only for its
            // own geometry -> different scratches light at different light / view angles (no simultaneous blinking).
            float2 e = sc.gb * 2.0 - 1.0;
            float k = saturate(length(e));
            float h1 = frac(sin(dot(float2(sc.a * 255.0, 1.0) + floor(sUV * float2(96.0, 24.0)), float2(12.9898, 78.233))) * 43758.5453);
            float h2 = frac(h1 * 7.137 + 0.311);
            float angT = k > 0.05 ? 0.5 * atan2(e.y, e.x) : h2 * 6.2831853;   // dust / specks: a random in-plane axis
            float3x3 tbnS = rainLayerTBN(ng, pin.PosC, pin.Tex);
            float3 T = mul(float3(cos(angT), sin(angT), 0.0), tbnS);
            float3 nOut = -ng;   // the coat's OUTER side (ng faces the eye)
            T -= nOut * dot(T, nOut);
            T = dot(T, T) > 1e-10 ? normalize(T) : float3(1, 0, 0);
            float3 Bw = cross(nOut, T);
            float wob = frac(sin(dot(floor(sUV * float2(512.0, 128.0)), float2(39.346, 11.135))) * 24634.6345);
            float beta = radians(lerp(gLayerScratchBetaMin, gLayerScratchBetaMax, h1)) * (0.8 + 0.4 * wob);
            float cb = cos(beta), sb = sin(beta);
            float3 nA = normalize(nOut * cb + Bw * sb), nB = normalize(nOut * cb - Bw * sb);
            // specular AA (Toksvig-like): blurred texels mix directions -> widen the lobe instead of sparkling
            float kA = lerp(1.0, max(k, 0.2), saturate((lod - lodHW) / 3.0));
            float et = max(gLayerScratchTransExp * kA / (kA + gLayerScratchTransExp * (1.0 - kA) * 0.02), 2.0);
            float3 V = toEye;
            float3 Ls = gLayerLightDir;
            float sun = 0.0;
            float3 imgC = float3(0.0, 0.0, 0.0);
            float2 pixel = gLayerInvShotSize;
            float radPerPx = 2.0 * gLayerCameraTanFov * pixel.y;
            float lodLobe = clamp(log2(max(sqrt(2.0 / et) / radPerPx, 1.0)), 0.0, 8.0);
            float thr = gLayerScratchThr * max(frameLum, 1e-4);
            [unroll] for (int wi = 0; wi < 2; ++wi)
            {
                float3 nW = wi == 0 ? nA : nB;
                // sun: wall irradiance x (rough groove scatter + refracted lobe toward the eye)
                float E = saturate(dot(nW, Ls));
                float3 tr = refract(-Ls, nW, 1.0 / 1.5);
                // the refracted ray continues inward (toward the eye side): seen when it runs along V
                float lobe = dot(tr, tr) > 0.5 ? (et + 2.0) * 0.1591549 * pow(saturate(dot(normalize(tr), V)), et) : 0.0;
                sun += E * (gLayerScratchDiff + gLayerScratchTrans * lobe);
                // screen sources (floodlights, headlights, the sun disc): the outside direction whose refraction through
                // this wall reaches the eye = the eye ray leaving through the wall; project it, read the scene copy there
                float3 o = refract(-V, -nW, 1.5);
                if (dot(o, o) > 0.5)
                {
                    float fz = dot(o, gLayerCameraLook);
                    if (fz > 0.05)
                    {
                        float2 uvO = 0.5 + float2(dot(o, gLayerCameraSide), -dot(o, gLayerCameraUp)) / fz * gLayerRimTanToUV;
                        if (all(uvO > 0.0) && all(uvO < 1.0))
                            imgC += max(txLayerSource.SampleLevel(samLinearClamp, uvO, lodLobe).rgb - thr, 0.0);
                    }
                }
            }
            // Fresnel coverage at grazing view (CSP calculateReflection: alpha = lerp(alpha, 1, fresnel))
            float cv = saturate(dot(ng, V));
            float Fv = 0.04 + 0.96 * pow(1.0 - cv, 5.0);
            float mF = m * (1.0 + gLayerScratchFresK * Fv);
            scat = mF * (sunL * sun * 0.5 * gLayerScratchGain + amb * gLayerScratchVeil);
            if (gLayerScratchImgGain > 0.0)
            {
                float3 halo = max(txLayerSource.SampleLevel(samLinearClamp, pin.PosH.xy * pixel, gLayerScratchHaloLod).rgb - thr, 0.0);
                scat += mF * gLayerScratchImgGain * (imgC * 0.5 * gLayerScratchTrans + halo * gLayerScratchIso);
            }
        }
    }
    float3 outC = (gLayerHDR > 0.5 ? max(c, 0.0) : saturate(c)) * a + scat;
    return float4(gLayerHDR > 0.5 ? outC : saturate(outC), a);
}

// O1 DEPTH CLAIM (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 87-89): CSP draws the car glass (windscreen + its water) after every
// stage we can hook, and this layer writes no depth -> the windscreen water blended over the visor optics. Like the RainFX2 drop
// depth pass, the same layer is drawn once more with LAYER_DEPTH_CLAIM: no colour (premultiplied 0), depth written only where
// the layer owns its pixel (alpha >= gLayerDepthClaimA) -> the later car glass fails its depth test there.
float4 main(PS_IN pin)
{
    float4 c = rvLayerMain(pin);
#ifdef LAYER_DEPTH_CLAIM
    clip(c.a - gLayerDepthClaimA);
    return float4(0, 0, 0, 0);
#elif defined(LAYER_VD_COVER)
    // V-D1b (docs/RAINFX_V2_TRAIL_REVIEW3.md section 148): the layer's own coverage into the visor-defocus G-buffer (B, added)
    return float4(0, 0, saturate(c.a), 1);
#else
    return c;
#endif
}
