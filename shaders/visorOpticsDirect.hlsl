// H1 / C1 (docs/RAINFX_V2_TRAIL_REVIEW3.md section 114): DIRECT-VIEW bake of the helmet interior. The eye and the housing are
// both fixed in helmet space, so what the eye sees directly is static in the bake frame: trace the primary ray of every bake
// pixel through the same BVH as the reflection bake (visorOpticsTrace.hlsl, prepended) and store the first interior hit.
// The existing visibility pass (visorOpticsVisibility.hlsl) then integrates opening visibility (SH L1, 32 rays) and cosine
// AO (8 rays) at these points -- the light the engine's uniform ambient cannot know.
//   OPT_DIRECT_PASS 0: rgb = hit position (helmet local), a = material id (0 = none)
//   OPT_DIRECT_PASS 1: rg = oct(local normal, facing the eye), b = distance from the eye, a = 0
float4 main(PS_IN pin) {
    // C1b (section 115): the direct bake covers a WIDER frustum than the view (x gFillWiden in tan space) so geometry that
    // enters the view when the head turns inside the helmet still has data
    float2 ndc=(pin.Tex*float2(2,-2)+float2(-1,1))*gFillWiden;
    float4 viewPoint=mul(float4(ndc,1,1),gOptBakeProjectionInverse);
    float3 localRay=mul(mul(float4(viewPoint.xyz,0),gOptBakeViewInverse),gOptBakePoseInverse).xyz;
    localRay*=rsqrt(max(dot(localRay,localRay),1e-20));
    float3 origin=mul(float4(gOptEyeLocal,1),gOptPose).xyz;
    float3 direction=normalize(mul(float4(localRay,0),gOptPose).xyz);
    // C1d (section 117): the eye-to-housing distance (chin bar / far side) exceeds the reflection trace range (0.12 m) ->
    // those primary rays missed (debug 3 yellow); the direct bake uses its own range
    float distance=max(gOptRange,gFillRange);float2 uv;float3 normal,tangent,bitangent;bool complete;
    int id=optClosest(origin,direction,distance,uv,normal,tangent,bitangent,complete);
    if(id==0)return 0;
    #if OPT_DIRECT_PASS == 0
    return float4(mul(float4(origin+direction*distance,1),gOptPoseInverse).xyz,id);
    #else
    float3 localNormal=normalize(mul(float4(normal,0),gOptPoseInverse).xyz);
    if(dot(localNormal,localRay)>0)localNormal=-localNormal;   // two-sided interior meshes: face the eye
    return float4(optOct(localNormal),distance,0);
    #endif
}
