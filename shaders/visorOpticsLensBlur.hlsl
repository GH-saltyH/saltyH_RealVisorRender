// R-1' ELLIPTIC REFLECTION BLUR (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 213-215). Bake space, half resolution.
// Kernel = lens bake ellipse (bake px per 1 mm pupil diameter) x current pupil (mm) x artistic scale: the eye focused at
// infinity, pupil-sized bundle reflected by the concave visor (Coddington, anisotropic). Gather over a Vogel disc mapped by
// the ellipse; the minor axis / tap spacing goes to the mip. A small isotropic floor (visor micro-roughness, bake px) as a
// minimum mip. Misses carry zero radiance; R-3 (section 227): alpha = the blurred EXTERIOR weight -- per tap 0 at an interior
// hit, the exit transmittance T at a miss through the glass (-1), 1 through the opening (-2), 0 beyond range / incomplete.
// The composite adds the far exterior (sharp: the eye is focused there) x this weight, so only the near interior is blurred
// and its defocused edge partly covers the exterior behind it.
float optExteriorWeight(float2 uv) {
    float a=txOptHit.SampleLevel(samPointClamp,uv,0).a;
    float w=0;
    if(a<=-.5 && a>-1.5)w=saturate(1-5*(-1-a));
    else if(a<=-1.5 && a>-2.5)w=1;
    return w;
}
float4 main(PS_IN pin) {
    // smoothed covariance S (bake px^2 per (1 mm pupil)^2, section 216) -> kernel matrix A = sqrt(S) * pupil * scale
    float4 m=txOptLens.SampleLevel(samPointClamp,pin.Tex,0);
    float pupil=txOptPupil.Load(int3(0,0,0)).r;
    float k=pupil*gOptLensScale;
    float E=m.x,F=m.y,G=m.z;
    float det=max(E*G-F*F,0),sd=sqrt(det),t=sqrt(max(E+G+2*sd,1e-12));
    float2x2 A=float2x2(E+sd,F,F,G+sd)/t*k;   // symmetric square root: A A^T = S k^2
    float h=sqrt(max(.25*(E-G)*(E-G)+F*F,0));
    float sMajor=sqrt(max(.5*(E+G)+h,0))*k,sMinor=sqrt(max(.5*(E+G)-h,0))*k;
    float rough=max(gOptLensRoughPx,1);
    // section 227: single exit (fxc X4000 on the early return); a sub-pixel ellipse takes one tap at the roughness MIP
    float3 sum=0;float exterior=0;int n=1;float lod=log2(rough);
    if(sMajor<.75) {
        sum=max(txOptRadiance.SampleLevel(samLinearClamp,pin.Tex,lod).rgb,0);exterior=optExteriorWeight(pin.Tex);
    } else {
        n=(int)clamp(gOptLensTaps,4,48);
        float spacing=sqrt(3.14159265*sMajor*sMinor/n);
        // section 216: one MIP finer than the tap spacing (the coarse MIP texels showed as blocks on the long exterior ellipses)
        lod=clamp(log2(max(max(min(spacing,2*sMinor),rough),1))-1,0,gOptRadianceMaxMip);
        [loop]for(int i=0;i<n;i++) {
            float r=sqrt((i+.5)/n),a=i*2.39996323;
            float2 off=mul(A,float2(cos(a),sin(a))*r);
            sum+=max(txOptRadiance.SampleLevel(samLinearClamp,pin.Tex+off*gOptLensInvSize,lod).rgb,0);
            exterior+=optExteriorWeight(pin.Tex+off*gOptLensInvSize);
        }
    }
    return float4(sum/n,exterior/n);
}
