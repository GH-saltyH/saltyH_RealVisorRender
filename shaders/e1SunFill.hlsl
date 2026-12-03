// E-A1 (docs/RAINFX_V2_TRAIL_REVIEW3.md section 169): the sun the engine's shadow map takes away from the E-1 (CSP cloth)
// housing, added back ADDITIVELY on top of the engine's own shading.
//   v_ours  = BVH helmet visibility (H2a buffer, visor tint included) x far occluders (engine shadow a few dm toward the sun,
//             outside the helmet shell: halo / car / track)
//   v_eng   = the engine's cascade-0 visibility at this pixel (same lookup as E-A0, section 165-168)
//   added   = sun x N.L x max(0, v_ours - v_eng) x cloth BRDF(E-1 inputs: flat albedo x fleece detail, Charlie sheen)
// The engine keeps everything else (ambient, dynamic lights, the sun where its map is right). Where the engine LEAKS sun
// (v_eng > v_ours) an additive pass cannot darken: left as is (section 168).
// E-A2 (section 171): the added light uses the SAME fleece inputs as the engine's E-1 material, so the lit area shows the
// existing fibre structure instead of a smooth patch: txNormalDetail in CSP PBR format (RG normal, B occlusion, A gloss),
// tiled by detailUVMultiplier, perturbs N (cotangent frame from screen derivatives; the mesh pass has no tangents) and its
// occlusion darkens the crevices, like pbOcclusion / pbNormalDetailPBRMults do in nePBR_MultiMap_Cloth.

float engineShadowVis(float3 posRel, float3 N, float3 L, float biasMult) {
    float3 shadowPos=gEAWorldPos>1.5 ? posRel+gCameraShiftedPosition : gEAWorldPos>.5 ? posRel+gCameraPosition : posRel;
    float3 t0=mul(float4(shadowPos,1),__inner_ksShadowMatrix0).xyz;
    float3 tc[4];
    tc[0]=t0;
    tc[1]=t0*__inner_shadowsMatrixModifier1M+__inner_shadowsMatrixModifier1A;
    tc[2]=t0*__inner_shadowsMatrixModifier2M+__inner_shadowsMatrixModifier2A;
    tc[3]=t0*__inner_shadowsMatrixModifier3M+__inner_shadowsMatrixModifier3A;
    int cascade=-1;
    [unroll] for(int i=3;i>=0;--i) if(all(abs(tc[i].xy)<1)) cascade=i;
    if(cascade<0) return 1;
    float3 t=tc[0];float bias=__inner_shadowsBias.x;
    if(cascade==1){t=tc[1];bias=__inner_shadowsBias.y;}
    else if(cascade==2){t=tc[2];bias=__inner_shadowsBias.z;}
    else if(cascade==3){t=tc[3];bias=__inner_shadowsBias.w;}
    float deltaZ=max(pow(1-abs(dot(N,L)),2),.1)*bias*biasMult;
    float2 uv=t.xy*float2(.5,-.5)+.5;
    float cmp=t.z-deltaZ;
    float v=__inner_txShadowArray.SampleCmpLevelZero(samShadow,float3(uv,cascade),cmp,int2(-1,-1))
        +__inner_txShadowArray.SampleCmpLevelZero(samShadow,float3(uv,cascade),cmp,int2( 1,-1))
        +__inner_txShadowArray.SampleCmpLevelZero(samShadow,float3(uv,cascade),cmp,int2(-1, 1))
        +__inner_txShadowArray.SampleCmpLevelZero(samShadow,float3(uv,cascade),cmp,int2( 1, 1));
    return v*.25;
}

