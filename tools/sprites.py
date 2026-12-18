import cv2, numpy as np, os, sys
from PIL import Image
HD_H=144  # висота персонажа в пікселях (HD)
SRC="/home/claude/src_data"; OUT="/home/claude/game/assets/sprites"; os.makedirs(OUT,exist_ok=True)
def remove_bg(path, tol):
    img = cv2.imread(path, cv2.IMREAD_COLOR); h,w=img.shape[:2]
    mask = np.zeros((h+2,w+2),np.uint8); flags = 4|(255<<8)|cv2.FLOODFILL_MASK_ONLY
    for x in range(0,w,4):
        for y in (0,h-1):
            if mask[y+1,x+1]==0: cv2.floodFill(img,mask,(x,y),0,(tol,)*3,(tol,)*3,flags)
    for y in range(0,h,4):
        for x in (0,w-1):
            if mask[y+1,x+1]==0: cv2.floodFill(img,mask,(x,y),0,(tol,)*3,(tol,)*3,flags)
    a = np.where(mask[1:-1,1:-1]>0,0,255).astype(np.uint8)
    a = cv2.morphologyEx(a, cv2.MORPH_OPEN, np.ones((5,5),np.uint8))
    rgba = cv2.cvtColor(img, cv2.COLOR_BGR2BGRA); rgba[:,:,3]=a
    return rgba
def split_views(rgba, minarea=20000):
    a = rgba[:,:,3]
    n,lab,st,_ = cv2.connectedComponentsWithStats((a>0).astype(np.uint8))
    comps = [st[i] for i in range(1,n) if st[i,cv2.CC_STAT_AREA]>minarea]
    comps.sort(key=lambda s:s[0])
    views=[]
    for s in comps:
        x,y,w,h = s[0],s[1],s[2],s[3]
        sub = rgba[y:y+h, x:x+w].copy()
        # keep only this component region pixels (others zero)
        m = (lab[y:y+h,x:x+w]>0)
        sub[:,:,3] = np.where(m, sub[:,:,3], 0)
        views.append(sub)
    return views
def to_pixel(sub, height, sharpen=True):
    h,w = sub.shape[:2]; nw = max(1,round(w*height/h))
    # premultiplied area resize
    rgb = sub[:,:,:3].astype(np.float32); a = sub[:,:,3:4].astype(np.float32)/255
    pm = cv2.resize(rgb*a,(nw,height),interpolation=cv2.INTER_AREA)
    aa = cv2.resize(a[:,:,0],(nw,height),interpolation=cv2.INTER_AREA)
    rgb2 = pm/np.maximum(aa[:,:,None],1e-3)
    if sharpen:
        bl = cv2.GaussianBlur(rgb2,(0,0),0.8); rgb2 = np.clip(rgb2*1.25-bl*0.25,0,255)
    # HD: м'який край альфи (згладжування), а не бінарний піксельний
    alpha = np.clip((aa-0.08)/0.84*255,0,255).astype(np.uint8)
    out = np.dstack([np.clip(rgb2,0,255).astype(np.uint8), alpha])
    # dark outline where alpha edge
    return out
def save(arr, name):
    Image.fromarray(cv2.cvtColor(arr, cv2.COLOR_BGRA2RGBA)).save(f"{OUT}/{name}.png")
def frames_sheet(views, height, name, recolor=None):
    # views: front, side(right-facing? source side faces right), back
    front, side, back = [to_pixel(v,height) for v in views]
    if recolor: front,side,back = [recolor(x) for x in (front,side,back)]
    left = side[:, ::-1].copy()  # source side faces right
    dirs = [front, left, side, back]  # down, left, right, up rows
    K = height/60.0
    fw = max(d.shape[1] for d in dirs)+int(4*K); fh = height+int(8*K)
    nfr = 5  # idle + 4 walk
    sheet = np.zeros((fh*4, fw*nfr, 4), np.uint8)
    for r,d in enumerate(dirs):
        for f in range(nfr):
            fr = d.copy()
            dy = 0
            if f>0:
                ph = [0,1,0,-1][f-1]
                dy = int(round(K)) if f in (1,3) else 0
                hip = int(height*0.62)
                lower = fr[hip:].copy(); fr[hip:]=0
                # shear lower body per row to fake stride
                rows = lower.shape[0]
                for i in range(rows):
                    s = int(round(ph*2.2*K*(i/rows)))
                    lower[i] = np.roll(lower[i], s, axis=0)
                fr[hip:] = lower
            x0 = (fw-fr.shape[1])//2; y0 = fh-fr.shape[0]-int(2*K) - dy
            reg = sheet[r*fh+y0:r*fh+y0+fr.shape[0], f*fw+x0:f*fw+x0+fr.shape[1]]
            a = fr[:,:,3:4].astype(np.float32)/255
            reg[:] = (fr*a + reg*(1-a)).astype(np.uint8)
            reg[:,:,3] = np.maximum(reg[:,:,3], fr[:,:,3])
    save(sheet, name)
    return fw, fh
