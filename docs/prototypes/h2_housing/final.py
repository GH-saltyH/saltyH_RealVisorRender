import sys,os;sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np;from PIL import Image,ImageDraw
from proto import tonemap
S,I,OUT=sys.argv[1:4]
def lab(im,t):
    im=im.copy();d=ImageDraw.Draw(im);d.rectangle((0,0,8*len(t)+8,14),fill=(0,0,0));d.text((4,2),t,fill=(255,230,0));return im
W=640
def ref(n,box):
    im=Image.open(f'{I}/{n}').convert('RGB');w,h=im.size;c=im.crop((0,int(h*box),w,h));return c.resize((W,int(W*c.size[1]/c.size[0])))
refs=[lab(ref('6.png',.55),'REF 6 (sunset backlit)'),lab(ref('3.png',.55),'REF 3 (sun on band)'),lab(ref('4.png',.55),'REF 4 (shade)'),lab(ref('1.webp',.55),'REF 1')]
def proto(n,t):
    z=np.load(f'{S}/proto_{n}.npz');out=[]
    for k,lb in (('A','A current (native + H1 C1e)'),('B','B proposed H2')):
        x=(tonemap(z[k],1.0)*255).astype(np.uint8);x=x[int(x.shape[0]*.45):]
        out.append(lab(Image.fromarray(x),f'{t} | {lb}'))
    return out
rows=[refs[0:2],refs[2:4]]
for n,t in (('chin_S1_backlit_sunset','backlit sunset'),('chin_S2_side_sun','side sun'),('chin_S3_sun_behind','sun behind (shade)'),('left_S2_side_sun','left, side sun')):
    rows.append(proto(n,t))
H=sum(max(a.size[1],b.size[1]) for a,b in rows);canvas=Image.new('RGB',(2*W,H));y=0
for a,b in rows:
    canvas.paste(a,(0,y));canvas.paste(b,(W,y));y+=max(a.size[1],b.size[1])
canvas.save(f'{OUT}/h2_ref_vs_A_vs_B.jpg',quality=88)
Image.open(f'{S}/proto_compare.png').save(f'{OUT}/h2_full_views.jpg',quality=85)
