import json, numpy as np, sys
from PIL import Image
L='/home/claude/game/assets/art2d/look/'
IDX=json.load(open(L+'atlas_index.json'))
DIRS=['down','left','right','up']
def compose(g,sheet,hair,hat=None):
    H=json.load(open(L+'%s_heads.json'%g))[sheet]
    im=Image.open(L+H['bald']).convert('RGBA')
    for i,(scx,scy,cl,rot) in enumerate(H['frames']):
        r,c=divmod(i,H['hf']); v=DIRS[r]
        bx,by=c*H['fw'],r*H['fh']
        clip=None
        if hat:
            e=IDX['hat'][cl].get('%s|%s|%d'%(hat,v,rot))
            if e: clip=e[6]
        e=IDX['hair'][cl].get('%s|%s|%d'%(hair,v,rot))
        if e:
            A=Image.open(L+'hair_%s.png'%cl); x,y,w,h,ox,oy=e[:6]
            cut=0
            if clip is not None and rot==0: cut=int(max(0,min(h,round(clip-oy))))
            sub=A.crop((x,y+cut,x+w,y+h)); im.alpha_composite(sub,(int(round(bx+scx+ox)),int(round(by+scy+oy+cut))))
        if hat:
            e=IDX['hat'][cl].get('%s|%s|%d'%(hat,v,rot))
            if e:
                A=Image.open(L+'hat_%s.png'%cl); x,y,w,h,ox,oy=e[:6]
                im.alpha_composite(A.crop((x,y,x+w,y+h)),(int(round(bx+scx+ox)),int(round(by+scy+oy))))
    return im
if __name__=='__main__':
    g,sheet=sys.argv[1],sys.argv[2]; combos=[x.split(':') for x in sys.argv[3].split(',')]
    ims=[compose(g,sheet,c[0],c[1] if len(c)>1 and c[1] else None) for c in combos]
    W=sum(i.width for i in ims); B=Image.new('RGBA',(W,ims[0].height),(60,90,60,255)); x=0
    for i in ims: B.alpha_composite(i,(x,0)); x+=i.width
    sc=int(sys.argv[5]) if len(sys.argv)>5 else 3
    B.resize((B.width*sc,B.height*sc),Image.NEAREST).save(sys.argv[4])
