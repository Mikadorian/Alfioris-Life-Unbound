import sys, json; sys.path.insert(0,'/home/claude/hairwork'); from bald import *
CM=json.load(open('/home/claude/src10/hair_meta.json'))['cells']
TC=(2.0,-4.0); THW=33.0
def cell(style,view):
    k='s%02d_%s'%(style,view); flip=False
    if k not in CM:
        k='s%02d_%s'%(style,'left' if view=='right' else 'right'); flip=True
    a=np.array(Image.open('/home/claude/src10/hair_cells/%s.png'%k)); ox,oy,w,h=CM[k]
    if flip:
        a=a[:,::-1].copy(); ox=-(ox+w)
    c=a[...,:3].astype(int); r,g,b=c[...,0],c[...,1],c[...,2]
    skin=(r>200)&(g>140)&(b>100)&(r-b>45)&(r-g>25)
    # also light-shade skin (ear shading)
    skin|=(r>175)&(g>110)&(b>80)&(r-b>55)&(r-g>40)&(g-b>15)&(r<235)&(np.abs((r-g)-(g-b))<40)
    a[...,3]=np.where(skin,0,a[...,3])
    # remove thin face outline: pixels with alpha whose 5x5 neighbourhood is mostly removed skin
    sk=skin.astype(np.uint8)
    near=cv2.blur(sk.astype(np.float32),(7,7))
    dark=(c.sum(-1)<260)
    a[...,3]=np.where(dark&(near>0.35),0,a[...,3])
    m=(a[...,3]>128).astype(np.uint8)
    m=cv2.morphologyEx(m,cv2.MORPH_OPEN,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(5,5)))
    n,lab,st,_=cv2.connectedComponentsWithStats(m)
    keep=np.zeros_like(m)
    if n>1:
        big=st[1:,4].max()
        for i in range(1,n):
            if st[i,4]>=max(60,big*0.04): keep[lab==i]=1
    a[...,3]=np.where(keep>0,a[...,3],0)
    return a,ox,oy
def scaled(style,view,k,rot=0):
    a,ox,oy=cell(style,view)
    # translate so template skull center at origin
    h,w=a.shape[:2]
    nw,nh=max(1,int(round(w*k))),max(1,int(round(h*k)))
    pre=a.astype(np.float32); pre[...,:3]*=pre[...,3:]/255.0
    sm=cv2.resize(pre,(nw,nh),interpolation=cv2.INTER_AREA)
    al=sm[...,3]; rgb=sm[...,:3]/np.maximum(al[...,None],1)*255
    al=np.where(al>110,255,0)
    out=np.dstack([np.clip(rgb,0,255),al]).astype(np.uint8)
    offx=(ox-TC[0])*k; offy=(oy-TC[1])*k
    if rot==90: out=np.rot90(out,1).copy(); offx,offy=offy,-(offx+nw)
    elif rot==-90: out=np.rot90(out,-1).copy(); offx,offy=-(offy+nh),offx
    return out,offx,offy
def composite(baldfr,cx,cy,s,rot,g,style,view):
    x0,y0,x1,y1=HB[g]; w=(x1-x0)*s; h=(y1-y0)*s
    k=(w*0.36)/THW*1.08
    ov,ox,oy=scaled(style,view,k,rot)
    scx,scy=skull_center(cx,cy,w,h,rot,view)
    im=Image.fromarray(baldfr); im.alpha_composite(Image.fromarray(ov),(int(round(scx+ox)),int(round(scy+oy))))
    return np.array(im)
