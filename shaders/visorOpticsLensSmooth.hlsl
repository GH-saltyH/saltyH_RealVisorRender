// section 216: one-time separable smoothing of the lens bake covariance (bake space). The INT mesh normal is interpolated
// linearly per triangle, so the pupil-bundle curvature estimate is piecewise constant and jumps at triangle edges (the
// banded / faceted debug 21 / 22). Covariances average without sign issues. Only the same class (hit / miss) contributes;
// a fallback estimate (a = class + .5) has a small weight and becomes the class value once valid neighbours fill it.
float4 main(PS_IN pin) {
    float4 c=txOptLensIn.SampleLevel(samPointClamp,pin.Tex,0);
    float cls=floor(c.a+.01);
    if(cls<.5)return c;
    float3 sum=0;float wsum=0,valid=0;
    int n=(int)gOptSmoothTaps;
    [loop]for(int i=-n;i<=n;i++) {
        float4 s=txOptLensIn.SampleLevel(samPointClamp,pin.Tex+gOptSmoothStep*i,0);
        if(abs(floor(s.a+.01)-cls)>.5)continue;
        float x=i/max(gOptSmoothSigma,1e-3);
        float w=exp(-.5*x*x),fallback=frac(s.a)>.25?1:0;
        w*=fallback>.5?.05:1;
        sum+=s.xyz*w;wsum+=w;valid+=fallback>.5?0:w;
    }
    return float4(wsum>0?sum/wsum:c.xyz,valid>.5?cls:c.a);
}
