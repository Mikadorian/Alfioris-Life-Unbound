import sys, json, os; sys.path.insert(0,'/home/claude/hairwork'); from overlay import *
OUT='/home/claude/game/assets/art2d/look/'; os.makedirs(OUT,exist_ok=True)
SRC='/home/claude/src10/'
K0=0.36*23/THW*1.08
def cls_of(s): return '%03d'%int(round(round(s/0.05)*0.05*100))
# ---------- hats -> template coords
HATM={'armor_a':json.load(open(SRC+'hat_meta_armor_a.json')),'work_clothes':json.load(open(SRC+'hat_meta_work_clothes.json'))}
HSC={'armor_a':(60/44.0,1.0,0.56),'work_clothes':(60/39.0,1.0,0.7)}
s44=None
def face_zone(view):
    a,ox,oy=cell_raw(44,view)
    c=a[...,:3].astype(int); r,g,b=c[...,0],c[...,1],c[...,2]
    sk=((r>200)&(g>140)&(b>100)&(r-b>45)&(a[...,3]>200)).astype(np.uint8)
    pts=np.argwhere(sk); m=np.zeros_like(sk)
    hull=cv2.convexHull(pts[:,::-1].astype(np.int32)); cv2.fillConvexPoly(m,hull,1)
    return m,ox,oy
def cell_raw(style,view):
    k='s%02d_%s'%(style,view); flip=False
    if k not in CM: k='s%02d_%s'%(style,'left' if view=='right' else 'right'); flip=True
    a=np.array(Image.open(SRC+'hair_cells/%s.png'%k)); ox,oy,w,h=CM[k]
    if flip: a=a[:,::-1].copy(); ox=-(ox+w)
    return a,ox,oy
FZ={v:face_zone(v) for v in ['down','left','right']}
def hat_cell(name,row,view):
    src_view={'down':'down','up':'up','left':'right','right':'right'}[view]
    k='%s_%02d_%s'%(name,row,src_view)
    if k not in HATM[name]: return None
    a=np.array(Image.open(SRC+'hat_cells/%s.png'%k)); ox,oy,w,h=HATM[name][k]
    if view=='left': a=a[:,::-1].copy(); ox=-(ox+w)
    sc,dx,dy=HSC[name]
    nw,nh=int(round(w*sc)),int(round(h*sc))
    a=cv2.resize(a,(nw,nh),interpolation=cv2.INTER_CUBIC); ox=ox*sc+dx; oy=oy*sc+dy
    c=a[...,:3].astype(int); r,g,b=c[...,0],c[...,1],c[...,2]
    skin=(r>190)&(g>125)&(b>90)&(r-b>45)&(r-g>25)
    a[...,3]=np.where(skin,0,a[...,3])
    closed=False
    if view!='up':
        fz,fx,fy=FZ[view]; H,W=a.shape[:2]; vals=[]
        for y in range(H):
            ty=int(oy+y); fyy=ty-fy
            if ty<-4 or fyy<0 or fyy>=fz.shape[0]: continue
            for x in range(W):
                fxx=int(ox+x-fx)
                if 0<=fxx<fz.shape[1] and fz[fyy,fxx] and a[y,x,3]>128: vals.append(c[y,x])
        if len(vals)>20:
            v=np.array(vals); lum=(v[:,0]*3+v[:,1]*6+v[:,2])/10
            closed=lum.mean()>95 and (v.max(1)-v.min(1)).mean()<60
    if view!='up' and not closed:
        fz,fx,fy=FZ[view]
        H,W=a.shape[:2]
        # face zone below brow (template y>-10) cleared
        for y in range(H):
            ty=int(oy+y)
            if ty<-10: continue
            fyy=ty-fy
            if fyy<0 or fyy>=fz.shape[0]: continue
            for x in range(W):
                fxx=int(ox+x-fx)
                if 0<=fxx<fz.shape[1] and fz[fyy,fxx]: a[y,x,3]=0
    m=(a[...,3]>128).astype(np.uint8)
    m=cv2.morphologyEx(m,cv2.MORPH_OPEN,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(5,5)))
    n,lab,st,_=cv2.connectedComponentsWithStats(m); keep=np.zeros_like(m)
    if n>1:
        big=st[1:,4].max()
        for i in range(1,n):
            if st[i,4]>=max(60,big*0.05): keep[lab==i]=1
    a[...,3]=np.where(keep>0,255,0).astype(np.uint8)
    # clip line: lowest hat pixel at skull sides (template |x-2| in 22..36)
    ys=[]
    for x in range(a.shape[1]):
        tx=ox+x-2
        if 22<=abs(tx)<=36 and a[:,x,3].any(): ys.append(oy+np.nonzero(a[:,x,3])[0].max())
    clip=float(np.percentile(ys,30)) if ys else -40.0
    return a,ox,oy,clip
