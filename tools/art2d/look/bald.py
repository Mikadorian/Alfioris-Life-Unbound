import sys, json; sys.path.insert(0,'/home/claude/hairwork'); from heads import *
SKIN={'m':np.array([246,184,143]),'f':np.array([247,194,154])}
def skull_center(cx,cy,w,h,rot,view):
    if rot!=0: return cx,cy
    dx={'left':0.07,'right':-0.07}.get(view,0.0)*w
    return cx+dx, cy+h*0.04
def is_hairish(rgb):
    r,g,b=[rgb[...,i].astype(int) for i in range(3)]
    lum=(r*3+g*6+b)//10
    return (lum<140)&(r>=g)&(r>b-5)
def is_skin(rgb):
    r,g,b=[rgb[...,i].astype(int) for i in range(3)]
    return (r>190)&(g>130)&(b>95)&(r-b>50)
def process_frame(fr, cx, cy, s, rot, g, view='down'):
    x0,y0,x1,y1=HB[g]; w=(x1-x0)*s; h=(y1-y0)*s
    if rot!=0: w,h=h,w
    H,W=fr.shape[:2]
    yy,xx=np.mgrid[0:H,0:W]
    # region where hair may be
    head=((xx-cx)/(w*0.62))**2+((yy-cy)/(h*0.62))**2<=1
    reg=head.copy()
    if g=='f':
        if rot==0:
            reg|=(np.abs(xx-cx)<w*0.7)&(yy>cy)&(yy<cy+h*1.0)
        else:
            sgn=1 if rot==90 else -1   # long hair extends along body direction
            reg|=(np.abs(yy-cy)<h*0.7)&((xx-cx)*sgn>0)&(np.abs(xx-cx)<w*1.35)
    op=fr[...,3]>100
    hair=reg&op&is_hairish(fr[...,:3])
    sk=head&op&is_skin(fr[...,:3])
    # protect face: convex hull of skin in head
    pts=np.argwhere(sk)
    face=np.zeros((H,W),np.uint8)
    if len(pts)>=3:
        hull=cv2.convexHull(pts[:,::-1].astype(np.int32)); cv2.fillConvexPoly(face,hull,1)
        face=cv2.erode(face,np.ones((2,2),np.uint8))
    hair&=~(face.astype(bool))
    # skull ellipse to refill with skin
    scx,scy=skull_center(cx,cy,w,h,rot,view)
    skull=((xx-scx)/(w*0.31))**2+((yy-scy)/(h*0.36))**2<=1
    out=fr.copy()
    skin_col=SKIN[g]
    m8=hair.astype(np.uint8)
    inp=cv2.inpaint(np.ascontiguousarray(fr[...,:3]),m8,2,cv2.INPAINT_TELEA)
    for y,x in np.argwhere(hair):
        if skull[y,x]:
            out[y,x,:3]=(skin_col*0.93).astype(np.uint8); out[y,x,3]=255
        else:
            row=op[y]&~hair[y]
            L=row[max(0,x-7):x].any(); R=row[x+1:x+8].any()
            if L and R and not head[y,x]:
                out[y,x,:3]=inp[y,x]; out[y,x,3]=255
            else:
                out[y,x,3]=0
    # outline the skull: dark 1px edge where skull meets transparency
    return out, hair
def bald_sheet(g,k,S):
    a=load(S['png']); out=a.copy(); fw,fh=S['fw'],S['fh']
    for i,hd in enumerate(S['heads']):
        r,c=divmod(i,S['hf']); _,cx,cy,s,rot=hd
        fr=a[r*fh:(r+1)*fh,c*fw:(c+1)*fw]
        o,_=process_frame(fr,cx,cy,s,rot,g,DIRS[r])
        out[r*fh:(r+1)*fh,c*fw:(c+1)*fw]=o
    return out
