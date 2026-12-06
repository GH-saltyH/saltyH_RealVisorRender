import numpy as np
def erode(m,k):
    out=m.copy()
    for dy in range(-k,k+1):
        for dx in range(-k,k+1):
            out&=np.roll(np.roll(m,dy,0),dx,1)
    return out
def blur(a,k):
    out=np.zeros_like(a,dtype=float);n=0
    for dy in range(-k,k+1):
        for dx in range(-k,k+1):
            out+=np.roll(np.roll(a,dy,0),dx,1);n+=1
    return out/n