def recolor_baker(px):
    out=px.copy(); hsv=cv2.cvtColor(out[:,:,:3],cv2.COLOR_BGR2HSV).astype(int)
    h=out.shape[0]; rows=np.arange(h)[:,None]
    H,S,V=hsv[:,:,0],hsv[:,:,1],hsv[:,:,2]
    vest=(out[:,:,3]>0)&(H>=5)&(H<=22)&(V<120)&(S>60)&(rows>h*0.22)&(rows<h*0.6)
    vest=cv2.morphologyEx(vest.astype(np.uint8),cv2.MORPH_CLOSE,np.ones((5,5),np.uint8)).astype(bool)&(out[:,:,3]>0)
    shade=np.clip((cv2.GaussianBlur(V.astype(np.float32),(0,0),2.5)-30)/90.0,0,1)
    for c,base in zip((0,1,2),(200,222,236)):
        out[:,:,c]=np.where(vest,(base*(0.72+0.28*shade)).astype(np.uint8),out[:,:,c])
    # cloth cap on top of head
    ys,xs=np.where(out[:,:,3]>0); top=ys.min(); cols=xs[ys<top+3]
    if len(cols):
        cx=int(cols.mean()); K=h/60.0
        x0,x1=int(cx-5.5*K),int(cx+5.5*K); y0,y1=max(0,int(top+1*K)),int(top+6*K)
        cv2.rectangle(out,(x0,y0),(x1,y1),(150,165,175,255),-1,cv2.LINE_AA)
        cv2.rectangle(out,(x0+2,y0+2),(x1-2,y1-2),(228,238,244,255),-1,cv2.LINE_AA)
    return out
def _old_baker(px):
    out = px.copy(); b,g,r,a = [out[:,:,i].astype(int) for i in range(4)]
    # brown vest (dark brown) -> cream apron
    lum = (r+g+b)/3
    vest = (a>0)&(r>g)&(g>b)&(lum<95)&(lum>35)&(r-b<70)
    h = out.shape[0]
    rows = np.arange(h)[:,None]
    sel = vest & (rows>h*0.2) & (rows<h*0.58)
    out[sel,0]=np.clip(lum[sel]*1.9+40,0,255); out[sel,1]=np.clip(lum[sel]*2.0+45,0,255); out[sel,2]=np.clip(lum[sel]*2.0+50,0,255)
    return out
def recolor_dress_blue(px):
    out=px.copy(); hsv=cv2.cvtColor(out[:,:,:3],cv2.COLOR_BGR2HSV)
    H=hsv[:,:,0].astype(int); S=hsv[:,:,1].astype(int)
    sel=(out[:,:,3]>0)&(H>=24)&(H<=45)&(S>40)
    hsv[:,:,0]=np.where(sel,108,hsv[:,:,0]).astype(np.uint8)
    out[:,:,:3]=cv2.cvtColor(hsv,cv2.COLOR_HSV2BGR)
    return out
def recolor_trader(px):
    # торговець: жилет темно-бірюзовий, сорочка тепліша
    out=px.copy(); hsv=cv2.cvtColor(out[:,:,:3],cv2.COLOR_BGR2HSV)
    H=hsv[:,:,0].astype(int); S=hsv[:,:,1].astype(int); V=hsv[:,:,2].astype(int)
    h=out.shape[0]; rows=np.arange(h)[:,None]
    vest=(out[:,:,3]>0)&(H>=5)&(H<=22)&(V<120)&(S>60)&(rows>h*0.22)&(rows<h*0.6)
    hsv[:,:,0]=np.where(vest,95,hsv[:,:,0]).astype(np.uint8)
    hsv[:,:,1]=np.where(vest,np.clip(S*1.1,0,255),hsv[:,:,1]).astype(np.uint8)
    out[:,:,:3]=cv2.cvtColor(hsv,cv2.COLOR_HSV2BGR)
    return out
def _old_blue(px):
    out=px.copy(); b,g,r,a=[out[:,:,i].astype(int) for i in range(4)]
    green = (a>0)&(g>r)&(g>b)
    out[green,0]=np.clip(g[green]*1.2,0,255); out[green,1]=np.clip(g[green]*0.75,0,255); out[green,2]=np.clip(r[green]*0.55,0,255)
    return out
meta={}
for src,name,rc in [("human_m.png","human_m",None),("human_f.png","human_f",None),("human_m.png","npc_baker",recolor_baker),("human_f.png","npc_farmer",recolor_dress_blue),("human_m.png","npc_trader",recolor_trader)]:
    rgba = remove_bg(f"{SRC}/{src}", 6); views = split_views(rgba)
    assert len(views)==3, (src,len(views))
    fw,fh = frames_sheet(views, HD_H, name, rc); meta[name]=(fw,fh)
for src,name,h in [("hare.png","hare",64),("fox.png","fox",72)]:
    rgba = remove_bg(f"{SRC}/{src}", 10); views = split_views(rgba)
    v = to_pixel(views[0], h)  # side view facing left
    save(v, name); meta[name]=v.shape[1::-1]
print(meta)
