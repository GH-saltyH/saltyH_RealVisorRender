import struct,re,numpy as np
MODEL=__import__("os").path.join(__import__("os").path.dirname(__import__("os").path.abspath(__file__)),"../../../visors/visor_lando_2025Champion_maxquality_diet_face.kn5")
def load(names):
    blob=open(MODEL,'rb').read(); out={}
    for name in names:
        for m in re.finditer(name.encode(),blob):
            s=m.start()
            if s<8 or struct.unpack_from('<I',blob,s-4)[0]!=len(name) or struct.unpack_from('<I',blob,s-8)[0]!=2: continue
            p=m.end(); c=struct.unpack_from('<I',blob,p+8)[0]
            v=np.frombuffer(blob,'<f4',c*11,p+12).reshape(c,11).copy(); p+=12+c*44
            c=struct.unpack_from('<I',blob,p)[0]; i=np.frombuffer(blob,'<u2',c,p+4).reshape(-1,3).astype(np.int64)
            out[name]=(v,i)
    return out
