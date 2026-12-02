import numpy as np
def raster(P, W, H, chunk=400000):
    """P: (T,3,3) clip-ish coords: x,y in pixels, z depth (smaller=closer). returns tri id map (-1 none), bary (H,W,3), depth"""
    T=len(P)
    x,y,z=P[...,0],P[...,1],P[...,2]
    x0=np.clip(np.floor(x.min(1)),0,W-1).astype(np.int64); x1=np.clip(np.ceil(x.max(1)),0,W-1).astype(np.int64)
    y0=np.clip(np.floor(y.min(1)),0,H-1).astype(np.int64); y1=np.clip(np.ceil(y.max(1)),0,H-1).astype(np.int64)
    ok=(x.max(1)>=0)&(x.min(1)<W)&(y.max(1)>=0)&(y.min(1)<H)&np.isfinite(P).all((1,2))
    bw=(x1-x0+1);bh=(y1-y0+1);area=bw*bh
    ok&=area<200000
    ids=np.nonzero(ok)[0]
    best=np.full(W*H,np.inf);bid=np.full(W*H,-1,np.int64);bb=np.zeros((W*H,3))
    # process in chunks of candidate pixels
    cum=np.cumsum(area[ids]);start=0
    while start<len(ids):
        end=np.searchsorted(cum,(cum[start-1] if start>0 else 0)+chunk,side='right');end=max(end,start+1)
        t=ids[start:end];a=area[t]
        rep=np.repeat(np.arange(len(t)),a)
        off=np.arange(a.sum())-np.repeat(np.cumsum(a)-a,a)
        tt=t[rep];px=x0[tt]+off%bw[tt];py=y0[tt]+off//bw[tt]
        cx=px+.5;cy=py+.5
        ax,ay=x[tt,0],y[tt,0];bx,by=x[tt,1],y[tt,1];qx,qy=x[tt,2],y[tt,2]
        d=(by-qy)*(ax-qx)+(qx-bx)*(ay-qy)
        with np.errstate(all='ignore'):
            l0=((by-qy)*(cx-qx)+(qx-bx)*(cy-qy))/d
            l1=((qy-ay)*(cx-qx)+(ax-qx)*(cy-qy))/d
        l2=1-l0-l1
        inside=(l0>=-1e-6)&(l1>=-1e-6)&(l2>=-1e-6)&(np.abs(d)>1e-12)
        tt,px,py,l0,l1,l2=tt[inside],px[inside],py[inside],l0[inside],l1[inside],l2[inside]
        zz=l0*z[tt,0]+l1*z[tt,1]+l2*z[tt,2]
        pix=py*W+px
        order=np.lexsort((zz,pix));pix,zz,tt,l0,l1,l2=pix[order],zz[order],tt[order],l0[order],l1[order],l2[order]
        first=np.ones(len(pix),bool);first[1:]=pix[1:]!=pix[:-1]
        pix,zz,tt,l0,l1,l2=pix[first],zz[first],tt[first],l0[first],l1[first],l2[first]
        upd=zz<best[pix]
        p=pix[upd];best[p]=zz[upd];bid[p]=tt[upd];bb[p]=np.stack([l0[upd],l1[upd],l2[upd]],1)
        start=end
    return bid.reshape(H,W),bb.reshape(H,W,3),best.reshape(H,W)
