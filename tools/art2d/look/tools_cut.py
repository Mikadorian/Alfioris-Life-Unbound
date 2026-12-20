import numpy as np, cv2, sys, json
from PIL import Image
def key(path):
    im=np.array(Image.open(path).convert('RGB')).astype(np.int32)
    r,g,b=im[...,0],im[...,1],im[...,2]
    # magenta distance: high r, high b, low g
    mag=(np.minimum(r,b)-g)
    alpha=np.clip((150-mag)*255//90,0,255).astype(np.uint8)   # mag>=150 ->0, <=60 ->255
    # despill: pull r,b down toward g where semi
    out=im.copy()
    spill=np.clip(np.minimum(r,b)-g-20,0,None)
    m=np.minimum(r,b)>g+20
    out[...,0]=np.where(m,r-spill*0.9,r); out[...,2]=np.where(m,b-spill*0.9,b)
    out=np.clip(out,0,255).astype(np.uint8)
    return np.dstack([out,alpha])
def blobs(rgba,minarea=300,dil=9):
    a=(rgba[...,3]>128).astype(np.uint8)
    k=cv2.dilate(a,np.ones((dil,dil),np.uint8))
    n,lab,st,cen=cv2.connectedComponentsWithStats(k)
    res=[]
    for i in range(1,n):
        x,y,w,h,ar=st[i]
        if ar<minarea: continue
        res.append((x,y,w,h,cen[i][0],cen[i][1]))
    return res
