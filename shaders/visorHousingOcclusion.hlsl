// N-1 NIGHT OCCLUSION (docs/RAINFX_V2_TRAIL_REVIEW3.md section 239). Many user tracks light the night with invisible
// ambient point lights spread over the map (visibility aid, not real lamps). CSP applies them through ksDiffuse with
// distance falloff and no occlusion -> the helmet interior is lit evenly, as if the shell and the opening did not exist.
// This pass draws the housing meshes again with a MULTIPLY blend, before the additive H1 fill: the native colour x
// lerp(1, opening visibility, night weight x strength). Opening visibility = the direct bake's cosine-weighted AO
// (visorOpticsVisibility.hlsl), normalised by gNightRef and floored by gNightFloor. Lights around the car reach the inside
// only through the opening, so the AO is the share each texel can still see of them. Same bake lookup / coverage tests
// as visorHousingFill.hlsl; a fragment that is not the baked first hit is left unchanged (discard).
float4 main(PS_IN pin) {
    float3 localPoint=mul(float4(pin.PosC+gOptEye,1),gOptPoseInverse).xyz;
    float3 canonical=mul(float4(localPoint,1),gOptBakePose).xyz-gOptBakeEye;
    float3 p=mul(float4(canonical,0),gOptBakeView).xyz;
    float4 projected=mul(float4(p,1),gOptBakeProjection);
    if(projected.w<=0)discard;
    float2 uv=float2(projected.x/projected.w/gFillWiden*.5+.5,.5-projected.y/projected.w/gFillWiden*.5);
    if(any(uv<0) || any(uv>1))discard;
    float4 hit=txFillHit.SampleLevel(samPointClamp,uv,0);
    float4 surface=txFillSurface.SampleLevel(samPointClamp,uv,0);
    float depth=length(canonical);
    float tolerance=max(.003,3*fwidth(depth)*gOptBakeScale);
    if(hit.a<.5 || abs(hit.a-gFillID)>.25 || abs(surface.z-depth)>tolerance)discard;
    float ao=saturate(txFillAO.SampleLevel(samPointClamp,uv,0).a);
    float vis=lerp(saturate(gNightFloor),1,saturate(ao/max(gNightRef,1e-3)));
    float k=lerp(1,vis,saturate(gNightWeight));
    if(gNightDebug>.5)return float4(k,saturate(ao/max(gNightRef,1e-3)),gNightWeight,1);   // opaque debug: R factor, G vis, B weight
    return float4(k,k,k,1);
}
