// H1 / C1 OPENING FILL (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 113-114). The native (engine) housing keeps its sun, shadow
// maps and textures; its ambient is ~0.05 because CSP ambient is uniform (it cannot know the helmet opening). This pass draws the
// same mesh ADDITIVELY with only what the engine cannot compute:
//   fill     = albedo x ksDiffuse x AO(cosine-weighted opening visibility) x environment(bent normal)
//   gloss    = environment(reflected) x Fresnel x visibility(reflected, SH) x ksSpecular   (rubber / frame shine of the sky)
// environment = CSP reflection cubemap (world direction, x flipped like ksWindscreenFX), blurred mip ~ irradiance.
// Visibility / AO / bent direction come from the direct-view bake (visorOpticsDirect.hlsl + visorOpticsVisibility.hlsl), looked
// up through the same bake projection the E7 composite uses; a fragment that is not the baked first hit (id / depth) is
// skipped, so occluded or moved geometry never gets light it cannot see.
// Section 191 (R1, rubber band): the KN5 band normal map (txFillNormal = BODY_GLASSLINE_2K_txNormal, the crease along the band
// and the end caps) bends the normal for the sky gloss and the H2a sun. Cotangent frame from screen derivatives (the mesh pass
// has no tangents), the same construction as e1SunFill's eaPerturb.
float3 fillPerturb(float3 n0, float3 posC, float2 uv, float2 nxy) {
    float3 dp1=ddx(posC),dp2=ddy(posC);float2 du1=ddx(uv),du2=ddy(uv);
    float3 dp2p=cross(dp2,n0),dp1p=cross(n0,dp1);
    float3 T=dp2p*du1.x+dp1p*du2.x,B=dp2p*du1.y+dp1p*du2.y;
    float im=rsqrt(max(max(dot(T,T),dot(B,B)),1e-20));
    return normalize(n0+(T*nxy.x+B*nxy.y)*im);
}
float4 main(PS_IN pin) {
    float3 localPoint=mul(float4(pin.PosC+gOptEye,1),gOptPoseInverse).xyz;
    float3 canonical=mul(float4(localPoint,1),gOptBakePose).xyz-gOptBakeEye;
    float3 p=mul(float4(canonical,0),gOptBakeView).xyz;
    float4 projected=mul(float4(p,1),gOptBakeProjection);
    bool diag=gFillDebug>2.5 && gFillDebug<3.5;   // C1c (section 116) debug 3: why a fragment gets no fill (never discards)
    if(projected.w<=0){if(diag)return float4(1,0,0,1);discard;}
    float2 uv=float2(projected.x/projected.w/gFillWiden*.5+.5,.5-projected.y/projected.w/gFillWiden*.5);   // C1b: wider bake frustum
    if(any(uv<0) || any(uv>1)){if(diag)return float4(1,0,0,1);discard;}             // red: outside the bake frustum
    float4 hit=txFillHit.SampleLevel(samPointClamp,uv,0);
    float4 surface=txFillSurface.SampleLevel(samPointClamp,uv,0);
    float depth=length(canonical);
    float tolerance=max(.003,3*fwidth(depth)*gOptBakeScale);
    if(hit.a<.5){if(diag)return float4(1,1,0,1);discard;}                            // yellow: bake ray hit nothing (mesh not in BVH?)
    if(abs(hit.a-gFillID)>.25){if(diag)return float4(1,0,1,1)*(.4+.12*hit.a);discard;} // magenta: first hit is another mesh (id x brightness)
    if(abs(surface.z-depth)>tolerance){if(diag)return float4(0,1,1,1)*saturate(.3+abs(surface.z-depth)*20);discard;}  // cyan: depth mismatch
    float4 sh=txFillSH.SampleLevel(samPointClamp,uv,0);
    float ao=saturate(txFillAO.SampleLevel(samPointClamp,uv,0).a);
    float3 V=normalize(-pin.PosC);
    float3 n=normalize(pin.NormalW);
    if(dot(n,V)<0)n=-n;
    float2 dbgNM=0;
    if(gFillNM>0) {
        float2 nxy=txFillNormal.Sample(samAnisotropic,pin.Tex).xy*2-1;
        dbgNM=nxy;
        n=fillPerturb(n,pin.PosC,pin.Tex,nxy*gFillNM*float2(1,gFillNMFlipY>.5 ? -1 : 1));
    }
    float3 bentLocal=sh.yzw;
    float3 shW=mul(float4(bentLocal,0),gOptPose).xyz;   // SH L1 linear part rotates like a vector
    float3 bent=dot(bentLocal,bentLocal)>1e-8?normalize(shW):n;
    bent=normalize(lerp(n,bent,saturate(gFillBent)));
    // C1e (section 118): the environment is integrated over the VISIBLE cone (6 cubemap taps around the bent normal, weighted by
    // the opening visibility SH and the cosine), not read along one direction -> the sun side of the sky / the sunlit car
    // and ground light the matching side of the interior, so the shading turns with the sun and the heading.
    float3 tA=normalize(cross(abs(bent.y)<.9?float3(0,1,0):float3(1,0,0),bent)),tB=cross(bent,tA);
    float3 envSum=0;float wSum=0;
    [unroll]for(int k=0;k<6;k++){
        float a=k*1.0471976;
        float3 d=k==0?bent:normalize(bent*.6+(tA*cos(a)+tB*sin(a))*.8);
        float w=saturate((.28209479*sh.x+.48860251*dot(shW,d))*gFillVisK)*saturate(dot(n,d))+1e-4;
        envSum+=max(txReflectionCubemap.SampleLevel(samLinearSimple,float3(-d.x,d.y,d.z),gFillMip).rgb,0)*w;wSum+=w;
    }
    float3 env=envSum/wSum;
    float3 albedo=pow(max(txFillDiffuse.Sample(samAnisotropic,pin.Tex).rgb,0),gFillGamma);
    float3 fill=albedo*gFillKd*3.14159265*ao*env*gFillGain;
    float3 R=reflect(-V,n);
    float3 RLocal=normalize(mul(float4(R,0),gOptPoseInverse).xyz);
    float visR=saturate(dot(sh,float4(.28209479,.48860251*RLocal))*gFillVisK);
    float F=.04+.96*pow(1-saturate(dot(n,V)),5);
    float3 envR=max(txReflectionCubemap.SampleLevel(samLinearSimple,float3(-R.x,R.y,R.z),gFillSpecMip).rgb,0);
    // Section 237 (SS-1): screen-space environment for the gloss. The CSP cubemap is updated rarely and far from the car, so
    // at night the band showed a static sky highlight, never the track lights / billboards passing by. The CURRENT frame
    // (half-res copy of dynamic::hdr taken right before this pass, A = far mask: 0 on the helmet / cockpit closer than
    // gSSMinDepth) is read along R projected like a direction at infinity (same mapping as the sun UV); off-screen, near
    // geometry or the screen edge fade back to the cubemap.
    float ssW=0;
    if(gSSOn>.5) {
        float z=dot(R,gSSLook);
        if(z>.02) {
            float2 su=float2(.5+dot(R,gSSSide)/z/gSSTan/gSSAspect*.5,.5-dot(R,gSSUp)/z/gSSTan*.5);
            float2 edge=saturate(min(su,1-su)/max(gSSEdge,1e-3));
            float4 s=txFillScene.SampleLevel(samLinearClamp,saturate(su),max(gFillSpecMip+gSSMipBias,0));
            ssW=edge.x*edge.y*saturate(s.a)*saturate(z*5);
            envR=lerp(envR,max(s.rgb,0)*gSSGain,ssW);
        }
    }
    float3 gloss=envR*F*visR*gFillKs*gFillSpec;
    // H2a SUN (section 122): the engine's sun on these meshes is set to 0 at runtime; the sun is drawn here with the
    // BVH shadow-ray visibility of the direct bake (visorOpticsSunVis.hlsl), x the external (car / track) shadow scalar.
    // Same terms as the native ksPerPixel shading (txDiffuse x ksDiffuse x N.L x light, Blinn ksSpecular / sunSpecular),
    // so H2a changes WHERE the sun lands, not the material look (H2b / H2c replace the material models).
    float3 sun=0;float sunVis=0;
    float3 L=normalize(gH2LightW);
    if(gH2SunOn>.5) {
        // H2a-1 / H2a-2 (sections 123-124): the sun buffer is a reduced copy of the bake grid -> depth-aware upsampling over
        // the 3x3 neighbours of the nearest texel, Gaussian (sigma 0.85 texel) x valid x same surface (stored eye distance vs
        // this fragment's depth). 3x3 instead of 2x2 bilinear: the 2x2 tent showed the buffer texels as steps on diagonal
        // shadow edges (game, section 124).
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
        // no neighbour of the same surface (thin parts): plain weights over valid texels
        sunVis=wSum>1e-4?saturate(vSum/wSum):(bW>1e-4?saturate(bSum/bW):0);
        if(gH2ExternalReady>.5)sunVis*=saturate(txH2External.SampleLevel(samPointClamp,float2(.5,.5),0).r);
        float nl=saturate(dot(n,L));
        float3 H=normalize(L+V);float nh=saturate(dot(n,H));
        // H2a-2 (section 124): CSP ksPerPixelMultiMap applyTxMaps (acc-shaders recreated/include_new/base/utils_ps.fx):
        //   specular = maps.r x ksSpecular, exponent = maps.g x ksSpecularEXP + 1,
        //   sun specular = maps.b x maps.g x sunSpecular, exponent = maps.g x sunSpecularEXP + 1; both x N.L x shadow.
        // H2a drew ksSpecular / sunSpecular without the maps: fabric sun specular ~300x, specular ~8x too strong (white glare).
        // Meshes without txMaps (BAND_INNER, ksPerPixelNM) use the plain values and no sun specular.
        float3 maps=gH2HasMaps>.5?txH2Maps.Sample(samAnisotropic,pin.Tex).rgb:float3(1,1,0);
        float specK=maps.r*gFillKs,specExp=gH2HasMaps>.5?maps.g*gH2Exp+1:gH2Exp;
        float sunK=maps.b*maps.g*gH2SunSpec,sunExp=maps.g*gH2SunExp+1;
        float spec=(specK*pow(nh,max(specExp,1))+sunK*pow(nh,max(sunExp,1)))*nl*gH2SpecGain;
        // diffuse with the texture as the engine uses it (stored value), independent of the H1 albedo gamma slider
        float3 baseAlbedo=max(txFillDiffuse.Sample(samAnisotropic,pin.Tex).rgb,0);
        sun=(baseAlbedo*gFillKd*nl+spec)*gH2Sun*sunVis;
        // Section 192 (R1b, rubber band): the native ksPerPixelNM terms make a 13 % grey (txD 0.102 x ksDiffuse 0.4 = albedo/pi,
        // i.e. albedo 0.13) with a narrow Blinn (exp 63) -> matte grey under a high sun. Black rubber instead: Lambert at the
        // band albedo + GGX (Trowbridge-Reitz, Smith-Schlick G, Schlick F) -- a soft, rough sheen of the sun over the whole tube.
        // Same units as the engine: diffuse = albedo/pi x N.L x light, specular = D G F / (4 N.L N.V) x N.L x light.
        if(gBandMat>.5) {
            float ra=max(gBandRough*gBandRough,.002),ra2=ra*ra;
            float dd=nh*nh*(ra2-1)+1;float bD=ra2/(3.14159265*dd*dd);
            float bnv=max(saturate(dot(n,V)),1e-3),bk=ra*.5;
            float bG=nl/(nl*(1-bk)+bk)*bnv/(bnv*(1-bk)+bk);
            float bF=gBandF0+(1-gBandF0)*pow(1-saturate(dot(V,H)),5);
            float bSpec=bD*bG*bF/max(4*nl*bnv,1e-4)*nl*gH2SpecGain;
            sun=(gBandAlbedo/3.14159265*nl+bSpec)*gH2Sun*sunVis;
        }
    }
    float3 result=fill+gloss+sun;
    // H2b FLEECE / KNIT v2 (sections 126-127): BODY_FABRIC_TRACE and DRIVER_BALAKLAVA replace the native look entirely (the
    // engine keeps only ksAmbient, section 122). Verified at GAME resolution by docs/prototypes/h2_housing/proto_game.py
    // (shade_v2): v1 (section 126) was tuned in a 640 px / 100 deg prototype where a chin pixel was ~0.37 mm; the game pixel
    // is ~0.05 mm, so v1's smooth noise became 2-3 mm blobs (grey sponge, no sparkle).
    // Units: the native diffuse is txD x ksDiffuse x light, i.e. txD x ksDiffuse plays albedo / pi; sky = albedo x AO x env.
    //   albedo = dark fleece x (lum / mean)^contrast x clump (0.65..1.35): the authored texture only as soft relative detail
    //   detail = fabric_fiber_a/b.dds v2 (build_fabric_fiber.py): curved fibre strands 0.12-0.32 mm with their own glint
    //            normal + soft ~2.5 mm clumps; NOT the projection-baked normal map (18 cm streak discs)
    //   diffuse = wrap 0.3 on the clump normal x sun visibility + sky
    //   fuzz    = Charlie (alpha 0.5) on a normal 35 % toward the clumps (breaks the coarse mesh facets, keeps clumps soft):
    //             the warm glow of a sunlit fleece
    //   glints  = strand mask x Charlie (alpha 1/6) on the strand normal; backlit strands: Henyey-Greenstein g 0.6
    //   sky fuzz on the same blended normal, x albedo (v1 used the steep fibre normal -> white strands everywhere in shade)
    //   no mirror specular
    float dbgTip=0,dbgSheen=0;float3 dbgAlb=0;
    if(gH2bOn>.5 && gH2SunOn>.5) {
        float3 tx=max(txFillDiffuse.Sample(samAnisotropic,pin.Tex).rgb,0);
        float lum=dot(tx,1./3);
        float2 fuv=pin.Tex*gH2bScale;
        float4 fa=txH2FiberA.Sample(samAnisotropic,fuv),fb=txH2FiberB.Sample(samAnisotropic,fuv);
        float clump=fb.b,tip=fa.b;
        float3 alb=gH2bAlbedo*pow(clamp(lum/max(gH2bMeanLum,1e-3),.6,1.6),gH2bContrast)*(.65+.7*clump)*float3(1,.98,.95);
        // isotropic detail: any tangent frame around the interpolated normal (PS_IN has no tangent)
        float3 t1=normalize(cross(abs(n.y)<.9?float3(0,1,0):float3(1,0,0),n)),t2=cross(n,t1);
        float2 fxy=fa.rg*2-1,bxy=(fb.rg*2-1)*gH2bBump;
        // mips shorten xy (box mean, not renormalised) -> z grows -> far surfaces flatten instead of aliasing
        float3 nfs=normalize(fxy.x*t1+fxy.y*t2+sqrt(saturate(1-dot(fxy,fxy)))*n);
        float3 nf=normalize(bxy.x*t1+bxy.y*t2+sqrt(saturate(1-dot(bxy,bxy)))*n);
        float3 nb=normalize(n+(nf-n)*.35);
        float3 Esun=gH2Sun*sunVis;
        float wrapL=saturate((dot(nf,L)+.3)/1.3);
        float3 diffuse=alb/3.14159265*Esun*wrapL+alb*ao*env*.9*gFillGain;
        float3 Hh=normalize(V+L);
        // fuzz: Charlie 1 / alpha = 2 -> D = 4 sin^2 / 2pi
        float nhb=saturate(dot(nb,Hh)),nlb=saturate(dot(nb,L)),nvb=saturate(dot(nb,V));
        float sb=max(1-nhb*nhb,1e-6);
        float fuzz=4*sb/6.2831853/max(4*(nlb+nvb-nlb*nvb),1e-3)*nlb*gH2bFuzz;
        // glints: Charlie 1 / alpha = 6 -> D = 8 sin^6 / 2pi
        float nh=saturate(dot(nfs,Hh)),nlS=saturate(dot(nfs,L)),nvS=saturate(dot(nfs,V));
        float sg=max(1-nh*nh,1e-6);
        float glint=tip*8*sg*sg*sg/6.2831853/max(4*(nlS+nvS-nlS*nvS),1e-3)*nlS*gH2bGlint;
        float cfs=dot(-V,L),g=.6;
        float hg=(1-g*g)/(12.5663706*pow(max(1+g*g-2*g*cfs,1e-4),1.5));
        float forward=tip*hg*saturate(dot(n,L)+.3)*gH2bForward;
        float3 skyFuzz=.15*alb*ao*env*pow(1-nvb,4)*gFillGain;
        result=diffuse+Esun*(fuzz*float3(.5,.48,.46)+glint+forward)+skyFuzz;
        dbgTip=tip;dbgSheen=dot(Esun*(glint+forward),1./3);dbgAlb=alb;
    }
    if(diag)return float4(0,.25,0,1);                                                  // dark green: valid
    if(gFillDebug>7.5)return float4(ssW,gSSOn,0,1);                                  // section 237: R screen-space share (0 = cubemap)
    if(gFillDebug>6.5)return float4(saturate(abs(dbgNM)*2),gFillNM>0 ? .15 : 0,1);   // section 191: normal map |x| |y| at this UV
    if(gFillDebug>5.5)return float4(gloss,1);                                         // section 189: sky gloss only (x its gain)
    if(gFillDebug>4.5)return float4(saturate(dbgAlb.g*12),dbgTip,saturate(dbgSheen),1);   // H2b: R albedo x12 / G tip mask / B sun sheen
    if(gFillDebug>3.5)return float4(sunVis,saturate(dot(n,L)),gH2SunOn,1);   // H2a: R sun visibility / G N.L / B sun pass on
    if(gFillDebug>1.5)return float4(ao,visR,saturate(sh.x*.28209479),1);   // AO / reflected visibility / open fraction
    result=max(result,0);
    // C1d (section 117): alpha 1 -- CSP BlendAdd weights the source by its alpha (alpha 0 added nothing at any gain)
    return float4(result,1);
}
