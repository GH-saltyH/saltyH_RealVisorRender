// Explicit, on-demand readback only. A small regular grid separates missing
// geometry, occlusion and HDR energy without altering final optics gains.
float4 main(PS_IN pin) {
    int metric=(int)pin.PosH.x;
    if(metric==3)return txOptSunVisibility.SampleLevel(samPointClamp,float2(.5,.5),0).rrrr;
    // section 247c: ghost knee inputs. 10 robust mean (16 blocks, non-finite out), 11 log-average key (same blocks),
    // 12 brightest block, 13 screen-centre pixel (mip 0; aim the view at the sun / a lamp), 14 non-finite blocks of 16
    if(metric>=10 && metric<=14) {
        if(metric==13){float3 c=txOptScene.SampleLevel(samPointClamp,float2(.5,.5),0).rgb;return dot(c,float3(.2126,.7152,.0722)).xxxx;}
        float lod=max(gOptSceneMaxMip-3,0),s=0,g=0,m=0,k=0,bad=0;
        [unroll]for(int y=0;y<4;y++)[unroll]for(int x=0;x<4;x++) {
            float l=dot(txOptScene.SampleLevel(samLinearClamp,float2(.125+.25*x,.125+.25*y),lod).rgb,float3(.2126,.7152,.0722));
            if((asuint(l)&0x7f800000)==0x7f800000){bad+=1;continue;}
            l=max(l,0);s+=l;g+=log2(max(l,1e-4));m=max(m,l);k+=1;
        }
        float v=metric==10?s/max(k,1):metric==11?exp2(g/max(k,1)):metric==12?m:bad;
        return v.xxxx;
    }
    if(metric==4)return dot(max(txOptScene.SampleLevel(samLinearClamp,float2(.5,.5),gOptSceneMaxMip).rgb,0),float3(.2126,.7152,.0722)).xxxx;
    float sum=0,count=0;
    [loop]for(int y=0;y<8;y++)[loop]for(int x=0;x<16;x++) {
        float2 uv=(float2(x,y)+.5)/float2(16,8);
        float4 hit=txOptHit.SampleLevel(samPointClamp,uv,0);
        if(metric==0){sum+=hit.a>.5?1:0;count++;continue;}
        if(hit.a<.5)continue;
        count++;
        if(metric==1)sum+=txOptAO.SampleLevel(samPointClamp,uv,0).a;
        if(metric==2)sum+=saturate(dot(txOptSH.SampleLevel(samPointClamp,uv,0),float4(.28209479,.48860251*gOptLocalLight)));
        if(metric==9)sum+=txOptRadiance.SampleLevel(samPointClamp,uv,0).a;
        if(metric>=5 && metric<=8) {
            float mip=metric==6?1:metric==7?2:metric==8?4:0;
            sum+=dot(max(txOptRadiance.SampleLevel(samPointClamp,uv,min(mip,gOptRadianceMaxMip)).rgb,0),float3(.2126,.7152,.0722));
        }
    }
    return (sum/max(count,1)).xxxx;
}
