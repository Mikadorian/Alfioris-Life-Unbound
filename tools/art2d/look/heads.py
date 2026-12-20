import numpy as np, cv2, json, sys
from PIL import Image
SP='/home/claude/game/assets/art2d/sprites/'
DIRS=['down','left','right','up']
def load(n): return np.array(Image.open(SP+n+'.png').convert('RGBA'))
def frames(meta_sheet, arr):
    hf,vf=meta_sheet
    fw,fh=arr.shape[1]//hf, arr.shape[0]//vf
    return fw,fh
# idle head boxes (base sheet, frame col 0) per gender/direction: x0,y0,x1,y1
HB={'m':(9,5,32,26),'f':(9,6,32,27)}
def templates(g):
    a=load('char_human_%s'%g); x0,y0,x1,y1=HB[g]; T={}
    for r,d in enumerate(DIRS):
        T[d]=a[r*66+y0:r*66+y1, x0:x1].copy()
    return T
def match(frame, tmpl, scales, rots=(0,)):
    best=(-1,None)
    F=frame[...,:3].astype(np.float32); Fa=frame[...,3]
    Fp=F*(Fa[...,None]>100)
    for rot in rots:
        t=tmpl
        if rot==90: t=np.rot90(tmpl,1).copy()
        if rot==-90: t=np.rot90(tmpl,-1).copy()
        for s in scales:
            th,tw=max(4,int(round(t.shape[0]*s))),max(4,int(round(t.shape[1]*s)))
            if th>=F.shape[0] or tw>=F.shape[1]: continue
            ts=cv2.resize(t,(tw,th),interpolation=cv2.INTER_AREA)
            T3=ts[...,:3].astype(np.float32)*(ts[...,3:]>100); M=(ts[...,3]>100).astype(np.float32)
            M3=np.dstack([M]*3)
            res=cv2.matchTemplate(Fp,T3,cv2.TM_CCORR_NORMED,mask=M3)
            res=np.nan_to_num(res,nan=-1,posinf=-1,neginf=-1)
            _,mv,_,ml=cv2.minMaxLoc(res)
            if mv>best[0]: best=(mv,(ml[0]+tw/2.0, ml[1]+th/2.0, s, rot))
    return best
