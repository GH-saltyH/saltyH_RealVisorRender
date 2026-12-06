#if OPT_BAKE_PASS == 0
// R-0 (TRAIL_REVIEW3 section 215): classify a reflected ray that hits nothing inside the helmet within gOptRange.
// Hit.a < 0 = miss (every consumer tests a < .5): -1 leaves through the visor glass (crosses GLASS_EXT_FX), -2 leaves through
// the opening (no visor crossing), -3 would hit the interior beyond gOptRange (range limit), -4 incomplete traversal.
// Hit.xyz of a miss = its escape direction in helmet space (R-3 reads it).
// R-3 (section 227): -1 carries the exit crossing, a = -1 - .2 (1 - T), T = glass / printed band transmission at the exit
// point (T = 1 - 5 (-1 - a)); every class test is a threshold (> -1.5), so the class stays readable.
float4 optMissClass(float3 origin,float3 ray) {
    float3 localRay=normalize(mul(float4(ray,0),gOptPoseInverse).xyz);
    float distance=gOptClassRange;float2 uv;float3 n,t,b;bool complete;
    int id=optClosest(origin,ray,distance,uv,n,t,b,complete);
    if(!complete)return float4(localRay,-4);
    if(id>0)return float4(localRay,-3);
    float bandDistance=gOptClassRange;
    if(gOptBandVisible>.5 && optMesh(gOptBandRecords,gOptBandInverse,origin,ray,bandDistance,uv,n,t,b,complete))
        return float4(localRay,-1-.2*(1-saturate(lerp(gOptGlassTransmission,gOptBandTransmission,saturate(optRepeat(txOptBandDiffuse,uv).a)))));
    return float4(localRay,-2);
}
// section 217: the trace knows only the interior meshes, so a reflected ray could pass through the visor itself (wrap or
// top edge) and reach the shell OUTSIDE it (the yellow-green outer skin seen under the top band). Physically it crosses
// INT+EXT once more: glass transmission, or the printed band where its alpha covers. Encoded as Hit.a = id + .2 (1 - T)
// (frac < .25 keeps every id comparison; T = 1 - 5 frac(a)).
float optCrossing(float3 origin,float3 ray,float distance) {
    float bandDistance=distance;float2 uv;float3 n,t,b;bool complete;
    if(gOptBandVisible<.5 || !optMesh(gOptBandRecords,gOptBandInverse,origin,ray,bandDistance,uv,n,t,b,complete))return 1;
    return lerp(gOptGlassTransmission,gOptBandTransmission,saturate(optRepeat(txOptBandDiffuse,uv).a));
}
#endif
#if OPT_BAKE_PASS == 4
// R-1' LENS BAKE (TRAIL_REVIEW3 section 215): the eye focused at infinity integrates, for one screen direction, every ray of
// that direction through the pupil. Each such ray meets the curved visor at a slightly different point with a different
// normal, so the reflected rays fan out: a hit spreads over the interior, a miss over escape directions. Mapped into this
// image through the chief-ray Jacobian (neighbour pixels) that spread is the blur kernel in bake pixels -- an ellipse
// (Coddington: tangential and sagittal power of the concave visor differ), exact for the real mesh curvature.
// Columns m1, m2 = pixel offset of the pupil EDGE along two orthogonal pupil axes, per 1 mm pupil DIAMETER: a uniform pupil
// disc maps to the ellipse {m1*x + m2*y : x^2 + y^2 <= 1}. Output (section 216): its covariance S = m1 m1^T + m2 m2^T
// (xx, xy, yy; sign-free, so it can be averaged) and the class in a: 1 hit, 2 miss, +.5 = fallback estimate, 0 = none.
// The interpolated INT normal changes linearly inside a triangle, so this curvature estimate is constant per triangle and
// jumps at its edges; visorOpticsLensSmooth averages S over ~64 px before use.
float optLensTrace(float3 X,float3 n,float3 w,out float3 value) {
    float3 r=reflect(w,n);
    float distance=gOptRange;float2 uv;float3 hn,t,b;bool complete;
    int id=optClosest(X,r,distance,uv,hn,t,b,complete);   // optRelative: X is relative to the eye
    value=r;
    if(!complete)return -1;
    if(id==0)return 0;
    value=X+r*distance;return 1;
}
float2 optLensSolve(float3 e,float3 jx,float3 jy) {
    float a=dot(jx,jx),b=dot(jx,jy),c=dot(jy,jy),det=a*c-b*b;
    if(abs(det)<1e-30)return 0;
    float rx=dot(e,jx),ry=dot(e,jy);
    return float2(c*rx-b*ry,a*ry-b*rx)/det;
}
float4 optLens(PS_IN pin) {
    optRelative=true;optBase=gOptEye;
    float3 P=pin.PosC,n=normalize(pin.NormalW),v=normalize(P);
    float3 dPx=ddx(P),dPy=ddy(P),dNx=ddx(n),dNy=ddy(n);
    float g11=dot(dPx,dPx),g12=dot(dPx,dPy),g22=dot(dPy,dPy),gd=g11*g22-g12*g12;
    // chief-ray Jacobian: neighbour pixels at +-S px (central difference over 2S px)
    const float S=2;
    float3 vx0,vx1,vy0,vy1;
    float cx0=optLensTrace(P-S*dPx,normalize(n-S*dNx),normalize(P-S*dPx),vx0);
    float cx1=optLensTrace(P+S*dPx,normalize(n+S*dNx),normalize(P+S*dPx),vx1);
    float cy0=optLensTrace(P-S*dPy,normalize(n-S*dNy),normalize(P-S*dPy),vy0);
    float cy1=optLensTrace(P+S*dPy,normalize(n+S*dNy),normalize(P+S*dPy),vy1);
    // pupil rays: origin on the pupil edge (radius gOptLensPupilRadius m), met on the tangent plane of P. Focus at infinity:
    // all parallel to v. Section 217: focused at gOptLensFocus m (accommodation / a camera focused on the reflection) the
    // bundle converges on the point v*F, so an image at that vergence is sharp (per meridian: astigmatism stays).
    float3 e1=normalize(cross(v,abs(v.y)<.9?float3(0,1,0):float3(1,0,0))),e2=cross(v,e1);
    float rho=gOptLensPupilRadius;
    float cp[4];float3 pv[4];
    [unroll]for(int k=0;k<4;k++) {
        float3 o=(k==0?e1:k==1?-e1:k==2?e2:-e2)*rho;
        float3 w=gOptLensFocus>.001?normalize(v*gOptLensFocus-o):v;
        float denom=dot(w,n);
        float3 X=o+w*(abs(denom)>1e-6?dot(P-o,n)/denom:0);
        float3 dX=X-P;
        float2 ab=gd>1e-30?float2(g22*dot(dX,dPx)-g12*dot(dX,dPy),g11*dot(dX,dPy)-g12*dot(dX,dPx))/gd:0;
        cp[k]=optLensTrace(X,normalize(n+ab.x*dNx+ab.y*dNy),w,pv[k]);
    }
    optRelative=false;
    float c0=cp[0];
    bool same=c0>=0 && cx0==c0 && cx1==c0 && cy0==c0 && cy1==c0 && cp[1]==c0 && cp[2]==c0 && cp[3]==c0;
    float3 jx=(vx1-vx0)/(2*S),jy=(vy1-vy0)/(2*S);
    // per 1 mm DIAMETER = per 0.5 mm radius: the pair difference spans 2 rho
    float scale=.0005/(2*rho);
    float2 m1=optLensSolve(pv[0]-pv[1],jx,jy)*scale,m2=optLensSolve(pv[2]-pv[3],jx,jy)*scale;
    float size=max(length(m1),length(m2));
    float cls=c0>0?1:2;
    if(c0<0)return 0;   // incomplete traversal: no estimate, the smoothing fills it from neighbours
    if(same && size<gOptLensMaxPx && all(isfinite(float4(m1,m2))))
        return float4(m1.x*m1.x+m2.x*m2.x,m1.x*m1.y+m2.x*m2.y,m1.y*m1.y+m2.y*m2.y,cls);
    // fallback (mixed classes at a silhouette / hit-miss border, degenerate Jacobian): isotropic flat-mirror estimate
    float focusV=gOptLensFocus>.001?1/gOptLensFocus:0;
    float vergence=abs((c0>0 ? 1/max(length(P)+length(pv[0]-P),.02) : gOptLensMissDiopter)-focusV);
    float radius=min(.0005*vergence*gOptLensAngular,gOptLensMaxPx);
    return float4(radius*radius,0,radius*radius,cls+.5);
}
#endif
float4 main(PS_IN pin) {
    #if OPT_BAKE_PASS == 4
    return optLens(pin);
    #else
    float3 origin=pin.PosC+gOptEye,n=normalize(pin.NormalW);
    // E2/E3 relief belongs to its own optical layer. Its atlas seams must not
    // redirect cached reflection rays or contaminate the geometric Fresnel.
    #if OPT_BAKE_PASS == 3
    return float4(optOct(normalize(mul(float4(n,0),gOptPoseInverse).xyz)),length(pin.PosC),1);
    #else
    float3 ray=reflect(normalize(pin.PosC),n),hitN,tangent,bitangent;float2 uv;bool complete;
    float distance=gOptRange;int id=optClosest(origin,ray,distance,uv,hitN,tangent,bitangent,complete);
    #if OPT_BAKE_PASS == 0
    if(id==0 || !complete)return optMissClass(origin,ray);
    #else
    // Each material draw owns only its nearest-hit pixels. Discard retains
    // pixels already written by other IDs in this capture. Normal depth
    // testing keeps the nearest INT sheet across all five material draws.
    clip(id==gOptMaterialID && complete ? 1 : -1);
    #endif
    float3 hit=origin+ray*distance;
    #if OPT_BAKE_PASS == 0
    return float4(mul(float4(hit,1),gOptPoseInverse).xyz,id+.2*(1-saturate(optCrossing(origin,ray,distance))));
    #elif OPT_BAKE_PASS == 2
    float4 albedo=optMaterialSample(txOptDiffuse,uv);float rough=gOptRoughness;
    // R-5b' (section 235): the fabric as E-1 draws it -- flat input txDiffuse x the fleece txDetail tiled by
    // detailUVMultiplier (CSP: the detail multiplies the diffuse); mip from the traced UV footprint like every material
    if(gOptDetailOn>.5)albedo.rgb=gOptFlatColor*optMaterialSample(txOptDiffuse,uv*gOptDetailScale).rgb;
    if(gOptHasMaps>.5){float gloss=optMaterialSample(txOptMaps,uv).g;
        rough=sqrt(2/(max(2/max(rough*rough,.001)-2,0)*max(gloss,.01)+2));}
    return float4(pow(max(albedo.rgb,0),2.2),rough);
    #else
    // R-5b' (section 235): a tiled normal detail (fabric: E-1 txNormalDetail x detailUVMultiplier, own strength)
    float2 bump=optMaterialSample(txOptNormal,uv*gOptNormalUVScale).rg*2-1;
    // Orient smooth normals towards the incident reflection; interior meshes
    // can be authored with opposite winding. Original KN5 is never modified.
    // section 218: remember the flip. A FRAME_MAIN back face seen from inside = the inner side of the painted outer shell
    // (a hole in the liner geometry), not the yellow paint; Surface.a = -(1 + specular) marks it.
    bool backFace=dot(hitN,-ray)<0;
    if(backFace)hitN=-hitN;
    bump.y=-bump.y;hitN=optMapNormal(hitN,tangent,bitangent,bump*gOptMaterialNormal*gOptNormalK);
    float3 localN=normalize(mul(float4(hitN,0),gOptPoseInverse).xyz);
    // Coverage/material ID lives in Hit.a; retain the authored specular
    // strength here instead. txMaps R = specular, G = gloss.
    float specular=gOptMaterialSpecular;
    if(gOptHasMaps>.5)specular*=max(optMaterialSample(txOptMaps,uv).r,0);
    return float4(optOct(localN),distance,backFace?-1-specular:specular);
    #endif
    #endif
    #endif
}
