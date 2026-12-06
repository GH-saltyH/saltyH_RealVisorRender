float4 main(PS_IN pin) {
    float visibility=gOptExternalShadow,probe=1;
    if(gOptProbeReady>.5) {
        float3 measured=txOptProbe.SampleLevel(samLinearClamp,float2(.5,.5),5).rgb;
        float cosine=txOptProbeExpected.SampleLevel(samLinearClamp,float2(.5,.5),5).r;
        float expected=.05*gOptSunLum*cosine*gOptProbeGain;
        if(expected>1e-5)visibility=saturate(dot(max(measured,0),float3(.2126,.7152,.0722))/expected);
        probe=visibility;   // section 231b: the engine-lit probe alone (world + car shadows on the helmet exterior)
    }
    if(gOptSunOnScreen>.5) {
        // section 221: only FAR occluders (car, halo, track) count. The helmet itself (brow / housing / visor band, within
        // gOptSunNearSkip of the eye) is the BVH's job per texel (H2a); counting it here made the whole interior go dark
        // whenever the sun sat behind the brow on screen -- a gaze-dependent on/off for every lit point at once.
        float sky=0;
        [unroll]for(int y=-2;y<=2;y++)[unroll]for(int x=-2;x<=2;x++) {
            float depth=txOptDepth.SampleLevel(samPointClamp,gOptSunUV+float2(x,y)*gOptInvTarget,0).r;
            if(gOptReversedDepth>.5)depth=1-depth;
            float z=gOptDepthNear*gOptDepthFar/max(gOptDepthFar-depth*(gOptDepthFar-gOptDepthNear),1e-7);
            sky+=(depth>.99999 || z<gOptSunNearSkip)?1:0;
        }
        visibility*=sky/25;
    }
    float4 previous=txOptPrevious.SampleLevel(samPointClamp,float2(.5,.5),0);
    visibility=lerp(previous.r,visibility,gOptSunBlend);
    // section 222: G = the track raycast alone (large static occluders: grandstand, bridge). The reflected interior takes
    // its on-screen / car occluders per texel (visorOpticsSunVis screen-space ray), not from this one-point scalar.
    float track=lerp(previous.g,gOptExternalShadow,gOptSunBlend);
    // section 231b: B = the probe alone (no on-screen test), read by the reflected sun as the WORLD shadow
    float probeB=lerp(previous.b,probe,gOptSunBlend);
    return float4(visibility,track,probeB,1);
}
