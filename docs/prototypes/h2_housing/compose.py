import sys,os;sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np;from PIL import Image,ImageDraw
from proto import tonemap
S=sys.argv[1];EXP=float(sys.argv[2]) if len(sys.argv)>2 else 1.0
rows=[];stats={};crops=[]
import glob
names=[os.path.basename(f)[6:-4] for f in sorted(glob.glob(S+'/proto_*_S*.npz'))]
for n in names:
    z=np.load(f'{S}/proto_{n}.npz');A,B,mid=z['A'],z['B'],z['mid']
    ims=[]
    for lab,X in (('A current',A),('B proposed',B)):
        im=Image.fromarray((tonemap(X,EXP)*255).astype(np.uint8));d=ImageDraw.Draw(im);d.text((6,4),f'{n} | {lab}',fill=(255,255,0))
        ims.append(np.asarray(im))
        lum=X@np.array([.2126,.7152,.0722])*EXP
        for k,zn in ((2,'fabric'),(1,'band'),(3,'face'),(4,'balaclava')):
            s=mid==k
            if s.sum()>50: stats[f'{n}|{lab}|{zn}']=[round(float(np.percentile(lum[s],50)),4),round(float(np.percentile(lum[s],99)),4),int(s.sum())]
            sl=s&(z['sunvis']>.15)
            if sl.sum()>200: stats[f'{n}|{lab}|{zn}|SUNLIT']=[round(float(np.percentile(lum[sl],50)),4),round(float(np.percentile(lum[sl],99)),4),int(sl.sum())]
    rows.append(np.concatenate(ims,1));crops.append(np.concatenate([x[int(x.shape[0]*.5):] for x in ims],1))
Image.fromarray(np.concatenate(rows,0)).save(f'{S}/proto_compare.png');Image.fromarray(np.concatenate(crops,0)).save(f'{S}/proto_crops.png')
for k,v in stats.items(): print(k,v)
