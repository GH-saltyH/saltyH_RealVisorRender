import numpy as np
from geo import load
from rast import raster
NAMES=['FRAME_MAIN','BAND_INNER','BODY_FABRIC_TRACE','DRIVER_FACE','DRIVER_BALAKLAVA','BODY_NECK','BAND_UPPER','CAM','CAM_FABRIC','SCREW_BLACK_BODY','GLASS_INT_MRR']
def scene():
    M=load(NAMES)
    V=[];I=[];MID=[];off=0
    for k,n in enumerate(NAMES):
        v,i=M[n];V.append(v);I.append(i+off);MID.append(np.full(len(i),k));off+=len(v)
    return np.concatenate(V),np.concatenate(I),np.concatenate(MID)
def basis(look,up):
    f=look/np.linalg.norm(look);r=np.cross(f,up);r/=np.linalg.norm(r);u=np.cross(r,f);return r,u,f
def persp(V,I,eye,look,up,W,H,hfov,near=.006,keep=None):
    r,u,f=basis(np.array(look,float),np.array(up,float))
    p=V[:,:3]-eye;cx=p@r;cy=p@u;cz=p@f
    t=np.tan(np.radians(hfov)/2)
    sx=(cx/cz/t*.5+.5)*W;sy=(.5-cy/cz/t*W/H*.5)*H
    P=np.stack([sx,sy,cz],-1)[I]
    bad=(cz[I]<near).any(1)
    if keep is not None: bad|=~keep
    P[bad]=np.nan
    bid,bb,dep=raster(P,W,H)
    w=1/np.maximum(cz[I],1e-6)
    hit=bid>=0
    b=bb.copy();ww=w[np.maximum(bid,0)]
    b=b*ww;b/=np.maximum(b.sum(-1,keepdims=True),1e-12)
    return bid,b,hit
def ortho(V,I,center,d,size,N,keep=None):
    up=np.array([0,0,1.]) if abs(d[2])<.95 else np.array([1.,0,0])
    r,u,f=basis(np.array(d,float),up)
    p=V[:,:3]-center
    sx=(p@r/size*.5+.5)*N;sy=(.5-p@u/size*.5)*N;sz=p@f
    P=np.stack([sx,sy,sz],-1)[I]
    if keep is not None: P[~keep]=np.nan
    bid,bb,dep=raster(P,N,N)
    return dep,(r,u,f)
EYE=np.array((0,-0.099,-0.025))
def cap_mask(V,I,MID):
    """FRAME_MAIN triangles that sit inside the visor glass silhouette seen from the eye (single-sided cap, culled in game)."""
    W=H=400
    look=(0,-1,0)
    bid,b,hit=persp(V,I,EYE,look,(0,0,1),W,H,150,keep=(MID==10))
    from scipy_free import erode
    g=erode(hit,3)
    r,u,f=basis(np.array(look,float),np.array((0,0,1.)))
    c=V[:,:3]-EYE;cz=c@f;t=np.tan(np.radians(75))
    sx=((c@r)/np.maximum(cz,1e-6)/t*.5+.5)*W;sy=(.5-(c@u)/np.maximum(cz,1e-6)/t*.5)*H
    ix=np.clip(sx.astype(int),0,W-1);iy=np.clip(sy.astype(int),0,H-1)
    inside=(cz>0)&(sx>=0)&(sx<W)&(sy>=0)&(sy<H)&g[iy,ix]&(V[:,1]<-0.115)
    return (MID==0)&inside[I].any(1)
