// R-2' VISOR LAYER STACK -> ANGLE LUT (docs/RAINFX_V2_TRAIL_REVIEW3.md sections 214 B, 226). 16 x 8, RGBA16F.
// The layer list is defined in Lua (visor_stack.lua) and passed as up to 4 layers per variant; this shader only folds it.
// x = 16 angle steps, cos(theta) = x / 15 (incidence in air on the EYE side, i.e. on the INT face). Rows:
//   0 = R1 (first-surface reflectance, eye side)   1 = G (everything behind the first surface: double image)
//   2 = T (total transmittance)                     rows 0-2: variant A = the active stack, rows 4-6: variant B = clear
// Incoherent layer addition (front = eye side):
//   T = TA TB / (1 - RA,back RB,front), R_front = RA,front + TA^2 RB,front / (1 - ...), R_back symmetric.
// Layer kinds: 0 none, 1 interface to index N (Fresnel, unpolarised; the angle follows Snell), 2 absorber (normal
// transmittance A, path 1/cos), 3 coating (A = R toward the eye side, B = R toward the outside, normal values, Schlick
// over angle; T = 1 - R_outside) followed by the interface to index N.
struct OptLayer { float3 f,b,t; };
OptLayer optCombine(OptLayer a,OptLayer c) {
    float3 d=max(1-a.b*c.f,1e-4);
    OptLayer o;o.f=a.f+a.t*a.t*c.f/d;o.b=c.b+c.t*c.t*a.b/d;o.t=a.t*c.t/d;return o;
}
float optFresnel(float n1,float n2,float ci,out float ct) {
    float eta=n1/n2,st2=eta*eta*saturate(1-ci*ci);
    if(st2>=1){ct=0;return 1;}
    ct=sqrt(1-st2);
    float rs=(n1*ci-n2*ct)/(n1*ci+n2*ct),rp=(n1*ct-n2*ci)/(n1*ct+n2*ci);
    return .5*(rs*rs+rp*rp);
}
void optApply(inout OptLayer acc,inout bool first,inout float3 r1,inout float n,inout float c,
    float kind,float3 a,float3 b,float nNext) {
    if(kind<.5)return;
    OptLayer l;
    if(kind<1.5) {
        float ct;float R=optFresnel(n,nNext,c,ct);
        l.f=R;l.b=R;l.t=1-R;n=nNext;c=max(ct,.02);
    } else if(kind<2.5) {
        l.f=0;l.b=0;l.t=pow(saturate(a),1/max(c,.05));
    } else {
        float ct;float R=optFresnel(n,nNext,c,ct);
        float3 rIn=saturate(a+(1-a)*pow(1-c,5)),rOut=saturate(b+(1-b)*pow(1-max(ct,.02),5));
        l.f=max(rIn,R);l.b=max(rOut,R);l.t=1-l.b;n=nNext;c=max(ct,.02);
    }
    if(first){r1=l.f;acc=l;first=false;} else acc=optCombine(acc,l);
}
float4 main(PS_IN pin) {
    int x=(int)pin.PosH.x,y=(int)pin.PosH.y;
    float c=max(x/15.0,.02),n=1;
    bool variantB=y>=4;int row=y-(variantB?4:0);
    if(row>2)return 0;
    OptLayer acc;acc.f=0;acc.b=0;acc.t=1;bool first=true;float3 r1=0;
    if(!variantB) {
        optApply(acc,first,r1,n,c,gA0K,gA0A,gA0B,gA0N);optApply(acc,first,r1,n,c,gA1K,gA1A,gA1B,gA1N);
        optApply(acc,first,r1,n,c,gA2K,gA2A,gA2B,gA2N);optApply(acc,first,r1,n,c,gA3K,gA3A,gA3B,gA3N);
    } else {
        optApply(acc,first,r1,n,c,gB0K,gB0A,gB0B,gB0N);optApply(acc,first,r1,n,c,gB1K,gB1A,gB1B,gB1N);
        optApply(acc,first,r1,n,c,gB2K,gB2A,gB2B,gB2N);optApply(acc,first,r1,n,c,gB3K,gB3A,gB3B,gB3N);
    }
    float3 v=row==0?r1:row==1?max(acc.f-r1,0):acc.t;
    return float4(v,1);
}
