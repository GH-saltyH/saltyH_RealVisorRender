// H2a SUN VISIBILITY (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 122-123). Per texel of a REDUCED buffer over the direct bake
// (visorOpticsDirect.hlsl: helmet-local first hit + normal + eye distance), trace ONE shadow ray toward the sun through the
// helmet BVH (visorOpticsTrace.hlsl, prepended). The sun direction relative to the helmet changes with heading / head
// pose, so this runs per frame; a jittered direction in a small cone + temporal blend gives a soft edge.
//   output r = sun visibility (0..1, x glass / band transmission), g = eye distance of the sampled hit (fill upsampling
//   rejects texels of another surface), a = 1 where the texel holds an interior hit
// H2a-1 (section 123, game: 2.7 ms at the full 2036x1146 bake): the buffer is gH2SunScale of the bake, and the ray is
// ANY-HIT at mesh level (the first helmet mesh hit ends the ray; optClosest searched every mesh for the closest hit).
float h2Hash(float2 p) {
    float3 q=frac(float3(p.xyx)*.1031);q+=dot(q,q.yzx+33.33);return frac((q.x+q.y)*q.z);
}
// H2a-3 (section 125): TRUE any-hit traversal of one mesh BVH -- the stackless walk of optMesh (visorOpticsTrace.hlsl), but
// the first triangle inside the range ends it, and no uv / normal / tangent is built. optMesh is closest-hit: after a hit
// it keeps walking every node whose box is nearer than the hit (game: 0.5 ms with a low sun behind the helmet).
// Returns true when blocked (a hit, or a traversal that ran out of iterations).
bool h2AnyHit(float3 records,float4x4 inverseWorld,float3 origin,float3 direction,float range) {
    float3 o=mul(float4(origin,1),inverseWorld).xyz,d=mul(float4(direction,0),inverseWorld).xyz;
    int nodeBase=(int)records.x,triBase=(int)records.y;
    int node=0,total=(int)optRecord(txOptGeometry,nodeBase+1).w;
    [loop]for(int iteration=0;iteration<65536 && node<total;iteration++) {
        float4 a=optRecord(txOptGeometry,nodeBase+node*2),b=optRecord(txOptGeometry,nodeBase+node*2+1);
        if(!optBox(o,d,a.xyz,b.xyz,range)){node=(int)b.w;continue;}
        if(a.w<0){node++;continue;}
        int start=(int)a.w>>4,count=(int)a.w&15;
        [loop]for(int k=0;k<count;k++) {
            int record=triBase+(start+k)*4;
            float3 va=optRecord(txOptGeometry,record).xyz,vb=optRecord(txOptGeometry,record+1).xyz,vc=optRecord(txOptGeometry,record+2).xyz;
            float3 ab=vb-va,ac=vc-va,p=cross(d,ac);float det=dot(ab,p);
            if(abs(det)<1e-10)continue;
            float3 offset=o-va;float u=dot(offset,p)/det;
            if(u<0 || u>1)continue;
            float3 q=cross(offset,ab);float v=dot(d,q)/det;
            if(v<0 || u+v>1)continue;
            float t=dot(ac,q)/det;
            if(t>.0005 && t<range)return true;
        }
        node=(int)b.w;
    }
    return node<total;   // iteration limit: treat as blocked, like optVisibility's !complete
}
float h2SunRay(float3 localPoint,float3 localNormal,float3 worldDirection) {
    float3 origin=mul(float4(localPoint+localNormal*gH2NormalOffset,1),gOptPose).xyz+worldDirection*.0005;
    float2 uv=0;float3 normal=0,tangent=0,bitangent=0;bool complete=true;bool blocked=false;
    // shell first (the usual occluder), then the large interior meshes; the first hit anywhere ends the ray
    #define H2_MESH(KEY) [branch] if(!blocked && gOpt##KEY##Visible>.5){ \
        blocked=h2AnyHit(gOpt##KEY##Records,gOpt##KEY##Inverse,origin,worldDirection,gH2Range); }
    H2_MESH(Frame) H2_MESH(Fabric) H2_MESH(Balaklava) H2_MESH(Face) H2_MESH(Rubber) H2_MESH(CamFabric) H2_MESH(Cam)
    #undef H2_MESH
    if(blocked)return 0;
    float bandDistance=gH2Range;
    if(gOptBandVisible>.5 && optMesh(gOptBandRecords,
        gOptBandInverse,origin,worldDirection,bandDistance,uv,normal,tangent,bitangent,complete)) {
        if(!complete)return 0;
        float opacity=optRepeat(txOptBandDiffuse,uv).a;
        return lerp(gOptGlassTransmission,gOptBandTransmission,saturate(opacity));
    }
    return 1;
}
float4 main(PS_IN pin) {
    float4 hit=txFillHit.SampleLevel(samPointClamp,pin.Tex,0);
    if(hit.a<.5)return 0;
    float4 previous=txH2Previous.SampleLevel(samPointClamp,pin.Tex,0);
    float4 surface=txFillSurface.SampleLevel(samPointClamp,pin.Tex,0);
    // H2a-2 (section 124): the direct bake is wider than the view (H1 widening); a texel outside the current camera frustum
    // (+15 % margin) keeps its history instead of tracing (a = 0 if it has none: the first visible frame traces fresh)
    float3 toHit=mul(float4(hit.xyz,1),gOptPose).xyz-gH2CamPos;
    float cz=dot(toHit,gH2CamLook);
    if(cz<=0 || abs(dot(toHit,gH2CamSide))>cz*gH2TanX*1.15 || abs(dot(toHit,gH2CamUp))>cz*gH2TanY*1.15)
        return float4(previous.r,previous.a>.5?previous.g:surface.z,0,previous.a);
    float3 n=optUnOct(surface.rg);   // helmet local, faces the eye
    float3 L=normalize(gH2LightWorld);
    float3 Llocal=normalize(mul(float4(L,0),gOptPoseInverse).xyz);
    float visibility=0;
    // a back-facing texel (sun behind the surface) needs no ray: no direct sun
    if(dot(n,Llocal)>-.05 && gH2SunUp>.5) {
        float3 d=L;
        if(gH2Jitter>.5) {   // no jitter on a history reset: one stable hard sample instead of one noisy soft one
            float2 r=float2(h2Hash(pin.Tex*4096+gH2Frame*.618),h2Hash(pin.Tex*2731+gH2Frame*1.31+7.1));
            float radius=sqrt(r.x)*gH2SoftRadius,angle=r.y*6.2831853;
            float3 tA=normalize(cross(abs(L.y)<.9?float3(0,1,0):float3(1,0,0),L)),tB=cross(L,tA);
            d=normalize(L+(tA*cos(angle)+tB*sin(angle))*radius);
        }
        visibility=h2SunRay(hit.xyz,n,d);
    }
    // history only from the same surface (the sampled bake texel can change with the buffer size / a rebake)
    bool same=previous.a>.5 && abs(previous.g-surface.z)<max(.004,surface.z*.03);
    float blend=same?gH2Blend:1;
    return float4(lerp(previous.r,visibility,blend),surface.z,0,1);
}
