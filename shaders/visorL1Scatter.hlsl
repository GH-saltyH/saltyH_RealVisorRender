// L1 INTERIOR SCATTER source (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 162, 173-6, 186). Sun that enters the visor opening
// lands on the face / balaclava / fabric and bounces around the half-closed helmet, filling the shade side with a warm light
// that neither the engine (direct + opening-blind ambient) nor E-A1 (direct only) has.
// One ray per texel of a small grid on a disc perpendicular to the sun, outside the helmet, traced TOWARD the helmet through
// the same BVH as the bakes (visorOpticsTrace.hlsl, prepended). A ray that reaches an interior mesh first entered through the
// opening (the shell catches the rest: Frame hits do not count) and carries the sun flux of its texel footprint x visor
// transmission x the albedo of what it lands on. The face counts here: the eye bake / H2a buffer cannot see it (section 184).
//   output rgb = rho x T (0 for a miss / shell hit); the canvas mips average it; E-A1 reads the 1x1 mip:
//   reflected power P = mean x disc area; uniform interior irradiance E = P f / (A_int (1 - rho_mean f)) (gL1Norm, Lua)
float4 main(PS_IN pin) {
    float3 L=normalize(gL1LightWorld);   // toward the sun
    float3 tA=normalize(cross(abs(L.y)<.9?float3(0,1,0):float3(1,0,0),L)),tB=cross(L,tA);
    float2 g=(pin.Tex*2-1)*gL1Radius;
    float3 origin=gL1CenterWorld+L*gL1Distance+tA*g.x+tB*g.y;
    float3 direction=-L;
    float distance=gL1Distance+gL1Radius*2;float2 uv;float3 normal,tangent,bitangent;bool complete;
    int id=optClosest(origin,direction,distance,uv,normal,tangent,bitangent,complete);
    if(id<=1 || !complete)return 0;   // miss, shell (outer side of the helmet), or an unfinished traversal
    // the opening is glazed: visor tint, or the band where the ray crosses it (same rule as the H2a sun ray)
    float T=gOptGlassTransmission;
    float bandDistance=distance;float2 bandUV;float3 bn,bt,bb;bool bandComplete;
    if(gOptBandVisible>.5 && optMesh(gOptBandRecords,gOptBandInverse,origin,direction,bandDistance,bandUV,bn,bt,bb,bandComplete))
        T=lerp(gOptGlassTransmission,gOptBandTransmission,saturate(optRepeat(txOptBandDiffuse,bandUV).a));
    float3 rho=id==2?gL1Rho2:id==3?gL1Rho3:id==4?gL1Rho4:id==5?gL1Rho5:id==6?gL1Rho6:gL1Rho8;
    return float4(rho*T,1);
}
