float3 optDecode(float2 p) {
    float3 n=float3(p,1-abs(p.x)-abs(p.y));
    if(n.z<0)n.xy=(1-abs(n.yx))*float2(n.x>=0?1:-1,n.y>=0?1:-1);
    return normalize(n);
}
float optSH(float4 coefficients,float3 direction) {
    return saturate(dot(coefficients,float4(.28209479,.48860251*direction)));
}
// section 247: the frame mean of the scene copy, robust to non-finite texels. One inf texel (an fp16 overflow of a lamp at
// night) turns the hardware 1x1 mip into inf -> ghost knee inf (no emitter restore), debug colours NaN (black screen).
// 16 taps at max mip - 3 (~128 px blocks); a non-finite block is left out.
bool optFinite(float x){return (asuint(x)&0x7f800000)!=0x7f800000;}
float optFrameLum() {
    float lod=max(gOptSceneMaxMip-3,0),s=0,k=0;
    [unroll]for(int y=0;y<4;y++)[unroll]for(int x=0;x<4;x++) {
        float l=dot(txOptScene.SampleLevel(samLinearClamp,float2(.125+.25*x,.125+.25*y),lod).rgb,float3(.2126,.7152,.0722));
        if(optFinite(l)){s+=max(l,0);k+=1;}
    }
    return k>0?s/k:0;
}
#if OPT_LIGHTING
// section 231d: the engine cascade shadow lookup of E-A0 / E-A1 (e1SunFill engineShadowVis, sections 165-169), FINEST
// cascade that contains the point. The template's getApproximateSceneShadow reads only cascade 3, whose texel spans the
// whole helmet interior -> the reflection darkened evenly instead of showing the edge (game, section 231c). Input: the
// ABSOLUTE world position (section 168: PosC + gCameraPosition works, PosC alone falls outside cascades 0-2).
static int optShadowCascade=-1;   // section 231e: the cascade the last lookup used (debug 31)
float optEngineShadow(float3 worldPos) {
    float3 t0=mul(float4(worldPos,1),__inner_ksShadowMatrix0).xyz;
    float3 tc[4];
    tc[0]=t0;
    tc[1]=t0*__inner_shadowsMatrixModifier1M+__inner_shadowsMatrixModifier1A;
    tc[2]=t0*__inner_shadowsMatrixModifier2M+__inner_shadowsMatrixModifier2A;
    tc[3]=t0*__inner_shadowsMatrixModifier3M+__inner_shadowsMatrixModifier3A;
    int cascade=-1;
    [unroll]for(int i=3;i>=0;--i)if(all(abs(tc[i].xy)<1))cascade=i;
    optShadowCascade=cascade;
    float v=1;
    if(cascade>=0) {
        float3 t=tc[0];float bias=__inner_shadowsBias.x;
        if(cascade==1){t=tc[1];bias=__inner_shadowsBias.y;}
        else if(cascade==2){t=tc[2];bias=__inner_shadowsBias.z;}
        else if(cascade==3){t=tc[3];bias=__inner_shadowsBias.w;}
        float2 uv=t.xy*float2(.5,-.5)+.5;
        float cmp=t.z-bias;   // the sample point sits in free air (offset toward the sun): plain cascade bias
        v=.25*(__inner_txShadowArray.SampleCmpLevelZero(samShadow,float3(uv,cascade),cmp,int2(-1,-1))
            +__inner_txShadowArray.SampleCmpLevelZero(samShadow,float3(uv,cascade),cmp,int2( 1,-1))
            +__inner_txShadowArray.SampleCmpLevelZero(samShadow,float3(uv,cascade),cmp,int2(-1, 1))
            +__inner_txShadowArray.SampleCmpLevelZero(samShadow,float3(uv,cascade),cmp,int2( 1, 1)));
    }
    return v;
}
float4 main(PS_IN pin) {
    float4 hit=txOptHit.SampleLevel(samPointClamp,pin.Tex,0);
    if(hit.a<.5)return 0;
    float4 surface=txOptSurface.SampleLevel(samPointClamp,pin.Tex,0);
    float4 material=txOptMaterial.SampleLevel(samLinearClamp,pin.Tex,0);
    float ao=saturate(txOptAO.SampleLevel(samPointClamp,pin.Tex,0).a);
    // section 218: Surface.a < 0 = back face hit. FRAME_MAIN back face = inner side of the outer shell: dark, matte, no native
    float specStrength=surface.a<0?-1-surface.a:surface.a;
    bool shellInside=surface.a<0 && (int)hit.a==1 && gOptFrameBackOn>.5;
    if(shellInside){material.rgb=gOptFrameBackAlbedo;specStrength=0;}
    // R-5a (section 230): the reflected interior uses the SAME diffuse as the housing seen directly (H2a: txD x ksDiffuse,
    // the engine's own units). The material bake stores pow(txD, 2.2); undo it and apply the mesh's ksDiffuse by hit id.
    // Off (gOptR5 0) = the old linear albedo (A/B until accepted).
    float3 albedo=material.rgb,engineAmbient=0;
    int hitId=clamp((int)hit.a,1,8);
    bool bandMat=gOptBandMat>.5 && hitId==2 && !shellInside;   // R-5b (section 233)
    if(gOptR5>.5 && !shellInside) {
        int id=hitId;
        float kd=id<=4?gOptKdA[id-1]:gOptKdB[id-5],ka=id<=4?gOptKaA[id-1]:gOptKaB[id-5];
        float3 txD=pow(max(material.rgb,0),1/2.2);
        // R-5b (section 233): the fabric as the engine draws it now (E-1 CSP cloth: our flat input txDiffuse x ksDiffuse =
        // brightness), not the legacy striped texture; mirror specular off (cloth sheen, no Blinn)
        if(gOptFabricFlat>.5 && id==3){txD=gOptFabricTxD;specStrength=0;}
        albedo=txD*kd;
        // R1b black rubber (section 192): band albedo is physical (albedo / pi = the engine's txD x ksDiffuse units). The
        // engine ambient keeps the native txD x ksAmbient, as on the band seen directly.
        if(bandMat)albedo=gOptBandAlbedo/3.14159265;
        // the engine's own uniform ambient on the housing (txD x ksAmbient x ambient colour; kept on the native meshes,
        // section 122): the direct view always has it, so the reflection gets it too (canvas template cbLighting)
        engineAmbient=txD*ka*max(gAmbientColor,0)*gOptEngineAmbientK;
    }
    float3 n=optDecode(surface.rg);
    float4 visibilitySH=txOptSH.SampleLevel(samPointClamp,pin.Tex,0);
    float aperture=optSH(visibilitySH,gOptLocalLight);
    // L1 visibility has broad lobes: its reconstructed sun value can leak
    // behind the helmet opening. Use the canonical helmet/camera forward axis,
    // not the surface normal or current screen position, to bound that lobe.
    float3 opening=normalize(gOptOpeningLocal),up=normalize(gOptWorldUpLocal);
    float openingSun=smoothstep(gOptOpeningCosLo,
        max(gOptOpeningCosHi,gOptOpeningCosLo+.001),dot(opening,gOptLocalLight));
    // Integral of L1 visibility against the upper hemisphere cosine kernel.
    // Ground-facing apertures cannot borrow brightness from the front image
    // (wheel/headlights). This is a sky-access estimate, not local-light capture.
    float openingSky=1-smoothstep(.15,.85,-dot(opening,up));
    float skyAccess=saturate(dot(visibilitySH,float4(.28209479,.32573501*up)))*openingSky;
    float openFraction=saturate(visibilitySH.x*.28209479);
    float external=txOptSunVisibility.SampleLevel(samPointClamp,float2(.5,.5),0).r;
    // section 220: the reflected interior is lit like the interior seen directly (H2a): one BVH shadow ray per texel of a
    // reduced copy of the reflection bake (visorOpticsSunVis.hlsl, glass / band transmission included), x the same external
    // (car / track) scalar. The old gate -- L1 SH aperture x a smoothstep cone around the fixed helmet forward axis -- cut
    // the reflected sun at head angles where the BVH still lets it in. Section 229: no toggle any more; the old gate is
    // only the fallback for the frames before the first trace is ready.
    // gOptTint (section 229) = the visor stack's T(active) / T(clear) at normal incidence (RGB): light that reaches the
    // interior through a tinted / coated visor; 1 for the clear visor (replaces the old TINT_R/G/B sliders).
    float oldGate=aperture*openingSun;
    float traced=0,entry=openingSun;
    if(gOptReflSunOn>.5) {
        float4 t=txOptReflSun.SampleLevel(samLinearClamp,pin.Tex,0);traced=t.a>1e-3?saturate(t.r/t.a):0;
        // indirect entry: the mean BVH sun visibility over the reflected interior (top MIP), smooth with the head angle
        float4 m=txOptReflSun.SampleLevel(samLinearClamp,float2(.5,.5),gOptReflSunMaxMip);
        entry=saturate((m.a>1e-4?m.r/m.a:0)*gOptBounceEntryK);
    }
    // section 222: with the traced sun the far occluders are per texel (screen-space ray); only the track raycast (G) is global
    // section 223: the track raycast is ALSO a one-point test (camera -> sun) and read 0 in the game while the sun reached
    // the interior: opt-in only (gOptReflTrackShadow), default 1
    float externalTrack=gOptReflTrackShadow>.5?txOptSunVisibility.SampleLevel(samPointClamp,float2(.5,.5),0).g:1;
    // section 231: WORLD shadows (grandstand roof, bridge, buildings, clouds). The BVH knows only the helmet, the screen-space
    // ray reaches gOptWorldShadowSkip (= SS ray length) and only what is on screen, the track raycast is opt-in -> the
    // reflected sun stayed lit in a grandstand's shadow while the direct housing (probe) went dark. The engine's shadow map
    // (template getApproximateSceneShadow: coarsest cascade + cloud shadow) is read per hit point at p + L x skip: with
    // parallel sun light that point is shadowed only by occluders FARTHER than skip, so the helmet / halo (BVH, SS ray)
    // are not counted twice and the coarse cascade never self-shadows the helmet.
    // section 231b: the shadow map read 1 everywhere in this canvas pass (game debug 26 B, sunlit = shade) -> not bound /
    // not filled here. The world shadow now comes from the engine-lit probe (visorOpticsSun B: the helmet exterior rendered
    // by the engine from the sun, measured / expected). A knee keeps it to LARGE occluders: a grandstand / bridge shades the
    // whole helmet (probe -> 0), a halo / pillar shades part of it (probe ~.6-.8) and is already per texel (screen ray).
    // section 231c: the probe is ONE number -> the whole reflection dimmed evenly while the head crossed the shadow edge
    // (game). The shadow map lookup was right but fed the wrong space: in a canvas (updateSceneWithShader) pass the
    // template helper takes the camera-SHIFTED world position (CSP weather volumetric_fog.fx: gCameraShiftedPosition +
    // camera-relative), not posC as in render.mesh. Map on = per texel (edge follows the hit point); off = probe scalar.
    float worldShadow=1;
    if(gOptWorldShadowMapOn>.5) {
        float3 lightW=normalize(mul(float4(gOptLocalLight,0),gOptPose).xyz);
        float3 worldPos=mul(float4(hit.xyz,1),gOptPose).xyz;   // absolute world (getWorldTransformationRaw)
        // section 231d: finest cascade per texel, then the cloud shadow alone from the template (cascade 3 x clouds would
        // bring the coarse blur back: getApproximateSceneShadow(p,true) / (p,false) = the cloud factor)
        float3 p=worldPos+lightW*gOptWorldShadowSkip;
        worldShadow=optEngineShadow(p);
        if(gOptWorldShadowClouds>.5) {
            float3 ps=p-worldPos+gCameraShiftedPosition+mul(float4(hit.xyz-gOptEyeLocal,0),gOptPose).xyz;
            float noCloud=getApproximateSceneShadow(ps,false);
            worldShadow*=noCloud>1e-3?saturate(getApproximateSceneShadow(ps,true)/noCloud):1;
        }
    } else if(gOptWorldShadowOn>.5) {
        worldShadow=saturate(txOptSunVisibility.SampleLevel(samPointClamp,float2(.5,.5),0).b/max(gOptWorldShadowKnee,1e-3));
    }
    float sunVis=(gOptReflSunOn>.5?traced*externalTrack:oldGate*external)*worldShadow;
    float3 worldN=normalize(mul(float4(n,0),gOptPose).xyz);
    float hemi=saturate(worldN.y*.5+.5);
    float frameLum=optFrameLum();   // section 247
    float3 sky=lerp(gOptHorizon,gOptSky,hemi);
    float skyLum=dot(sky,float3(.2126,.7152,.0722));
    // Night sky can be exactly zero. It supplies chroma, not ambient energy.
    sky=skyLum>.001?sky/max(skyLum,.001):float3(1,1,1);
    // Fill includes unresolved multiple bounces; retain AO contrast without
    // making a fully occluded single-bounce hemisphere extinguish the fill.
    float3 ambient=sky*frameLum*gOptAmbient*skyAccess
        *lerp(1,ao,saturate(gOptAmbientAO))*lerp(.35,1,hemi);
    // R-5a (section 230): ambient = the direct-view housing fill H1 (visorHousingFill.hlsl, C1e): the CSP reflection cubemap
    // integrated over the VISIBLE cone of this hit point (6 taps around the SH bent normal, weighted by the opening
    // visibility SH x cosine), x pi x AO -- same keys (H1 gain / mip / vis k / bent). Replaces frameLum (screen mean x sky
    // chroma), which knew neither the direction nor the night: the cubemap carries the sky, the sunlit car / ground and,
    // at night, the track and car lights. This pass binds 9 textures, so the template cubemap slot t13 is free.
    if(gOptR5>.5) {
        float3 shW=mul(float4(visibilitySH.yzw,0),gOptPose).xyz;
        float3 bent=dot(visibilitySH.yzw,visibilitySH.yzw)>1e-8?normalize(shW):worldN;
        bent=normalize(lerp(worldN,bent,saturate(gOptEnvBent)));
        if(gOptEnvSHOn>.5) {
            // R-5c (section 243): cosine-convolved L1 irradiance of the cubemap (visorEnvSH.hlsl) along the bent normal x AO;
            // chroma between the engine ambient colour (0, what the housing seen directly gets) and the cubemap's (1)
            float3 c0=txOptEnvSH.Load(int3(0,0,0)).rgb,cx=txOptEnvSH.Load(int3(1,0,0)).rgb;
            float3 cy=txOptEnvSH.Load(int3(2,0,0)).rgb,cz=txOptEnvSH.Load(int3(3,0,0)).rgb;
            float3 E=max(.88622693*c0+1.0233267*(cx*bent.x+cy*bent.y+cz*bent.z),0);
            float3 lw=float3(.2126,.7152,.0722);
            float3 amb=max(gAmbientColor,0);float al=dot(amb,lw),el=dot(E,lw);
            E=lerp(al>1e-6?amb/al*el:el.xxx,E,saturate(gOptEnvChroma));
            ambient=ao*E*gOptEnvGain;
        } else {
        float3 tA=normalize(cross(abs(bent.y)<.9?float3(0,1,0):float3(1,0,0),bent)),tB=cross(bent,tA);
        float3 envSum=0;float wSum=0;
        [unroll]for(int k=0;k<6;k++) {
            float a=k*1.0471976;
            float3 dir=k==0?bent:normalize(bent*.6+(tA*cos(a)+tB*sin(a))*.8);
            float w=saturate((.28209479*visibilitySH.x+.48860251*dot(shW,dir))*gOptEnvVisK)*saturate(dot(worldN,dir))+1e-4;
            envSum+=max(txReflectionCubemap.SampleLevel(samLinearSimple,float3(-dir.x,dir.y,dir.z),gOptEnvMip).rgb,0)*w;wSum+=w;
        }
        ambient=3.14159265*ao*envSum/wSum*gOptEnvGain;
        }
    }
    float nDotL=saturate(dot(n,gOptLocalLight));
    float3 direct=gOptSun*sunVis*nDotL*gOptTint;
    // Specular is viewed from the reflecting visor point, not directly from
    // the player's eye. Reconstruct its canonical local position from the
    // baked glass distance and capture projection, preserving the BVH hit.
    float2 ndc=pin.Tex*float2(2,-2)+float2(-1,1);
    float4 viewPoint=mul(float4(ndc,1,1),gOptBakeProjectionInverse);
    float3 localRay=mul(mul(float4(viewPoint.xyz,0),gOptBakeViewInverse),gOptBakePoseInverse).xyz;
    localRay*=rsqrt(max(dot(localRay,localRay),1e-20));
    float glassDistance=txOptGlass.SampleLevel(samPointClamp,pin.Tex,0).z;
    float3 toVisor=gOptEyeLocal+localRay*glassDistance-hit.xyz;
    float3 viewDirection=toVisor*rsqrt(max(dot(toVisor,toVisor),1e-20));
    float3 halfVector=viewDirection+gOptLocalLight;
    float halfLength=dot(halfVector,halfVector);
    halfVector*=rsqrt(max(halfLength,1e-20));
    float exponent=max(2/max(material.a*material.a,.001)-2,0);
    float specular=halfLength>1e-12 && dot(n,viewDirection)>0
        ? max(specStrength,0)*pow(saturate(dot(n,halfVector)),exponent)*nDotL : 0;
    // R-5b (section 233): the band's sun highlight = the direct view's R1b GGX (visorHousingFill: Trowbridge-Reitz,
    // Smith-Schlick G, Schlick F; D G F / (4 N.L N.V) x N.L) instead of the native narrow Blinn
    if(bandMat) {
        float nh=saturate(dot(n,halfVector)),nl=nDotL,nv=max(saturate(dot(n,viewDirection)),1e-3);
        float ra=max(gOptBandRough*gOptBandRough,.002),ra2=ra*ra;
        float dd=nh*nh*(ra2-1)+1;float bD=ra2/(3.14159265*dd*dd);
        float bk=ra*.5;float bG=nl/(nl*(1-bk)+bk)*nv/(nv*(1-bk)+bk);
        float bF=gOptBandF0+(1-gOptBandF0)*pow(1-saturate(dot(viewDirection,halfVector)),5);
        specular=halfLength>1e-12?bD*bG*bF/max(4*nl*nv,1e-4)*nl:0;
    }
    // The highlight carries light colour rather than diffuse albedo. Use
    // authored ksSpecular/gloss, with the same SH and external shadow masks.
    float3 highlight=gOptSun*sunVis*specular*gOptTint;
    // section 238: environment gloss on the REFLECTED frame / band = the direct view's H1 gloss (visorHousingFill.hlsl):
    // CSP cubemap along R (+ the section 237 screen-space frame, same half-res source) x Fresnel x visibility(R, SH) x
    // ksSpecular x H1 spec gain. Before, the band seen directly carried the cubemap / light streaks and its reflection none.
    // R reflects the ray from the visor point (viewDirection), not from the eye.
    float3 envGloss=0;float ssShare=0;
    if(gOptGlossOn>.5 && !shellInside && (hitId==1 || hitId==2) && dot(n,viewDirection)>0) {
        float3 Rl=reflect(-viewDirection,n);
        float3 Rw=normalize(mul(float4(Rl,0),gOptPose).xyz);
        float glossMip=hitId==2?gOptGlossMipBand:gOptGlossMipFrame;
        float3 envR=max(txReflectionCubemap.SampleLevel(samLinearSimple,float3(-Rw.x,Rw.y,Rw.z),glossMip).rgb,0);
        if(gOptSSOn>.5) {
            float z=dot(Rw,gOptSSLook);
            if(z>.02) {
                float2 su=float2(.5+dot(Rw,gOptSSSide)/z/gOptSSTan/gOptSSAspect*.5,.5-dot(Rw,gOptSSUp)/z/gOptSSTan*.5);
                float2 edge=saturate(min(su,1-su)/max(gOptSSEdge,1e-3));
                float4 s=txOptSSScene.SampleLevel(samLinearClamp,saturate(su),max(glossMip+gOptSSMipBias,0));
                ssShare=edge.x*edge.y*saturate(s.a)*saturate(z*5);
                envR=lerp(envR,max(s.rgb,0)*gOptSSGain,ssShare);
            }
        }
        float visR=saturate(dot(visibilitySH,float4(.28209479,.48860251*Rl))*gOptEnvVisK);
        float F=.04+.96*pow(1-saturate(dot(n,viewDirection)),5);
        envGloss=envR*F*visR*(hitId==2?gOptGlossBand:gOptGlossFrame);
    }
    highlight+=envGloss;
    if((int)gOptDebug==32)return float4(envGloss*4,ssShare);
    // The indirect base is allowed at a shaded hit with an open hemisphere,
    // but is not an unconditional sunlight floor when the opening faces away.
    float3 bounce=gOptSun*gOptBounce*(gOptReflSunOn>.5?externalTrack:external)*entry*worldShadow
        *lerp(saturate(gOptBounceBase)*openFraction,1,aperture)*gOptTint;
    float3 radiance=albedo*(ambient+direct+bounce)+highlight+engineAmbient;
    // section 229: the native HDR source (a second camera capture of the interior added as local light) is removed;
    // night / local lighting is a later stage. Radiance alpha stays 0.
    if((int)gOptDebug==15)radiance=albedo*ambient;
    // section 220 debug 26: the reflected interior's sun gate (BVH traced x track raycast when on); section 229: the old
    // SH x opening cone gate is only the fallback before the first trace (red = fallback active)
    // debug 26 (section 231): R = final reflected sun gate, G = helmet / near (BVH x SS ray x track), B = world shadow (probe knee)
    if((int)gOptDebug==26)return float4(sunVis,gOptReflSunOn>.5?traced*externalTrack:0,worldShadow,0);
    // debug 31 (section 231e): cascade of the world shadow lookup (0 red / 1 green / 2 blue / 3 yellow / none grey) x (.25 + .75 shadow)
    if((int)gOptDebug==31) {
        float3 c=optShadowCascade==0?float3(1,0,0):optShadowCascade==1?float3(0,1,0):optShadowCascade==2?float3(0,0,1)
            :optShadowCascade==3?float3(1,1,0):float3(.5,.5,.5);
        return float4(c*(.25+.75*worldShadow),0);
    }
    // section 217: seen through the visor (Hit.a = id + .2 (1 - T)): attenuated by the glass / printed band crossing
    radiance*=saturate(1-5*frac(hit.a));
    return float4(radiance,0);
}
#else
float3 optHDR(float2 uv,float mip) {
    float3 c=txOptScene.SampleLevel(samLinearClamp,saturate(uv),min(mip,gOptSceneMaxMip)).rgb;
    return optFinite(dot(c,1))?clamp(c,0,65504):0;   // section 247: an inf / NaN texel is no light
}
float4 main(PS_IN pin) {
    float2 screenUV=pin.PosH.xy*gOptInvTarget;
    float depthMargin=1;   // section 218: debug 24 shows the rejection reasons instead of clipping
    // section 216: drawn after V-D the composite comes after the O1 depth claim of INT itself (equal depth), so the hardware
    // depth test is off; the housing in front of the visor is rejected here against the scene depth instead (as V-D does).
    if(gOptDepthTestOn>.5) {
        float sd=txOptSceneDepth.SampleLevel(samPointClamp,screenUV,0).r;
        if(gOptDepthReversed>.5)sd=1-sd;
        float sceneZ=sd>.99999?10000:gOptDepthNear*gOptDepthFar/max(gOptDepthFar-sd*(gOptDepthFar-gOptDepthNear),1e-7);
        depthMargin=sceneZ-(dot(pin.PosC,gOptCameraLook)-gOptDepthTolerance);
        if((int)gOptDebug!=24)clip(depthMargin);
    }
    float3 n=normalize(pin.NormalW),v=normalize(-pin.PosC);
    float cosine=saturate(abs(dot(n,v))),f=.04+.96*pow(1-cosine,5);
    // R-2' (section 226): the visor layer stack's angle LUT (visorStackLut.hlsl), rows 0-2 active stack, 4-6 clear
    float lutX=(cosine*15+.5)/16;
    #ifdef OPT_TRANSMIT
    // coat on: the transmitted scene x T(coat) / T(clear), one multiply draw (the clear stack is what the scene already is)
    float3 tActive=txOptStack.SampleLevel(samLinearClamp,float2(lutX,2.5/8),0).rgb;
    float3 tClear=txOptStack.SampleLevel(samLinearClamp,float2(lutX,6.5/8),0).rgb;
    return float4(saturate(tActive/max(tClear,1e-3)),1);
    #endif
    float3 stackR1=f,stackG=f*f*(1-f)*(1-f)*.8;
    if(gOptStackOn>.5) {
        stackR1=txOptStack.SampleLevel(samLinearClamp,float2(lutX,.5/8),0).rgb;
        stackG=txOptStack.SampleLevel(samLinearClamp,float2(lutX,1.5/8),0).rgb;
    }
    float2 nXY=float2(dot(n,gOptCameraSide),-dot(n,gOptCameraUp));
    float eyeDistance=max(length(pin.PosC),.01);
    float3 result=0,exterior=0;float2 bakeUV=screenUV;float4 hit=0;
    // section 223: no return inside the nested branch (fxc X4000 'potentially uninitialized'); decided here, returned below
    float4 early=0;bool earlyOut=false;
    if(gOptInteriorReady>.5 && gOptTier>.5) {
        float3 localPoint=mul(float4(pin.PosC+gOptEye,1),gOptPoseInverse).xyz;
        float3 canonical=mul(float4(localPoint,1),gOptBakePose).xyz-gOptBakeEye;
        float3 p=mul(float4(canonical,0),gOptBakeView).xyz;
        float4 projected=mul(float4(p,1),gOptBakeProjection);
        bakeUV=float2(projected.x/projected.w*.5+.5,.5-projected.y/projected.w*.5);
        float4 glass=txOptGlass.SampleLevel(samPointClamp,bakeUV,0);
        float depthTolerance=max(.002,2*fwidth(length(canonical))*gOptBakeScale);
        bool valid=projected.w>0 && all(bakeUV>=0) && all(bakeUV<=1)
            && glass.a>.5 && abs(glass.z-length(canonical))<depthTolerance;
        // section 218 debug 24: why a visor pixel gets no reflection. red = housing depth test, yellow = outside the bake
        // view / no glass texel, magenta = glass distance mismatch (brightness = mismatch / tolerance), green = valid.
        if((int)gOptDebug==24) {
            float mismatch=abs(glass.z-length(canonical))/depthTolerance;
            float3 c=depthMargin<0?float3(1,0,0):!(projected.w>0 && all(bakeUV>=0) && all(bakeUV<=1) && glass.a>.5)?float3(1,1,0)
                :mismatch>=1?float3(1,0,1)*saturate(.3+.1*mismatch):float3(0,saturate(.3+.7*mismatch),0);
            early=float4(c*max(1,optFrameLum()),1);earlyOut=true;
        }
        // Add optics only once on the nearest INT sheet, including glare.
        // section 246: outside the bake view / no glass texel = no interior here, but the ghost of the scene still applies;
        // a glass distance mismatch (another sheet of the INT mesh) still leaves, so nothing is added twice
        else if(!valid)earlyOut=glass.a>.5 && projected.w>0 && all(bakeUV>=0) && all(bakeUV<=1);
        else {
            float4 surface=txOptSurface.SampleLevel(samPointClamp,bakeUV,0);
            float2 reflectionUV=bakeUV+gOptEyeDeltaProjection/max(surface.z+eyeDistance,.02);
            hit=txOptHit.SampleLevel(samPointClamp,reflectionUV,0);
            float virtualDistance=max(surface.z+eyeDistance,.02);
            float2 shift=nXY*gOptThickness/max(virtualDistance*cosine,.01)*gOptProjectionScale;
            // R-1' (section 215): the eye's own lens -- elliptic pupil-bundle blur, already applied in bake space. Section 219:
            // the only reflection model; the legacy MIP blur is gone, nothing is drawn until the lens chain is ready.
            float3 reflection=0,doubleImage=0;float exteriorW=0;
            if(gOptLensOn>.5) {
                float4 lens=txOptLensBlur.SampleLevel(samLinearClamp,reflectionUV,0);
                reflection=lens.rgb;exteriorW=lens.a;
                doubleImage=txOptLensBlur.SampleLevel(samLinearClamp,reflectionUV+shift,0).rgb;
            }
            // R-3 (section 227): a reflected ray that leaves the helmet sees the far exterior, not blurred (the eye is focused
            // there); the blurred weight (lens alpha) holds the exit T and lets the defocused near interior cover it.
            // Section 228: the cubemap is sampled in bake space (visorOpticsExterior.hlsl) -- this shader's 14+ user textures
            // occupy t13 = the template's cubemap slot, so it must never touch txReflectionCubemap. Through the glass (-1) it
            // also crossed the visor body once: x T(active) / T(clear) of the stack (the bake's T is the clear crossing).
            if(gOptExteriorOn>.5 && exteriorW>1e-4) {
                float3 env=max(txOptExterior.SampleLevel(samLinearClamp,reflectionUV,0).rgb,0);
                float3 tint=1;
                if(gOptStackOn>.5 && hit.a>-1.5) {
                    tint=saturate(txOptStack.SampleLevel(samLinearClamp,float2(lutX,2.5/8),0).rgb
                        /max(txOptStack.SampleLevel(samLinearClamp,float2(lutX,6.5/8),0).rgb,1e-3));
                }
                exterior=env*tint*exteriorW*gOptExteriorGain;
                result+=exterior*(stackR1+stackG*gOptDoubleGain);
            }
            // R-2' (section 226): first surface R1 + everything behind it G (the second-surface double image, shifted by the
            // thickness), both from the layer stack. Legacy (no LUT yet): Schlick F0 .04 and the old F^2 double image.
            result+=max(reflection,0)*stackR1*gOptReflectionGain
                +max(doubleImage,0)*stackG*gOptDoubleGain;
        }
    }
    if(earlyOut)return early;
    float3 interior=result;
    // section 241 debug 33: Weber contrast of the interior reflection over the background behind it (luminance ratio),
    // grey = ratio x 10 (white = 10 %), red = above 10 %. Physical overcast estimate: face over road ~3-6 %, liner ~0.5 %,
    // anything over the sky < 0.5 %.
    if((int)gOptDebug==33) {
        float3 lw=float3(.2126,.7152,.0722);
        float back=dot(max(optHDR(screenUV,0),0),lw);
        float c=dot(max(interior,0),lw)/max(back,1e-5);
        return float4(float3(saturate(c*10),saturate(c*10)*(c>.1?0:1),saturate(c*10)*(c>.1?0:1))*max(1,optFrameLum()),1);
    }
    // Legacy E1 dust / smudge / scratch glare removed (docs/RAINFX_V2_TRAIL_REVIEW3.md section 107): the COAT scratch / dust
    // (rainVisorLayer.hlsl S1) replaces it.
    float sunVis=txOptSunVisibility.SampleLevel(samPointClamp,float2(.5,.5),0).r;
    // G-2 EXTERNAL GHOST (section 245): the visor's double internal reflection of the scene ahead. Light that entered the
    // shell reflects at the inner surface (from inside), again at the outer surface / coating (from inside), and leaves
    // toward the eye beside the direct image:
    //   ghost / direct = R_inner x R_outer(inside) ~ R1 x G / (1 - R1)^2   (stack LUT at this angle; G = T_i^2 R_o + body
    //   absorption both ways) -> ~0.25 % for clear PC, far more behind a mirror coating. Visible only for sources
    //   hundreds of times brighter than their surroundings. Section 249: those are drawn ANALYTICALLY -- picking emitters
    //   out of the game HDR (sections 246-248: knee, local contrast) caught lit faces / sky as well (game).
    // Separation: in a curved shell of thickness t the two reflections land s = 2 t tan(theta_r) apart along the surface,
    // where the normal has turned by s x curvature -> angular offset ~ 4 t tan(theta_r) x curvature, in the plane of
    // incidence (zero at normal incidence; a flat sheet gives no separation at infinity). Curvature per pixel from the
    // screen derivatives of the visor normal. In focus with the scene (mip 0): the eye is focused far.
    float3 ghostResult=0;float ghostPx=0;
    if(gOptGhostOn>.5) {
        float sinI=sqrt(saturate(1-cosine*cosine)),sinR=sinI/max(gOptPCN,1.01);
        float tanR=sinR/sqrt(max(1-sinR*sinR,1e-4));
        float curvature=sqrt((dot(ddx(n),ddx(n))+dot(ddy(n),ddy(n)))/max(dot(ddx(pin.PosC),ddx(pin.PosC))+dot(ddy(pin.PosC),ddy(pin.PosC)),1e-12));
        float delta=4*gOptThickness*tanR*min(curvature,50)*gOptGhostGeometry;   // radians
        float2 dir=dot(nXY,nXY)>1e-8?normalize(nXY):0;
        float3 ratio=stackR1*stackG/max((1-stackR1)*(1-stackR1),.05);
        // Angular offsets are kept in screen axes (x right, y down, radians); UV = angle x gOptProjectionScale. The camera
        // side axis (up x look) points LEFT (section 250c): right = -side, down = -up.
        float3 right=-gOptCameraSide,down=-gOptCameraUp,view=normalize(pin.PosC);
        float2 aCurve=float2(-dir.x,dir.y)*delta;
        // section 251 (G-3b): WEDGE. Optically corrected visors taper (and tear-off / insert sheets sit tilted): two faces at
        // angle alpha turn the twice-reflected light by ~2 n alpha, in ONE direction over the whole view (the regular ghost
        // direction of the reference). gOptGhostWedge = alpha (deg), gOptGhostWedgeAngle = its screen direction (0 right,
        // 90 up). Added to the curvature term of each layer, scaled with the layer's face distance.
        float wa=radians(gOptGhostWedgeAngle);
        float2 aWedge=2*gOptPCN*radians(gOptGhostWedge)*float2(cos(wa),-sin(wa));
        // ASTIGMATISM: the ghost passes two extra curved reflections -> out of focus, elliptic (a visor is curved across far
        // more than up / down). Stretch S = major / minor at the same area (r^2 kept), major axis at gOptGhostStretchAngle.
        float sa=radians(gOptGhostStretchAngle);float2 major=float2(cos(sa),-sin(sa)),minor=float2(-major.y,major.x);
        float stretch=sqrt(max(gOptGhostStretch,1));
        float r=max(radians(gOptGhostSunBlur),.00465),ra=r*stretch,rb=r/stretch;
        float sunExternal=txOptSunVisibility.SampleLevel(samPointClamp,float2(.5,.5),0).r;
        float3 Ls=gOptLightWorld-view;float2 sunA=float2(dot(Ls,right),dot(Ls,down));   // sun - view, screen angles
        float4 lampR[16]={gOptLR0,gOptLR1,gOptLR2,gOptLR3,gOptLR4,gOptLR5,gOptLR6,gOptLR7,gOptLR8,gOptLR9,gOptLR10,gOptLR11,gOptLR12,gOptLR13,gOptLR14,gOptLR15};
        float4 lampW[16]={gOptLW0,gOptLW1,gOptLW2,gOptLW3,gOptLW4,gOptLW5,gOptLW6,gOptLW7,gOptLW8,gOptLW9,gOptLW10,gOptLW11,gOptLW12,gOptLW13,gOptLW14,gOptLW15};
        float lampT=max(optFrameLum()*gOptGhostLightThreshold,1e-4);
        // section 251 (G-3c): LAYERS. k = 0: the visor's own pair (stack ratio). k = 1..gOptGhostTearoffs: the visor's outer
        // face with tear-off sheet k's outer face, k x gOptGhostTearoffGap apart -> offset x (k gap / t); its colour = the
        // sheet's hard / AR coating, one thin layer (n 1.45, d = gOptGhostCoatingNm x (1 + spread (k - 1))) on PET (1.65),
        // Airy reflectance at 610 / 550 / 465 nm and this angle; lost twice through the sheets in front of it.
        float3 ghostIn=0;
        float sinC=sinI/1.45,cosC=sqrt(saturate(1-sinC*sinC));
        [unroll]for(int k=0;k<5;k++) {
            if(k>(int)gOptGhostTearoffs+.01)break;
            float scale=k==0?1:k*gOptGhostTearoffGap/max(gOptThickness,1e-4);
            float2 aK=(aCurve+aWedge)*scale;
            float3 ratioK=ratio;
            if(k>0) {
                float d=gOptGhostCoatingNm*(1+gOptGhostCoatingSpread*(k-1));
                float r1=(1-1.45)/(1+1.45),r2=(1.45-1.65)/(1.45+1.65);
                float3 ph=4*3.14159265*1.45*d*cosC/float3(610,550,465);
                float3 cs=cos(ph);
                float3 Rf=(r1*r1+r2*r2+2*r1*r2*cs)/(1+r1*r1*r2*r2+2*r1*r2*cs);
                ratioK=stackR1*Rf*pow(1-Rf,2*(k-1));
            }
            // sun (analytic): angular distance of the sun from this layer's source direction, in the ellipse axes
            float2 dA=sunA-aK;
            float u=dot(dA,major),v=dot(dA,minor);
            float sunG=dot(gOptLightWorld,view)>0?exp(-(u*u/(ra*ra)+v*v/(rb*rb)))/(3.14159265*ra*rb):0;   // sun ahead only
            // section 252: sun and lamps carry their own gains (sun: GHOST_SUN_GAIN, lamps: GHOST_GAIN); same cost
            float3 layerIn=gOptSun*sunExternal*sunG*gOptGhostSunGain;
            // lamps (scene image inside the lamp boxes), blurred along the major axis
            float2 su=screenUV+aK*gOptProjectionScale;float lw=0;
            [unroll]for(int li=0;li<16;li++) {
                if(lampW[li].a>.5 && all(su>=lampR[li].xy) && all(su<=lampR[li].zw))lw=max(lw,lampW[li].x);
            }
            if(lw>0) {
                float3 acc=0;float wsum=0;
                int taps=stretch>1.01?5:1;
                for(int ti=0;ti<taps;ti++) {
                    float o=taps>1?(ti-2)*.5:0;
                    float3 src=optHDR(su+major*o*ra*gOptProjectionScale,gOptGhostLightBlur);
                    float lum=dot(src,float3(.2126,.7152,.0722));
                    float w=exp(-o*o);
                    acc+=src*saturate((lum-lampT)/lampT)*w;wsum+=w;
                }
                layerIn+=acc/wsum*lw*gOptGhostLightGain*gOptGhostGain;
            }
            ghostIn+=layerIn*ratioK;
        }
        float2 off=(aCurve+aWedge)*gOptProjectionScale;
        ghostResult=ghostIn;
        result+=ghostResult;
        ghostPx=length(off/gOptInvTarget);
    }
    if(gOptDebug>.5) {
        int mode=(int)gOptDebug;float3 debug=0;
        if(mode==1) {int id=(int)hit.a;debug=id==1?float3(1,.1,0):id==2?float3(0,1,0):id==3?float3(0,.2,1):id==4?float3(1,1,0):id==5?float3(1,0,1):0;}
        if(mode==2)debug=txOptAO.SampleLevel(samPointClamp,bakeUV,0).aaa;
        if(mode==3)debug=optSH(txOptSH.SampleLevel(samPointClamp,bakeUV,0),gOptLocalLight).xxx;
        // Radiance is already HDR. Compressing it here causes a second
        // tonemap in the game and hides even bright reflected surfaces.
        if(mode==10 || mode==26 || mode==31 || mode==32)return float4(max(txOptRadiance.SampleLevel(samLinearClamp,bakeUV,0).rgb,0),1);   // 31: section 231e
        if(mode==12)return float4(max(interior,0),1);
        if(mode==13)return float4(max(result-interior,0),1);
        if(mode==15)return float4(max(txOptRadiance.SampleLevel(samLinearClamp,bakeUV,0).rgb,0),1);
        // section 245: 17 = ghost x 100 (visibility relative to a direct image of the same brightness), 18 = separation:
        // R px / 64, G ghost / direct ratio x 100
        if(mode==17)return float4(max(ghostResult,0)*100,1);
        // section 250c debug 34: lamp regions sent to the shader (green outlines) over the ghost x 100
        if(mode==34) {
            float4 mR[16]={gOptLR0,gOptLR1,gOptLR2,gOptLR3,gOptLR4,gOptLR5,gOptLR6,gOptLR7,gOptLR8,gOptLR9,gOptLR10,gOptLR11,gOptLR12,gOptLR13,gOptLR14,gOptLR15};
            float4 mW[16]={gOptLW0,gOptLW1,gOptLW2,gOptLW3,gOptLW4,gOptLW5,gOptLW6,gOptLW7,gOptLW8,gOptLW9,gOptLW10,gOptLW11,gOptLW12,gOptLW13,gOptLW14,gOptLW15};
            debug=max(ghostResult,0)*100;
            float2 px=screenUV/gOptInvTarget;
            [unroll]for(int mi=0;mi<16;mi++) {
                if(mW[mi].a<.5)continue;
                float2 a0=mR[mi].xy/gOptInvTarget,a1=mR[mi].zw/gOptInvTarget;
                bool inside=all(px>=a0-1.5) && all(px<=a1+1.5);
                bool edge=inside && (min(abs(px.x-a0.x),abs(px.x-a1.x))<1.5 || min(abs(px.y-a0.y),abs(px.y-a1.y))<1.5);
                if(edge)debug=float3(0,1,0);
            }
        }
        if(mode==18)debug=float3(saturate(ghostPx/64),saturate(dot(stackR1*stackG/max((1-stackR1)*(1-stackR1),.05),1./3)*100),0);
        // C0 (TRAIL_REVIEW3 section 113): reflected rays that hit nothing inside the helmet = they leave through the opening /
        // another part of the visor -> the EXTERIOR is what the eye sees there (orange); interior hits grey
        // R-0 (section 215): misses split by class -- orange: leaves through the visor glass (EXT crossing), cyan: through the
        // opening, red: interior beyond the trace range, magenta: incomplete traversal, dark orange: old bake (no class)
        if(mode==20)debug=hit.a>.5?(frac(hit.a)>.001?float3(.1,.25,1)*(1-5*frac(hit.a))+float3(.05,.05,.2):float3(.08,.08,.08)):hit.a>-.5?float3(.4,.15,0):hit.a>-1.5?float3(1,.35,0)
            :hit.a>-2.5?float3(0,.8,1):hit.a>-3.5?float3(1,0,0):float3(1,0,1);
        if(mode>=21 && mode<=22) {
            float4 m=txOptLens.SampleLevel(samPointClamp,bakeUV,0);   // smoothed covariance (section 216)
            float k=txOptPupil.Load(int3(0,0,0)).r*gOptLensScale;k*=k;
            float E=m.x*k,F=m.y*k,G=m.z*k,h=sqrt(max(.25*(E-G)*(E-G)+F*F,0));
            float sMajor=sqrt(max(.5*(E+G)+h,0)),sMinor=sqrt(max(.5*(E+G)-h,0));
            // 21: major semi-axis (bake px) / 64, 22: hue = major-axis direction, saturation = anisotropy
            if(mode==21)debug=saturate(sMajor/64).xxx;
            if(mode==22) {
                float ang=.5*atan2(2*F,E-G);float aniso=saturate(1-sMinor/max(sMajor,1e-4));
                float3 hue=saturate(abs(frac(ang/3.14159265+float3(0,2./3,1./3))*6-3)-1);
                debug=lerp(float3(.5,.5,.5),hue,aniso);
            }
        }
        // section 218 debug 25: hit face. yellow = FRAME_MAIN front, red = FRAME_MAIN back (shell inside), purple = other back
        if(mode==25) {
            float4 h=txOptHit.SampleLevel(samPointClamp,bakeUV,0);float sa=txOptSurface.SampleLevel(samPointClamp,bakeUV,0).a;
            debug=h.a<.5?0:(int)h.a==1?(sa<0?float3(1,0,0):float3(1,1,0)):(sa<0?float3(.5,0,1):float3(.1,.1,.1));
        }
        // section 223 debug 27: the global external sun scalar, R = full (screen sun test / probe / raycast), G = track raycast
        if(mode==27)debug=float3(txOptSunVisibility.SampleLevel(samPointClamp,float2(.5,.5),0).rg,0);
        // section 226 debug 28: the stack LUT over the screen (x = cos 0..1; rows R1, G, T active, -, R1, G, T clear) x 4
        if(mode==28)debug=txOptStack.SampleLevel(samPointClamp,screenUV,0).rgb*4;
        if(mode==23)debug=(txOptPupil.Load(int3(0,0,0)).r/8).xxx;
        // section 227: 29 = the exterior radiance reaching the eye side (before R1 / G), 30 = the blurred exterior weight
        if(mode==29)return float4(max(exterior,0),1);
        if(mode==30)debug=txOptLensBlur.SampleLevel(samLinearClamp,bakeUV,0).aaa;
        // Unit diagnostic colours must use the scene's HDR energy before
        // game exposure, as in the existing E1 geometry diagnostics.
        debug*=max(1,optFrameLum());   // section 247
        return float4(debug,1);
    }
    // Reject empty contributions, rather than touching every visor pixel
    // with an alpha-zero draw in the temporal pipeline.
    if(!any(result>0))discard;
    return float4(max(result,0),0); // Scene-linear HDR, premultiplied additive.
}
#endif
