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

// Section 185 (KNIT, balaclava): thick sewn wool, not fleece / towel. The added light reads the AUTHORED knit maps (the KN5's
// txDiffuse / txNormal, already in texture/GLASS/E1_GEOMETRY/balaklava_tx*.png, at the mesh UV) instead of a flat albedo + our
// fleece tile: knit-loop normal (the loops catch the low sun on their tops, the rows between stay dark), cavity occlusion from
// the normal's z (deep stitches), wrapped diffuse (light scatters inside the thick yarn; still none through the cloth) and a
// soft fuzz term at grazing view (stray fibres on the yarn surface) on top of the Charlie sheen.

// perturb n0 by a tangent-space normal xy at uv (cotangent frame from screen derivatives; the mesh pass has no tangents)
float3 eaPerturb(float3 n0, float3 posC, float2 uv, float2 nxy) {
    float3 dp1=ddx(posC),dp2=ddy(posC);float2 du1=ddx(uv),du2=ddy(uv);
    float3 dp2p=cross(dp2,n0),dp1p=cross(n0,dp1);
    float3 T=dp2p*du1.x+dp1p*du2.x,B=dp2p*du1.y+dp1p*du2.y;
    float im=rsqrt(max(max(dot(T,T),dot(B,B)),1e-20));
    return normalize(n0+(T*nxy.x+B*nxy.y)*im);
}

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
    // section 185: knit base (authored maps at the mesh UV) before the optional fleece detail
    float3 nBase=n0;float3 knitAlbedo=1;float knitOcc=1;
    if(gEAKnit>.5) {
        knitAlbedo=txEAKnitDiffuse.Sample(samAnisotropic,pin.Tex).rgb;
        float3 kn=txEAKnitNormal.Sample(samAnisotropic,pin.Tex).xyz*2-1;
        nBase=eaPerturb(n0,pin.PosC,pin.Tex,kn.xy*gEAKnitNormal*float2(1,gEAKnitFlipY>.5 ? -1 : 1));
        // deep stitches: the authored normal tilts most at the loop flanks / row gaps -> low z = cavity
        knitOcc=lerp(1,saturate(kn.z*kn.z),gEAKnitCavity);
    }
    float3 n=nBase;
    if(gEAHasNormalDetail>.5 && gEANormalStrength>0) {
        float2 nxy=(pbr.rg*2-1)*gEANormalStrength*float2(1,gEANormalFlipY>.5 ? -1 : 1);
        n=eaPerturb(nBase,pin.PosC,dUV,nxy);
    }
    float occ=(gEAHasNormalDetail>.5 ? lerp(1,pbr.b,gEAOcclusion) : 1)*knitOcc;
    // the bent normal decides N.L at the fibre scale; the geometric one still gates the back side (no light through the cloth)
    // knit: wrapped (light scatters inside the thick yarn around the loop), w = 0 keeps the plain cosine
    float w=gEAKnit>.5 ? gEAKnitWrap : 0;
    float nl=saturate((dot(n,L)+w)/(1+w))*step(0,dot(n0,L));
    float vEng=engineShadowVis(pin.PosC,n0,L,gEABiasMult);
    // far occluders: the engine shadow at a point outside the helmet shell toward the sun (halo / car / track)
    float vFar=gEAFarDist>0 ? engineShadowVis(pin.PosC+L*gEAFarDist,L,L,1) : 1;
    float vOurs=vBVH*vFar;
    float dv=max(0,vOurs-vEng);
    // section 242 (E-A1b): the other half of H2a on the E-1 cloth. Where the engine LEAKS sun (v_eng > v_ours: the helmet
    // shell / visor frame shades the fabric at a scale its cascade cannot resolve) the additive pass could not darken
    // (section 168) -> the fabric showed the engine's coarse shadow while the band showed the BVH one. Second draw with a
    // MULTIPLY blend: the engine's sun-lit colour ~ S x (N.L x v_eng + a), wanted S x (N.L x v_ours + a); a = the ambient /
    // other light relative to the full sun term (gEALeakAmbient). Multiply only (known blend semantics, never negative).
    if(gEALeak>.5) {
        if(vEng<=vOurs+1e-3)discard;
        float nlL=saturate(dot(n0,L));
        float a=max(gEALeakAmbient,1e-3);
        float k=(nlL*vOurs+a)/(nlL*vEng+a);
        k=lerp(1,k,saturate(gEALeakGain));
        return float4(k,k,k,1);
    }

    // cloth BRDF from the E-1 inputs: albedo = flat input x fleece detail tile (CSP txDetail multiplies the diffuse)
    float3 detail=gEAHasDetail>.5 ? txEADetail.Sample(samAnisotropic,dUV).rgb : 1;
    float3 albedo=gEAAlbedo*detail*knitAlbedo*occ;   // knit: authored txDiffuse x the mesh brightness (ksDiffuse)
    float nv=saturate(dot(n,V));
    float3 H=normalize(L+V);float nh=saturate(dot(n,H));
    float a=max(gEASheenRough,.05),inv=1/a;
    float sinH=sqrt(saturate(1-nh*nh));
    float D=(2+inv)*pow(sinH,inv)/6.2831853;                       // Charlie (Estevez-Kulla)
    // Neubelt, with N.V floored: the unbounded 1/(4 N.V) at the silhouette made the rim ~2x the centre (section 170)
    float Vis=1/(4*max(nl+max(nv,gEASheenNVFloor)-nl*max(nv,gEASheenNVFloor),1e-3));
    float3 brdf=albedo/3.14159265+gEASheen*D*Vis*occ;
    // knit fuzz: stray fibres on the yarn catch the sun at grazing view (asperity-like rim, tinted by the yarn colour)
    if(gEAKnit>.5) brdf+=gEAKnitFuzz*.25*pow(1-nv,3)*knitAlbedo*occ;
    float3 added=gEASun*nl*dv*brdf*3.14159265*gEAGain;              // x pi: the engine's ksDiffuse convention (H2a)

    // L1 (section 186): the helmet's bounce light, uniform irradiance E (fraction of the sun's) from the opening flux pass
    // (visorL1Scatter.hlsl, 1x1 mip), on this pixel's own albedo; zero while the car / halo shades the opening (engine shadow
    // at the helmet centre toward the sun, like vFar). No N.L: it arrives from every side of the cavity.
    float3 l1=0;
    if(gL1On>.5) {
        float3 source=txL1Scatter.SampleLevel(samLinearClamp,float2(.5,.5),gL1Lod).rgb;
        float vOpen=gEAFarDist>0 ? engineShadowVis(gL1OpenRel+L*gEAFarDist,L,L,1) : 1;
        l1=gEASun*source*gL1Norm*vOpen*albedo*gL1Gain;
    }

    if(gEA1Debug>3.5 && gEA1Debug<4.5) return float4(l1*gL1DebugGain,1);              // 4: L1 scatter only (x debug gain)
    if(gEA1Debug>2.5 && gEA1Debug<3.5) return float4(albedo/max(gEAAlbedo,1e-3)*saturate(dot(n,L))*.5,1);  // 3: fibre structure (lit as if fully sunlit)
    if(gEA1Debug>4.5) {float nlL=saturate(dot(n0,L));float a=max(gEALeakAmbient,1e-3);
        return float4(vEng>vOurs?lerp(1,(nlL*vOurs+a)/(nlL*vEng+a),saturate(gEALeakGain)):1,dv>0?1:0,0,1);}   // 5: R leak factor (dark = removed) / G added
    if(gEA1Debug>1.5) return float4(added,1);                       // 2: the added light only
    if(gEA1Debug>.5) return float4(vBVH,vEng,vFar,1);               // 1: R BVH / G engine / B far occluders
    return float4(added+l1,1);
}
