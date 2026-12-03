// V-D WHOLE-VISOR DEFOCUS (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 139-146; roadmap 8).
//
// V-D1a (section 146): a SCREEN-SPACE pass (render.fullscreenPass), no longer drawn on the GLASS_INT_FX mesh -- the INT
// footprint cut the lower fabric housing in two (section 145: INT_FX is one glass region and cannot hold every defocus
// target). The per-pixel visor data the mesh used to give comes from a visor G-buffer written just before (VD_GBUFFER below,
// mesh passes on GLASS_RAINFX / GLASS_INT_FX into the borrowed HDR target, then copied):
//   R = distance eye -> visor surface zV (m; 0 = no visor at this pixel), G = INT rim lens body exclusion (section 141).
// Layers (sections 143-144, unchanged): OPAQUE = txVDBack (copy after the 'pre' stack) blurred by the depth snapshot
// (scatter-as-gather with each sample's own CoC); VISOR = txVDSource - txVDBack blurred with the visor CoC, coverage estimated
// (V-D0c, replaced by the real coverage in V-D1b). Result = O (1 - mean a) + mean(D + a B).
// Pixels without visor (housing outside the visor): opaque layer only, gather radius = max CoC.
// V-D1b (section 148): after the geometry the G-buffer receives, added, B = the REAL coverage of every layer drawn after B
// (glass 'post' items: LAYER_VD_COVER = their alpha; RainFX2: R2_VD_COVER = drops / film / pieces) and G += the RainFX2 surface
// scatter (haze veil, kept sharp). gVDCoverMode 1 = that coverage; 0 = the V-D0c estimate (no RainFX2 cover this frame).

#ifdef VD_GBUFFER
// ---- visor G-buffer (mesh.fx): drawn Opaque, depth off, over a cleared target ----
float4 vdRepeat(Texture2D tx, float2 uv)   // = rainLayerTextureRepeat (rainVisorLayer.hlsl): wrapped bilinear, footprint mip
{
    uint width, height, levels;
    tx.GetDimensions(0, width, height, levels);
    float2 size = float2(width, height);
    float footprint = max(length(ddx(uv) * size), length(ddy(uv) * size));
    uint mip = (uint)clamp(floor(log2(max(footprint, 1.0))), 0.0, (float)levels - 1.0);
    uint unusedLevels;
    tx.GetDimensions(mip, width, height, unusedLevels);
    float2 extent = float2(width, height);
    float2 texel = uv * extent - 0.5;
    float2 p = floor(texel);
    float2 weight = frac(texel);
    int2 p0 = (int2)(p - floor(p / extent) * extent);
    int2 p1 = (int2)((p + 1.0) - floor((p + 1.0) / extent) * extent);
    float4 a = tx.Load(int3(p0, mip)), b = tx.Load(int3(int2(p1.x, p0.y), mip));
    float4 c = tx.Load(int3(int2(p0.x, p1.y), mip)), d = tx.Load(int3(p1, mip));
    return lerp(lerp(a, b, weight.x), lerp(c, d, weight.x), weight.y);
}

float4 main(PS_IN pin)
{
    float excl = 0.0;
    if (gVDGRim > 0.5)   // GLASS_INT_FX: rim lens body = support x (1 - inner liner step), same field / step as rainVisorLayer R2
    {
        float4 rimField = vdRepeat(txVDRim, pin.Tex);
        float rimAA = saturate(0.5 + rimField.a / max(fwidth(rimField.a), 1e-3));
        float ru = 1.0 - saturate(rimField.b);
        float stepT = saturate(rimField.a / max(gVDRimStepTex, 0.05));
        float inner = ru < 0.5 ? 1.0 : 0.0;
        excl = rimAA * (1.0 - inner * (stepT < 1.0 ? 1.0 : 0.0));
    }
    return float4(length(pin.PosC), excl, 0.0, 1.0);
}
#else
float vdLinearDepth(float2 uv)
{
    float d = txVDDepth.SampleLevel(samPointClamp, uv, 0).r;
    if (gVDReversed > 0.5) d = 1.0 - d;
    return d > 0.99999 ? 10000.0 : gVDNear * gVDFar / max(gVDFar - d * (gVDFar - gVDNear), 1e-7);
}

// CoC RADIUS in pixels of the render target for a point at distance z (m)
float vdCoC(float z)
{
    float cObj = gVDApertureMM * 0.001 * abs(gVDFocusM - z) / max(gVDFocusM, 1e-3);   // object-space diameter (m)
    return min(0.5 * cObj * gVDFocalPx / max(z, 1e-3) * gVDGain, gVDMaxPx);
}

float vdLum(float3 c) { return dot(c, float3(0.2126, 0.7152, 0.0722)); }

