// R-5c (docs/RAINFX_V2_TRAIL_REVIEW3.md section 243): L1 spherical-harmonic projection of the CSP reflection cubemap, one
// coefficient per texel of a 4 x 1 target (x 0 = L00, 1..3 = L1 x / y / z; world space, rgb). The reflected interior's
// ambient is then the cosine-convolved irradiance E(n) = pi Y00 L00 + 2pi/3 Y1 (L1 . n): smooth by construction. The
// former 6 cubemap taps (mip 3-4) around the bent normal kept sky detail -> it slid over the face like a gloss and the
// taps showed as faceted, cut boundaries (game, section 243).
// 64 Fibonacci directions over the sphere at a blurred mip (gEnvMip); world d is read as (-x, y, z) like ksWindscreenFX.
float4 main(PS_IN pin) {
    int k=(int)floor(pin.Tex.x*4);
    float3 sum=0;
    [loop]for(int i=0;i<64;i++) {
        float z=1-(i+.5)/32.0;
        float r=sqrt(saturate(1-z*z)),phi=i*2.39996323;
        float3 d=float3(r*cos(phi),z,r*sin(phi));
        float3 L=max(txReflectionCubemap.SampleLevel(samLinearSimple,float3(-d.x,d.y,d.z),gEnvMip).rgb,0);
        float y=k==0?.28209479:.48860251*(k==1?d.x:k==2?d.y:d.z);
        sum+=L*y;
    }
    return float4(sum*(12.5663706/64),1);
}