float4 main(PS_IN pin) {
    // bake lookup (same as visorHousingFill.hlsl): only the baked first hit of this mesh gets light
    float3 localPoint=mul(float4(pin.PosC+gOptEye,1),gOptPoseInverse).xyz;
    float3 canonical=mul(float4(localPoint,1),gOptBakePose).xyz-gOptBakeEye;
    float3 p=mul(float4(canonical,0),gOptBakeView).xyz;
    float4 projected=mul(float4(p,1),gOptBakeProjection);
    if(projected.w<=0) discard;
    float2 uv=float2(projected.x/projected.w/gFillWiden*.5+.5,.5-projected.y/projected.w/gFillWiden*.5);
    if(any(uv<0) || any(uv>1)) discard;
    float4 hit=txFillHit.SampleLevel(samPointClamp,uv,0);
    float4 surface=txFillSurface.SampleLevel(samPointClamp,uv,0);
    float depth=length(canonical);
    float tolerance=max(.003,3*fwidth(depth)*gOptBakeScale);
    if(hit.a<.5 || abs(hit.a-gFillID)>.25 || abs(surface.z-depth)>tolerance) discard;

    // BVH helmet visibility: H2a buffer, 3x3 depth-aware upsampling (visorHousingFill.hlsl H2a-2)
    float2 sp=uv*gH2SunSize-.5;int2 ic=(int2)floor(sp+.5);int2 hi=(int2)gH2SunSize-1;
    float tol=max(.004,depth*.03);float vSum=0,wSum=0,bSum=0,bW=0;
    [unroll]for(int k=0;k<9;k++){
        int2 o=int2(k%3-1,k/3-1);
        float4 t=txH2SunVis.Load(int3(clamp(ic+o,int2(0,0),hi),0));
        float2 dd=(float2)(ic+o)-sp;
        float bw=exp(-dot(dd,dd)*.69)*t.a;
        float w=bw*saturate(1-abs(t.g-depth)/tol);
        vSum+=t.r*w;wSum+=w;bSum+=t.r*bw;bW+=bw;
    }
    float vBVH=wSum>1e-4?saturate(vSum/wSum):(bW>1e-4?saturate(bSum/bW):0);

    float3 V=normalize(-pin.PosC);
    float3 n0=normalize(pin.NormalW);
    if(dot(n0,V)<0) n0=-n0;   // section 167: the housing normals face the shell
    float3 L=-gLightDirection;

    // E-A2: fleece normal detail + occlusion (same texture / tiling as the engine material)
    float2 dUV=pin.Tex*gEADetailScale;
    float4 pbr=gEAHasNormalDetail>.5 ? txEANormalDetail.Sample(samAnisotropic,dUV) : float4(.5,.5,1,1);
    float3 n=n0;
    if(gEAHasNormalDetail>.5 && gEANormalStrength>0) {
        float3 dp1=ddx(pin.PosC),dp2=ddy(pin.PosC);float2 du1=ddx(dUV),du2=ddy(dUV);
        float3 dp2p=cross(dp2,n0),dp1p=cross(n0,dp1);
        float3 T=dp2p*du1.x+dp1p*du2.x,B=dp2p*du1.y+dp1p*du2.y;
        float im=rsqrt(max(max(dot(T,T),dot(B,B)),1e-20));
        float2 nxy=(pbr.rg*2-1)*gEANormalStrength*float2(1,gEANormalFlipY>.5 ? -1 : 1);
        n=normalize(n0+(T*nxy.x+B*nxy.y)*im);
    }
    float occ=gEAHasNormalDetail>.5 ? lerp(1,pbr.b,gEAOcclusion) : 1;
    // the bent normal decides N.L at the fibre scale; the geometric one still gates the back side (no light through the cloth)
    float nl=saturate(dot(n,L))*step(0,dot(n0,L));
    float vEng=engineShadowVis(pin.PosC,n0,L,gEABiasMult);
    // far occluders: the engine shadow at a point outside the helmet shell toward the sun (halo / car / track)
    float vFar=gEAFarDist>0 ? engineShadowVis(pin.PosC+L*gEAFarDist,L,L,1) : 1;
    float vOurs=vBVH*vFar;
    float dv=max(0,vOurs-vEng);

    // cloth BRDF from the E-1 inputs: albedo = flat input x fleece detail tile (CSP txDetail multiplies the diffuse)
    float3 detail=gEAHasDetail>.5 ? txEADetail.Sample(samAnisotropic,dUV).rgb : 1;
    float3 albedo=gEAAlbedo*detail*occ;
    float nv=saturate(dot(n,V));
    float3 H=normalize(L+V);float nh=saturate(dot(n,H));
    float a=max(gEASheenRough,.05),inv=1/a;
    float sinH=sqrt(saturate(1-nh*nh));
    float D=(2+inv)*pow(sinH,inv)/6.2831853;                       // Charlie (Estevez-Kulla)
    // Neubelt, with N.V floored: the unbounded 1/(4 N.V) at the silhouette made the rim ~2x the centre (section 170)
    float Vis=1/(4*max(nl+max(nv,gEASheenNVFloor)-nl*max(nv,gEASheenNVFloor),1e-3));
    float3 brdf=albedo/3.14159265+gEASheen*D*Vis*occ;
    float3 added=gEASun*nl*dv*brdf*3.14159265*gEAGain;              // x pi: the engine's ksDiffuse convention (H2a)

    if(gEA1Debug>2.5) return float4(albedo/max(gEAAlbedo,1e-3)*saturate(dot(n,L))*.5,1);  // 3: fibre structure (lit as if fully sunlit)
    if(gEA1Debug>1.5) return float4(added,1);                       // 2: the added light only
    if(gEA1Debug>.5) return float4(vBVH,vEng,vFar,1);               // 1: R BVH / G engine / B far occluders
    return float4(added,1);
}
