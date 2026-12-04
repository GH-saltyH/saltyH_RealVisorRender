float3 optDecode(float2 p) {
    float3 n=float3(p,1-abs(p.x)-abs(p.y));
    if(n.z<0)n.xy=(1-abs(n.yx))*float2(n.x>=0?1:-1,n.y>=0?1:-1);
    return normalize(n);
}
float optSH(float4 coefficients,float3 direction) {
    return saturate(dot(coefficients,float4(.28209479,.48860251*direction)));
}
#if OPT_LIGHTING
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
    // the reflected sun at head angles where the BVH still lets it in. It stays only as the fallback before the first trace.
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
    float sunVis=gOptReflSunOn>.5?traced*externalTrack:oldGate*external;
    float3 worldN=normalize(mul(float4(n,0),gOptPose).xyz);
    float hemi=saturate(worldN.y*.5+.5);
    float4 average=txOptScene.SampleLevel(samLinearClamp,float2(.5,.5),gOptSceneMaxMip);
    float frameLum=dot(max(average.rgb,0),float3(.2126,.7152,.0722));
    float3 sky=lerp(gOptHorizon,gOptSky,hemi);
    float skyLum=dot(sky,float3(.2126,.7152,.0722));
    // Night sky can be exactly zero. It supplies chroma, not ambient energy.
    sky=skyLum>.001?sky/max(skyLum,.001):float3(1,1,1);
    // Fill includes unresolved multiple bounces; retain AO contrast without
    // making a fully occluded single-bounce hemisphere extinguish the fill.
    float3 ambient=sky*frameLum*gOptAmbient*skyAccess
        *lerp(1,ao,saturate(gOptAmbientAO))*lerp(.35,1,hemi);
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
    // The highlight carries light colour rather than diffuse albedo. Use
    // authored ksSpecular/gloss, with the same SH and external shadow masks.
    float3 highlight=gOptSun*sunVis*specular*gOptTint;
    // The indirect base is allowed at a shaded hit with an open hemisphere,
    // but is not an unconditional sunlight floor when the opening faces away.
    float3 bounce=gOptSun*gOptBounce*(gOptReflSunOn>.5?externalTrack:external)*entry
        *lerp(saturate(gOptBounceBase)*openFraction,1,aperture)*gOptTint;
    float3 radiance=material.rgb*(ambient+direct+bounce)+highlight;
    float coverage=0;
    if(gOptNativeReady>.5 && !shellInside) {
        // Subtract in helmet space before rotating. Subtraction of large
        // track-space positions loses millimetres and breaks the depth test.
        float3 relative=mul(float4(hit.xyz-gOptSourceOriginLocal,0),gOptPose).xyz;
        float3 sourcePoint=mul(float4(relative,0),gOptSourceView).xyz;
        float4 clipPosition=mul(float4(sourcePoint,1),gOptSourceProjection);
        if(clipPosition.w>0) {
            float2 uv=clipPosition.xy/clipPosition.w*float2(.5,-.5)+.5;
            if(all(uv>=0) && all(uv<=1)) {
                // Validate each colour tap against its own ID and depth.
                // Linear colour sampling with only a nearest depth test leaks
                // foreground colours along silhouettes and produces cracks.
                uint width,height;txOptNativeDepth.GetDimensions(width,height);
                float2 size=float2(width,height),grid=uv*size-.5,base=floor(grid),blend=frac(grid);
                float tolerance=clamp(2*fwidth(abs(sourcePoint.z)),.001,.005);
                float3 measured=0;
                [unroll]for(int y=0;y<2;y++)[unroll]for(int x=0;x<2;x++) {
                    int2 pixel=clamp((int2)base+int2(x,y),int2(0,0),(int2)size-1);
                    float4 metric=txOptNativeDepth.Load(int3(pixel,0));
                    float4 native=txOptNative.Load(int3(pixel,0));
                    float weight=(x==0?1-blend.x:blend.x)*(y==0?1-blend.y:blend.y);
                    float confidence=1-smoothstep(tolerance*.5,tolerance,abs(metric.r-abs(sourcePoint.z)));
                    if(metric.a<=.5 || abs(metric.g-hit.a)>=.25 || native.a<=.5)confidence=0;
                    coverage+=weight*confidence;
                    measured+=max(native.rgb,0)*weight*confidence;
                }
                float edge=min(min(uv.x,uv.y),min(1-uv.x,1-uv.y));
                float edgeFade=smoothstep(0,.015,edge);
                measured*=edgeFade;coverage*=edgeFade;
                // A finite capture supplements lighting, never replaces the
                // complete BVH image. Rejected/black taps cannot erase it.
                // Remove the overlapping analytic direct estimate so accepted
                // native lighting is not counted twice. Keep ambient fill.
                float3 analyticDirect=material.rgb*(direct+bounce)+highlight;
                radiance+=max(measured*gOptTint-analyticDirect*coverage,0);
            }
        }
    }
    if((int)gOptDebug==15)radiance=material.rgb*ambient;
    // section 220 debug 26: sun gate, red = old (SH x opening cone), green+blue = BVH traced; white = both, cyan = traced only
    if((int)gOptDebug==26)return float4(oldGate*external,traced*externalTrack,traced*externalTrack,coverage);
    // section 217: seen through the visor (Hit.a = id + .2 (1 - T)): attenuated by the glass / printed band crossing
    radiance*=saturate(1-5*frac(hit.a));
    return float4(radiance,coverage);
}
#else
float3 optHDR(float2 uv,float mip) {
    return max(txOptScene.SampleLevel(samLinearClamp,saturate(uv),min(mip,gOptSceneMaxMip)).rgb,0);
}
float3 optBright(float2 uv,float mip) {
    return max(txOptBright.SampleLevel(samLinearClamp,saturate(uv),min(mip,gOptBrightMaxMip)).rgb,0);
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
    if(gOptNativeOn>.5) {
        float depth=txOptNativeDepth.Load(int3((int2)(pin.PosH.xy*gOptNativePixelScale),0)).r;
        clip(depth>0 ? -1 : 1);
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
            early=float4(c*max(1,dot(optHDR(float2(.5,.5),gOptSceneMaxMip),float3(.2126,.7152,.0722))),1);earlyOut=true;
        }
        // Add optics only once on the nearest INT sheet, including glare.
        else if(!valid)earlyOut=true;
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
    // Legacy E1 dust / smudge / scratch glare removed (docs/RAINFX_V2_TRAIL_REVIEW3.md section 107): the COAT scratch / dust
    // (rainVisorLayer.hlsl S1) replaces it.
    float sunVis=txOptSunVisibility.SampleLevel(samPointClamp,float2(.5,.5),0).r;
    float3 ghostResult=0;
    if(gOptTier>1.5) {
        float2 ghostOffset=nXY*gOptGhostShift*gOptInvTarget/max(cosine,.1);
        float3 ghost=0;
        [unroll]for(int tap=0;tap<3;tap++) {
            float2 off=ghostOffset*(1+.25*tap);
            ghost.r+=optBright(screenUV+off,gOptGhostMip).r;
            ghost.g+=optBright(screenUV+off*1.04,gOptGhostMip).g;
            ghost.b+=optBright(screenUV+off*1.08,gOptGhostMip).b;
        }
        ghostResult=ghost/3*f*f*gOptGhostGain*gOptEffectGain;result+=ghostResult;
    }
    if(gOptDebug>.5) {
        int mode=(int)gOptDebug;float3 debug=0;
        if(mode==1) {int id=(int)hit.a;debug=id==1?float3(1,.1,0):id==2?float3(0,1,0):id==3?float3(0,.2,1):id==4?float3(1,1,0):id==5?float3(1,0,1):0;}
        if(mode==2)debug=txOptAO.SampleLevel(samPointClamp,bakeUV,0).aaa;
        if(mode==3)debug=optSH(txOptSH.SampleLevel(samPointClamp,bakeUV,0),gOptLocalLight).xxx;
        // Radiance is already HDR. Compressing it here causes a second
        // tonemap in the game and hides even bright reflected surfaces.
        if(mode==10 || mode==26)return float4(max(txOptRadiance.SampleLevel(samLinearClamp,bakeUV,0).rgb,0),1);
        if(mode==11)debug=sunVis.xxx;
        if(mode==12)return float4(max(interior,0),1);
        if(mode==13)return float4(max(result-interior,0),1);
        if(mode==14)debug=txOptRadiance.SampleLevel(samPointClamp,bakeUV,0).aaa;
        if(mode==15)return float4(max(txOptRadiance.SampleLevel(samLinearClamp,bakeUV,0).rgb,0),1);
        if(mode==17)return float4(max(ghostResult,0)*gOptDebugGain,gOptDebugOverlay>.5?0:1);
        if(mode==19)return float4(optBright(screenUV,0),1);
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
        float3 average=optHDR(float2(.5,.5),gOptSceneMaxMip);
        debug*=max(1,dot(average,float3(.2126,.7152,.0722)));
        return float4(debug,1);
    }
    // Reject empty contributions, rather than touching every visor pixel
    // with an alpha-zero draw in the temporal pipeline.
    if(!any(result>0))discard;
    return float4(max(result,0),0); // Scene-linear HDR, premultiplied additive.
}
#endif
