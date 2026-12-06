// R-1' AUTO PUPIL (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 214-215). 1x1 state, ping-pong, no CPU readback in the frame.
// Adapting luminance = centre-weighted mean of the scene copy (the eye adapts to what it looks at -- the one place where a
// gaze-dependent frame luminance is the right input). Moon-Spencer: D = 4.9 - 3 tanh(0.4 log10 L), L in cd/m2; game HDR
// units -> cd/m2 by gOptPupilLumScale. Asymmetric exponential adaptation: constriction fast, dilation slow.
// Output: R = pupil diameter (mm, used), G = adapting luminance (game units), B = target diameter (mm), A = 1.
float4 main(PS_IN pin) {
    float lod=max(gOptSceneMaxMip-3,0);
    float3 c=0;float wsum=0;
    [unroll]for(int y=0;y<3;y++)[unroll]for(int x=0;x<3;x++) {
        float w=(x==1?2:1)*(y==1?2:1);
        float3 t=txOptScene.SampleLevel(samLinearClamp,float2(.25+.25*x,.25+.25*y),lod).rgb;
        // section 247: a block holding an inf / NaN texel (fp16 lamp overflow at night) is left out
        if((asuint(dot(t,1))&0x7f800000)!=0x7f800000){c+=max(t,0)*w;wsum+=w;}
    }
    float lumGame=dot(c/max(wsum,1e-4),float3(.2126,.7152,.0722));
    float L=max(lumGame*gOptPupilLumScale,1e-4);
    float target=clamp(4.9-3*tanh(.4*log10(L)),gOptPupilMin,max(gOptPupilMax,gOptPupilMin));
    if(gOptPupilAuto<.5)target=gOptPupilManual;
    float previous=txOptPupilPrevious.Load(int3(0,0,0)).r;
    float pupil=target;
    if(previous>.01 && gOptPupilAuto>.5) {
        float tau=target<previous?gOptPupilTauConstrict:gOptPupilTauDilate;
        pupil=lerp(previous,target,1-exp(-max(gOptPupilDt,0)/max(tau,1e-3)));
    }
    return float4(pupil,lumGame,target,1);
}