// estimated coverage of the visor layer at a sample (d = S - B)
float vdCover(float3 d, float3 b, float3 sc)
{
    if (gVDCover <= 0.0) return 0.0;
    float m = max(max(abs(d.r), abs(d.g)), abs(d.b));
    return saturate(m / (gVDCover * max(0.5 * (vdLum(b) + vdLum(sc)), 0.02)));
}

float vdHash(float2 p)
{
    float3 q = frac(float3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return frac((q.x + q.y) * q.z);
}

float4 main(PS_IN pin)
{
    float2 uv = pin.PosH.xy * gVDInvSize;
    float3 c0 = txVDSource.SampleLevel(samLinearClamp, uv, 0).rgb;
    float3 b0 = txVDBack.SampleLevel(samLinearClamp, uv, 0).rgb;
    float3 d0 = c0 - b0;                               // visor layer at this pixel (signed)
    float3 geo = txVDGeom.SampleLevel(samPointClamp, uv, 0).rgb;
    float zV = geo.x;
    bool hasVisor = zV > 1e-3;
    float zc = vdLinearDepth(uv);
    // the visor itself is visible here (housing in front of it is a defocus target, its G-buffer values do not apply)
    bool visorSeen = hasVisor && zc > zV - 0.005;
    // visor pixel: snapshot depth beyond the visor = the scene (far); no visor: everything visible is the housing (near)
    // section 176: without a visor at this pixel the pass assumed "everything visible is the housing (near)" -- true from the
    // helmet camera, but a camera outside the helmet (balaclava / external view) then blurred the whole scene outside the
    // visor. Near now also means within the housing range (gVDOpenNearM, the helmet is ~0.35 m across).
    float nearLimit = hasVisor ? zV * gVDNearSlack + 0.01 : gVDOpenNearM;
    bool centreNear = zc < nearLimit;
    float Rv = hasVisor ? vdCoC(zV) : 0.0;             // visor-layer CoC
    // gather radius: the visor CoC, or (housing in front of / outside the visor) large enough for every near sample's own
    // disc -- the reach weighting keeps a small-CoC neighbourhood sharp, so both sides of the visor edge agree
    float R = hasVisor ? max(Rv, centreNear ? vdCoC(zc) : 0.0) : gVDMaxPx;
    // KEPT SHARP (G of the G-buffer, added): the INT rim lens body (section 141, gated in the G pass) + the RainFX2 surface
    // scatter (haze veil / film / spray, V-D1b section 148: already a scattering blur of its own, defocus made it a water film)
    float excl = visorSeen ? saturate(geo.y) : 0.0;
    // V-D1b: the real coverage of the layers drawn after B (B of the G-buffer) when the water wrote it, else the estimate
    float coverC = gVDCoverMode > 0.5 ? (visorSeen ? saturate(geo.z) : 0.0) : vdCover(d0, b0, c0);

    // single early exit (FXC X4000 with several returns): debug views, no blur, rim lens body
    float4 early = float4(c0, 1.0);                    // = b0 + d0
    bool isEarly = R < 0.5 || excl > 0.999;
    if (gVDDebug > 0.5 && gVDDebug < 1.5) { early = float4(saturate(Rv / max(gVDMaxPx, 1.0)), saturate(vdCoC(zc) / max(gVDMaxPx, 1.0)), centreNear ? 0.6 : 0.0, 1.0); isEarly = true; }
    else if (gVDDebug > 1.5 && gVDDebug < 2.5) { early = float4(excl, hasVisor ? 0.25 : 0.0, hasVisor ? 1.0 - excl : 0.0, 1.0); isEarly = true; }
    else if (gVDDebug > 3.5 && gVDDebug < 4.5) { early = float4(saturate(abs(d0) * 4.0), 1.0); isEarly = true; }
    else if (gVDDebug > 4.5 && gVDDebug < 5.5) { early = float4(coverC.xxx, 1.0); isEarly = true; }
    // V-D1c (section 150): what the pass USES -- the raw G-buffer is drawn without depth and also lies under the housing in
    // front of the visor; that housing shows grey, no visor black
    else if (gVDDebug > 5.5) { early = visorSeen ? float4(saturate(zV / 0.3), saturate(geo.y), saturate(geo.z), 1.0) : float4((hasVisor ? 0.3 : 0.0).xxx, 1.0); isEarly = true; }
    if (isEarly) return early;

    // gather: Vogel disc of radius R; per-pixel rotation (stable, no frame noise); mip pre-blur ~ the tap spacing
    int n = clamp((int)gVDTaps, 4, 48);
    float spacing = R * 1.7725 / sqrt((float)n);      // sqrt(pi R^2 / n)
    float lod = clamp(log2(max(spacing, 1.0)) - 0.5, 0.0, gVDMaxLod);
    float rot = vdHash(pin.PosH.xy) * 6.2831853;
    float tapArea = R * R / n;                         // (pi R^2 / n) / pi
    float3 nearSum = 0.0, farSum = 0.0, diffSum = 0.0;
    float nearW = 0.0, farN = 0.0, coverSum = 0.0, visN = 0.0;
    if (centreNear)
    {
        float cc = max(vdCoC(zc), 0.5);
        nearSum += b0 * (tapArea / (cc * cc));
        nearW += tapArea / (cc * cc);
    }
    [loop] for (int i = 0; i < n; ++i)
    {
        float t = ((float)i + 0.5) / n;
        float a = (float)i * 2.39996323 + rot;
        float2 off = float2(cos(a), sin(a)) * (R * sqrt(t));
        float2 uvi = uv + off * gVDInvSize;
        float zi = vdLinearDepth(uvi);
        float3 ci = txVDBack.SampleLevel(samLinearClamp, uvi, lod).rgb;
        // visor layer: uniform disc of the visor CoC, only where the visor itself is seen at the centre (V-D1c: the housing in
        // front of it keeps its own opaque blur, the visor layer behind does not bleed over it)
        if (visorSeen && length(off) <= Rv + 0.5)
        {
            float3 si = txVDSource.SampleLevel(samLinearClamp, uvi, lod).rgb;
            float3 di = si - ci;
            float ai;
            if (gVDCoverMode > 0.5)
            {
                float3 gi = txVDGeom.SampleLevel(samPointClamp, uvi, 0).rgb;
                // V-D1c (section 150): a housing tap (in front of its visor, or outside the visor) OCCLUDES the visor layer
                // -> front layer, alpha 1, its own colour (S = B there). Before, it counted as coverage 0 and the centre's
                // own background (the scene behind the band) filled the band edge: the band / fabric gap.
                bool housingTap = gi.x <= 1e-3 || zi < gi.x - 0.005;
                // V-D1f (section 157): coverage at the SAME mip as si / ci. A point-sampled a against mip-averaged S / B gave
                // a drop-edge texel (half drop, half background) S - B (a = 0: minus half the background) or S (a = 1: plus
                // half of it) -- an error proportional to the background: on a bright glove drop edges were eaten / drops shrank.
                ai = housingTap ? 1.0 : saturate(txVDGeom.SampleLevel(samLinearClamp, uvi, lod).z);
            }
            else ai = vdCover(di, ci, si);
            diffSum += di + ai * ci;
            coverSum += ai;
            visN += 1.0;
        }
        if (zi < nearLimit)
        {
            float ci_r = max(vdCoC(zi), 0.5);
            float reach = saturate(ci_r - length(off) + 1.0);   // does this sample's disc cover the centre?
            float w = reach * tapArea / (ci_r * ci_r);
            // V-D1e (section 152): a near (housing) sample reads S, not B. Both are the housing itself at its own texel, but the
            // MIP pre-blur of B at the housing edge pulls in the scene HIDDEN behind the band / drops next to it -> the thin
            // light seam left after V-D1d; S's mip pulls in what is really seen there (the band).
            nearSum += txVDSource.SampleLevel(samLinearClamp, uvi, lod).rgb * w;
            nearW += w;
        }
        else
        {
            // V-D1d (section 151): behind the edge of a housing that is NOT the visor (in front of it / outside it) lies the
            // visor WITH its layers (band, drops), not the scene B behind them -- B there made the band / fabric gap (the fabric
            // blur faded into the scene behind the band). The visor's own pixels keep B (their layers are composed separately).
            farSum += visorSeen ? ci : txVDSource.SampleLevel(samLinearClamp, uvi, lod).rgb;
            farN += 1.0;
        }
    }
    float alpha = saturate(nearW);
    float3 nearC = nearW > 1e-6 ? nearSum / nearW : b0;
    // background at this pixel: the sharp beyond-scene itself where the centre is far; under a near sample it is hidden ->
    // the far samples around (or a blurred tap if the disc is all near; S for a housing centre, as above)
    float3 bgAll = visorSeen ? txVDBack.SampleLevel(samLinearClamp, uv, lod + 1.0).rgb
                             : txVDSource.SampleLevel(samLinearClamp, uv, lod + 1.0).rgb;
    float3 bg = centreNear ? (farN > 0.5 ? farSum / farN : bgAll) : b0;
    float3 opaque = lerp(bg, nearC, alpha);
    if (gVDDebug > 2.5 && gVDDebug < 3.5) return float4(alpha.xxx, 1.0);
    float3 visor = visN > 0.5 ? diffSum / visN : d0;
    float cover = visN > 0.5 ? coverSum / visN : 0.0;
    // rim lens body: both layers sharp (its refraction image is part of the visor layer)
    float3 result = lerp(opaque * (1.0 - cover) + visor, c0, excl);
    return float4(max(result, 0.0), 1.0);
}

#endif
