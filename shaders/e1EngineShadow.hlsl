// E-A0 (docs/RAINFX_V2_TRAIL_REVIEW3.md section 165): engine sun visibility on the helmet interior, read from the engine's
// cascade shadow array (cbShadowMaps + t14, exposed by the render.mesh template; section 133). Debug only: it shows what the
// engine's own shadow lookup gives at each housing pixel, so it can be compared with the BVH visibility (H1 debug 4) and with
// the thin light slit seen in game. Encoding matches H1 debug 4 so the two captures line up:
//   mode 1: R = engine visibility, G = N.L, B = 1
//   mode 2: cascade used (0 red / 1 green / 2 blue / 3 yellow / none grey), scaled by 0.3 + 0.7 x visibility
//   mode 3: cascade inside tests (R 0 / G 1 / B 2); mode 4: shadowTex0 (R |x|/4, G |y|/4, B z)
// The lookup follows CSP's ext_shadows getShadowBiasMult (finest cascade whose uv is inside, normal-scaled bias,
// 2x2 comparison taps); no cloud shadow, no cascade transition (debug).
float4 main(PS_IN pin) {
    float3 N=normalize(pin.NormalW);
    float3 L=-gLightDirection;
    float ndlRaw=dot(N,L);
    float ndl=saturate(gEATwoSided>.5 ? abs(ndlRaw) : ndlRaw);
    // E-A0c (section 167): debug 4 showed shadowTex0 as one large constant over the whole helmet and debug 3 no cascade 0-2
    // -> the matrix is offset by the camera position: CSP's own shaders build shadowTex0 from the world position. The template's
    // getApproximateSceneShadow uses posC but only reads cascade 3, whose scale hides the offset.
    // gEAWorldPos: 0 = PosC (template), 1 = PosC + gCameraPosition (world), 2 = PosC + gCameraShiftedPosition (shifted world)
    float3 shadowPos=gEAWorldPos>1.5 ? pin.PosC+gCameraShiftedPosition : gEAWorldPos>.5 ? pin.PosC+gCameraPosition : pin.PosC;
    float3 t0=mul(float4(shadowPos,1),__inner_ksShadowMatrix0).xyz;
    float3 tc[4];
    tc[0]=t0;
    tc[1]=t0*__inner_shadowsMatrixModifier1M+__inner_shadowsMatrixModifier1A;
    tc[2]=t0*__inner_shadowsMatrixModifier2M+__inner_shadowsMatrixModifier2A;
    tc[3]=t0*__inner_shadowsMatrixModifier3M+__inner_shadowsMatrixModifier3A;
    int cascade=-1;
    [unroll] for(int i=3;i>=0;--i) if(all(abs(tc[i].xy)<1)) cascade=i;   // finest cascade that contains the point
    float vis=1;
    if(cascade>=0) {
        float3 t=tc[0];
        float bias=__inner_shadowsBias.x;
        if(cascade==1){t=tc[1];bias=__inner_shadowsBias.y;}
        else if(cascade==2){t=tc[2];bias=__inner_shadowsBias.z;}
        else if(cascade==3){t=tc[3];bias=__inner_shadowsBias.w;}
        float deltaZ=max(pow(1-abs(ndlRaw),2),.1)*bias*gEABiasMult;
        float2 uv=t.xy*float2(.5,-.5)+.5;
        float cmp=t.z-deltaZ;
        vis=0;
        vis+=__inner_txShadowArray.SampleCmpLevelZero(samShadow,float3(uv,cascade),cmp,int2(-1,-1));
        vis+=__inner_txShadowArray.SampleCmpLevelZero(samShadow,float3(uv,cascade),cmp,int2( 1,-1));
        vis+=__inner_txShadowArray.SampleCmpLevelZero(samShadow,float3(uv,cascade),cmp,int2(-1, 1));
        vis+=__inner_txShadowArray.SampleCmpLevelZero(samShadow,float3(uv,cascade),cmp,int2( 1, 1));
        vis*=.25;
    }
    // E-A0b (section 166): mode 2 showed cascade 3 (coarsest) on every housing pixel -> check the cascade transforms
    if(gEADebug>3.5) {   // mode 4: shadowTex0 itself (R |x| / 4, G |y| / 4, B depth); near cascade 0 should be small and smooth
        return float4(saturate(abs(t0.x)*.25),saturate(abs(t0.y)*.25),saturate(t0.z),1);
    }
    if(gEADebug>2.5) {   // mode 3: inside tests, R cascade 0 / G cascade 1 / B cascade 2 (all black = only cascade 3 or none)
        return float4(all(abs(tc[0].xy)<1) ? 1 : 0,all(abs(tc[1].xy)<1) ? 1 : 0,all(abs(tc[2].xy)<1) ? 1 : 0,1);
    }
    if(gEADebug>1.5) {
        float3 c=cascade==0 ? float3(1,0,0) : cascade==1 ? float3(0,1,0) : cascade==2 ? float3(0,0,1)
            : cascade==3 ? float3(1,1,0) : float3(.5,.5,.5);
        return float4(c*(.3+.7*vis),1);
    }
    return float4(vis,ndl,1,1);
}
