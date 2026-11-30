"""upscale_scratch_source.py -- clean 4096 x 2160 upscale of a low-res scratch / dust source (docs/RAINFX_V2_TRAIL_REVIEW3.md
section 105). Usage: python upscale_scratch_source.py [P=1.2] [FLOOR_SIGMA=1.2] src.jpg
  1. background (median 31) removed, grain sigma by MAD
  2. oriented smoothing ALONG lines at native res (16 directions x 9 px); both half-kernels must see the line
     (a dot is seen by one half only -> no halo / end overshoot); blended by lineness
  3. soft floor FLOOR_SIGMA x sigma (JPEG grain), bicubic upscale (no ringing), global curve ^P (narrows the soft profile)
"""
import cv2, numpy as np, sys
src=sys.argv[3] if len(sys.argv)>3 else 'scratch_src.jpg'
TW,TH=4096,2160
P=float(sys.argv[1]) if len(sys.argv)>1 else 2.0
FK=float(sys.argv[2]) if len(sys.argv)>2 else 1.5
g=cv2.imread(src,cv2.IMREAD_GRAYSCALE).astype(np.float32)/255
bg=cv2.medianBlur((g*255).astype(np.uint8),31).astype(np.float32)/255
s=g-bg
sig=1.4826*np.median(np.abs(s-np.median(s)))
# oriented smoothing at native res (JPEG blocks / grain along the line averaged out)
K,L=16,9
R=np.empty((K,)+s.shape,np.float32); c=L//2
def half(t,sgn):
    ker=np.zeros((L,L),np.float32); dx,dy=np.cos(t)*c*sgn,np.sin(t)*c*sgn
    cv2.line(ker,(c*16,c*16),(int(round((c+dx)*16)),int(round((c+dy)*16))),1.0,1,cv2.LINE_AA,4)
    return ker/ker.sum()
for k in range(K):
    t=np.pi*k/K
    # both halves must see the line (a dot is seen by one half only -> no halo, no end overshoot)
    R[k]=np.minimum(cv2.filter2D(s,-1,half(t,1)),cv2.filter2D(s,-1,half(t,-1)))
Rmax=R.max(0); Rmean=R.mean(0); del R
coh=np.clip((Rmax-Rmean)/np.maximum(np.abs(Rmax),1e-6),0,1)
w=np.clip((coh-0.3)/0.3,0,1); w=cv2.GaussianBlur(w,(0,0),0.7)
so=s*(1-w)+Rmax*w
# soft floor: grain below FK sigma removed (lines keep their along-line average, dots their peak)
so=np.maximum(so-FK*sig,0)
u=np.clip(cv2.resize(so,(TW,TH),interpolation=cv2.INTER_CUBIC),0,None)
# width compression without ringing
pk=np.percentile(u[u>0],99.97)
v=np.power(np.clip(u/pk,0,1),P)   # global curve: narrows the soft upscaled profile, no halo (background is 0)
tag='P%.1f_F%.1f'%(P,FK)
cv2.imwrite('up5_%s.png'%tag,(v*65535+0.5).astype(np.uint16))
ref=cv2.resize(g,(TW,TH),interpolation=cv2.INTER_CUBIC); pk_ref=np.percentile(ref,99.97)-np.median(ref)
rows=[]
for (x,y) in [(2700,700),(400,1450),(1700,250),(3000,1300)]:
    a=ref[y:y+340,x:x+600]; b=v[y:y+340,x:x+600]
    rows.append(np.concatenate([np.clip((a-np.median(ref))/(pk_ref),0,1),np.ones((340,6)),b],1))
cmp=np.concatenate([np.concatenate([r,np.ones((6,r.shape[1]))],0) for r in rows],0)
cv2.imwrite('cmp5_%s.png'%tag,(np.clip(cmp,0,1)**0.6*255).astype(np.uint8))
print(tag,'sigma',sig*255)
