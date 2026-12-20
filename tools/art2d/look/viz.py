import sys, json; sys.path.insert(0,'.'); from heads import *
from PIL import ImageDraw
def viz(g,k,out,hb=None):
    H=json.load(open('heads_%s.json'%g))[k]; a=load(H['png'])
    B=Image.new('RGBA',(a.shape[1],a.shape[0]),(60,90,60,255)); B.alpha_composite(Image.fromarray(a))
    B=B.resize((a.shape[1]*3,a.shape[0]*3),Image.NEAREST); d=ImageDraw.Draw(B)
    x0,y0,x1,y1=HB[g]; tw,th=x1-x0,y1-y0
    for i,h in enumerate(H['heads']):
        r,c=divmod(i,H['hf']); cx,cy,s,rot=h[1:]
        w,hh=(tw*s,th*s) if rot==0 else (th*s,tw*s)
        X=c*H['fw']+cx; Y=r*H['fh']+cy
        d.rectangle([3*(X-w/2),3*(Y-hh/2),3*(X+w/2),3*(Y+hh/2)],outline=(255,255,0,255))
    B.save(out)
if __name__=='__main__': viz(sys.argv[1],sys.argv[2],sys.argv[3])
