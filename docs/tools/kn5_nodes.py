import struct,sys
import numpy as np
f=open(sys.argv[1],'rb');b=f.read();o=0
def rd(fmt):
    global o;v=struct.unpack_from(fmt,b,o);o+=struct.calcsize(fmt);return v
def s():
    n,=rd('<i');global o;t=b[o:o+n].decode('latin1');o+=n;return t
assert b[:6]==b'sc6969';o=6;ver,=rd('<i')
if ver>5: rd('<i')
nt,=rd('<i')
for _ in range(nt):
    rd('<i');s();sz,=rd('<i');o+=sz
nm,=rd('<i')
for _ in range(nm):
    s();s();rd('<bb');rd('<i');np_,=rd('<i')
    for _ in range(np_): s();rd('<f');rd('<9f')
    ns,=rd('<i')
    for _ in range(ns): s();rd('<i');s()
want=sys.argv[2:]
out={}
def node(parentM,path):
    cls,=rd('<i');name=s();nc,=rd('<i');rd('<b')
    M=parentM
    if cls==1:
        m=np.array(rd('<16f')).reshape(4,4);M=m@parentM
    elif cls==2:
        rd('<bbb');vc,=rd('<i');global o
        v=np.frombuffer(b,dtype='<f4',count=vc*11,offset=o).reshape(vc,11);o+=vc*44
        ic,=rd('<i');o+=ic*2;rd('<i');rd('<i');rd('<ff');rd('<4f');rd('<b')
        p=np.c_[v[:,:3],np.ones(vc)]@M
        out.setdefault('MESH',[]).append((name,p[:,:3].min(0),p[:,:3].max(0)))
    elif cls==3:
        rd('<bbb');bc,=rd('<i')
        for _ in range(bc): s();rd('<16f')
        vc,=rd('<i');o+=vc*76;ic,=rd('<i');o+=ic*2;rd('<i');rd('<i');rd('<ff')
    if any(w in name for w in want): print(f'{path}/{name}: pos {M[3,:3].round(4)} X {M[0,:3].round(3)} Y {M[1,:3].round(3)} Z {M[2,:3].round(3)}')
    for _ in range(nc): node(M,path+'/'+name)
node(np.eye(4),'')
for n,a,c in out.get('MESH',[]):
    if any(w.lower() in n.lower() for w in ['helmet','head','casco','visor']): print('mesh',n,a.round(3),c.round(3))