def downscale(a,ox,oy,k,rot):
    h,w=a.shape[:2]; nw,nh=max(1,int(round(w*k))),max(1,int(round(h*k)))
    pre=a.astype(np.float32); pre[...,:3]*=pre[...,3:]/255.0
    sm=cv2.resize(pre,(nw,nh),interpolation=cv2.INTER_AREA)
    al=sm[...,3]; rgb=sm[...,:3]/np.maximum(al[...,None],1)*255
    out=np.dstack([np.clip(rgb,0,255),np.where(al>110,255,0)]).astype(np.uint8)
    offx=(ox-TC[0])*k; offy=(oy-TC[1])*k
    if rot==90: out=np.rot90(out,1).copy(); offx,offy=offy,-(offx+nw)
    elif rot==-90: out=np.rot90(out,-1).copy(); offx,offy=-(offy+nh),offx
    return out,offx,offy
# ---------- heads per sheet, bald sheets
need={}   # cls -> set(rot)
for g in ['m','f']:
    H=json.load(open('heads_%s.json'%g)); outj={}
    for key_,S in H.items():
        bald=bald_sheet(g,key_,S)
        fn='%s_bald_%s.png'%(g,key_); Image.fromarray(bald).save(OUT+fn)
        fr=[]
        for i,hd in enumerate(S['heads']):
            r,c=divmod(i,S['hf']); _,cx,cy,s,rot=hd
            x0,y0,x1,y1=HB[g]; w=(x1-x0)*s; h=(y1-y0)*s
            if rot!=0: w,h=h,w
            scx,scy=skull_center(cx,cy,w,h,rot,DIRS[r])
            cl=cls_of(s); need.setdefault(cl,set()).add(int(rot))
            fr.append([round(scx,1),round(scy,1),cl,int(rot)])
        outj[key_]={'png':S['png'],'bald':fn,'fw':S['fw'],'fh':S['fh'],'hf':S['hf'],'vf':S['vf'],'frames':fr}
    json.dump(outj,open(OUT+'%s_heads.json'%g,'w'))
print('classes',{k:sorted(v) for k,v in need.items()})
# ---------- atlases
HATS=[('armor_a',r) for r in range(20)]+[('work_clothes',r) for r in range(24)]
hat_src={}
for name,row in HATS:
    for v in ['down','up','left','right']:
        hc=hat_cell(name,row,v)
        if hc: hat_src[(name,row,v)]=hc
hair_src={}
for st in range(70):
    for v in ['down','up','left','right']:
        hair_src[(st,v)]=cell(st,v)
OPEN={'a_6','a_8','a_9','a_10','a_12','a_13','a_14','a_16','a_17','a_18'}
def build_atlas(kind,cl,rots):
    k=K0*int(cl)/100.0; entries=[]; imgs=[]
    items=hair_src.items() if kind=='hair' else hat_src.items()
    for key_,val in items:
        a,ox,oy=val[0],val[1],val[2]
        view=key_[-1]
        for rot in rots:
            if rot!=0 and view not in('left','right'): continue
            o,dx,dy=downscale(a,ox,oy,k,rot)
            ident=('%d'%key_[0] if kind=='hair' else '%s_%d'%(key_[0][0],key_[1]))
            e={'id':ident,'view':view,'rot':rot,'ox':round(dx,2),'oy':round(dy,2),'w':o.shape[1],'h':o.shape[0]}
            if kind=='hat': e['clip']=(-999.0 if ident in OPEN else round((val[3]-TC[1])*k,2))
            entries.append(e); imgs.append(o)
    # shelf pack
    W=512; x=y=rowh=0
    for e,o in zip(entries,imgs):
        if x+e['w']>W: x=0; y+=rowh+1; rowh=0
        e['x'],e['y']=x,y; x+=e['w']+1; rowh=max(rowh,e['h'])
    Ht=y+rowh+1; A=np.zeros((Ht,W,4),np.uint8)
    for e,o in zip(entries,imgs): A[e['y']:e['y']+e['h'],e['x']:e['x']+e['w']]=o
    Image.fromarray(A).save(OUT+'%s_%s.png'%(kind,cl))
    return {'%s|%s|%d'%(e['id'],e['view'],e['rot']):[e['x'],e['y'],e['w'],e['h'],e['ox'],e['oy']]+([e['clip']] if kind=='hat' else []) for e in entries}
idx={'hair':{},'hat':{}}
for cl,rots in need.items():
    rots=sorted(rots)
    idx['hair'][cl]=build_atlas('hair',cl,rots); idx['hat'][cl]=build_atlas('hat',cl,rots)
json.dump(idx,open(OUT+'atlas_index.json','w'))
# hat icons (front view, 32px)
os.makedirs(OUT+'icons',exist_ok=True)
for name,row in HATS:
    hc=hat_src.get((name,row,'down'))
    if not hc: continue
    a=np.array(Image.open(SRC+'hat_cells/%s_%02d_down.png'%(name,row)))
    h,w=a.shape[:2]; s=30.0/max(h,w)
    o=cv2.resize(a,(max(1,int(w*s)),max(1,int(h*s))),interpolation=cv2.INTER_AREA)
    o[...,3]=np.where(o[...,3]>110,255,0)
    I=Image.new('RGBA',(32,32)); I.alpha_composite(Image.fromarray(o),((32-o.shape[1])//2,(32-o.shape[0])//2))
    I.save(OUT+'icons/hat_%s_%d.png'%(name[0],row))
print('done')
