// R-3 EXTERIOR SOURCE (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 227-228). Bake space, full resolution, every frame.
// The direction a reflected ray takes when it leaves the helmet = the bake view ray mirrored at the INT normal (the thin
// shell's exit refraction cancels), rotated by the CURRENT head pose into the world -> CSP reflection cubemap.
// Section 228: sampled HERE, not in the composite. CSP binds user textures to t0, t1, ... in order; the composite binds
// 14+ textures, so its t13 collides with the template's txReflectionCubemap (TX_SLOT_REFLECTION_CUBEMAP = t13) and the
// whole composite failed to compile silently. This pass binds one texture.
float3 optExtDecode(float2 p) {
    float3 n=float3(p,1-abs(p.x)-abs(p.y));
    if(n.z<0)n.xy=(1-abs(n.yx))*float2(n.x>=0?1:-1,n.y>=0?1:-1);
    return normalize(n);
}
float4 main(PS_IN pin) {
    float4 glass=txOptGlass.SampleLevel(samPointClamp,pin.Tex,0);
    float2 ndc=pin.Tex*float2(2,-2)+float2(-1,1);
    float4 viewPoint=mul(float4(ndc,1,1),gOptBakeProjectionInverse);
    float3 localRay=mul(mul(float4(viewPoint.xyz,0),gOptBakeViewInverse),gOptBakePoseInverse).xyz;
    localRay*=rsqrt(max(dot(localRay,localRay),1e-20));
    float3 escape=mul(float4(reflect(localRay,optExtDecode(glass.xy)),0),gOptPose).xyz;
    float3 env=max(txReflectionCubemap.SampleLevel(samLinearSimple,float3(-escape.x,escape.y,escape.z),gOptExteriorMip).rgb,0);
    return float4(glass.a>.5?env:0,1);
}
