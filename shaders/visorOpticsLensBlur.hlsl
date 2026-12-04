// R-1' ELLIPTIC REFLECTION BLUR (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 213-215). Bake space, half resolution.
// Kernel = lens bake ellipse (bake px per 1 mm pupil diameter) x current pupil (mm) x artistic scale: the eye focused at
// infinity, pupil-sized bundle reflected by the concave visor (Coddington, anisotropic). Gather over a Vogel disc mapped by
// the ellipse; the minor axis / tap spacing goes to the mip. A small isotropic floor (visor micro-roughness, bake px) as a
// minimum mip. Misses carry zero radiance until R-3 (exterior image).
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
    if(sMajor<.75)return float4(max(txOptRadiance.SampleLevel(samLinearClamp,pin.Tex,log2(rough)).rgb,0),1);
    int n=(int)clamp(gOptLensTaps,4,48);
    float spacing=sqrt(3.14159265*sMajor*sMinor/n);
    // section 216: one MIP finer than the tap spacing (the coarse MIP texels showed as blocks on the long exterior ellipses)
    float lod=clamp(log2(max(max(min(spacing,2*sMinor),rough),1))-1,0,gOptRadianceMaxMip);
    float3 sum=0;
    [loop]for(int i=0;i<n;i++) {
        float r=sqrt((i+.5)/n),a=i*2.39996323;
        float2 off=mul(A,float2(cos(a),sin(a))*r);
        sum+=max(txOptRadiance.SampleLevel(samLinearClamp,pin.Tex+off*gOptLensInvSize,lod).rgb,0);
    }
    return float4(sum/n,1);
}
