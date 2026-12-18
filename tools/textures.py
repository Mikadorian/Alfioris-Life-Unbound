import numpy as np, os
from PIL import Image
OUT="/home/claude/game/assets/textures"; os.makedirs(OUT,exist_ok=True)
rng=np.random.default_rng(7)
S=64
def noise(scale, seed):
    r=np.random.default_rng(seed); n=S//scale
    g=r.random((n,n)); g=np.kron(g,np.ones((scale,scale)))
    return g
def tile_noise(seed, octaves=((8,.5),(4,.3),(2,.2))):
    t=np.zeros((S,S))
    for i,(sc,w) in enumerate(octaves): t+=noise(sc,seed+i)*w
    return t
def pal(t, cols):
    cols=np.array(cols,float); idx=np.clip((t*len(cols)).astype(int),0,len(cols)-1); return cols[idx]
def save(a,name): Image.fromarray(np.clip(a,0,255).astype(np.uint8)).save(f"{OUT}/{name}.png")
# grass (neutral bright, tinted per season in engine)
t=tile_noise(1); t=(t-t.min())/(t.max()-t.min())
g=pal(t,[(150,150,150),(175,175,175),(200,200,200),(220,220,220),(240,240,240)])
for _ in range(140):
    x,y=rng.integers(0,S,2); g[y,x]=(255,255,255); g[(y+1)%S,x]=(235,235,235)
save(g,"grass")
# dirt road
t=tile_noise(11); t=(t-t.min())/(t.max()-t.min())
d=pal(t,[(120,90,60),(140,106,72),(156,120,82),(170,134,92)])
for _ in range(60):
    x,y=rng.integers(0,S,2); d[y,x]=(95,72,50)
save(d,"dirt")
# cobblestone
c=np.zeros((S,S,3))+ (70,62,54)
cells=[]
for row in range(8):
    y0=row*8; off=(row%2)*5
    x=-off
    while x<S:
        w=rng.integers(7,12); shade=rng.integers(120,175)
        tint=np.array([shade,shade*0.93,shade*0.84])
        for yy in range(y0+1,y0+7):
            for xx in range(x+1,x+w-1):
                c[yy%S,xx%S]=tint*(0.92+0.16*((yy-y0)<3))
        x+=w
save(c,"cobble")
# plaster wall
t=tile_noise(21,((8,.4),(2,.6))); t=(t-t.min())/(t.max()-t.min())
p=pal(t,[(214,196,166),(222,206,178),(230,215,188),(236,222,196)])
save(p,"plaster")
# wood planks
w=np.zeros((S,S,3))
for i in range(4):
    base=np.array([112,78,48])*(0.9+0.2*rng.random())
    for y in range(i*16,i*16+16):
        for x in range(S):
            v=0.85+0.15*np.sin(x*0.35+y*0.1+i)+0.08*rng.random()
            w[y,x]=base*v
    w[i*16]=(60,40,26)
save(w,"planks")
# timber beam (dark)
w2=w*0.55; save(w2,"timber")
# stone wall
st=np.zeros((S,S,3))+(60,58,56)
for row in range(5):
    y0=row*13; x=-(row%2)*9
    while x<S:
        wd=rng.integers(12,20); sh=rng.integers(110,160)
        for yy in range(y0+1,min(S,y0+12)):
            for xx in range(x+1,x+wd-1):
                n=rng.random()*12
                st[yy,xx%S]=(sh+n,sh*0.97+n,sh*0.92+n)
        x+=wd
save(st,"stonewall")
# roof slate shingles (dark)
r=np.zeros((S,S,3))
for row in range(8):
    y0=row*8; off=(row%2)*4
    for x in range(S):
        k=((x+off)//8)
        sh=55+((k*37+row*11)%20)
        for yy in range(y0,y0+8):
            v=sh*(1.15-0.35*((yy-y0)/8))
            r[yy,x]=(v*0.95,v,v*1.1)
        if (x+off)%8==0: r[y0:y0+8,x]*=0.6
    r[y0+7]*=0.55
save(r,"roof_slate")
# terracotta roof
r2=np.zeros((S,S,3))
for row in range(8):
    y0=row*8
    for x in range(S):
        ph=((x+(row%2)*4)%8)/8
        v=0.75+0.35*np.sin(ph*np.pi)
        for yy in range(y0,y0+8):
            r2[yy,x]=np.array([176,86,54])*v*(1.1-0.3*((yy-y0)/8))
save(r2,"roof_tile")
# thatch
t=np.zeros((S,S,3))
for x in range(S):
    for y in range(S):
        v=0.75+0.25*np.sin(x*1.7+np.sin(y*0.3)*2)+0.1*rng.random()
        t[y,x]=np.array([186,150,82])*v
    t[(np.arange(0,S,10)),:]*=0.8
save(t,"thatch")
# water
t=tile_noise(31,((16,.5),(8,.3),(4,.2))); t=(t-t.min())/(t.max()-t.min())
wa=pal(t,[(46,92,120),(54,106,136),(64,122,150),(78,140,164)])
for _ in range(40):
    x,y=rng.integers(0,S-4,2); wa[y,x:x+4]=(150,190,205)
save(wa,"water")
# field soil furrows
f=np.zeros((S,S,3))
for y in range(S):
    v=0.75+0.25*np.cos(y/S*2*np.pi*8)
    for x in range(S): f[y,x]=np.array([110,78,50])*(v+0.08*rng.random())
save(f,"soil")
# foliage (neutral, tinted)
t=tile_noise(41,((8,.35),(4,.35),(2,.3))); t=(t-t.min())/(t.max()-t.min())
fo=pal(t,[(120,120,120),(160,160,160),(195,195,195),(230,230,230),(255,255,255)])
save(fo,"foliage")
# bark
b=np.zeros((S,S,3))
for x in range(S):
    v=0.7+0.3*np.sin(x*0.9)+0.1*rng.random()
    b[:,x]=np.array([88,62,42])*v
save(b,"bark")
# snow
t=tile_noise(51); t=(t-t.min())/(t.max()-t.min())
sn=pal(t,[(206,218,232),(220,230,242),(232,240,250),(244,248,255)])
save(sn,"snow")
# leaves ground scatter (alpha decal)
lv=np.zeros((S,S,4))
for _ in range(90):
    x,y=rng.integers(1,S-2,2); col=[(214,120,40),(190,80,30),(230,170,60),(160,60,30)][rng.integers(0,4)]
    lv[y,x]=(*col,255); lv[y,x+1]=(*col,255); lv[y+1,x]=(col[0]*.8,col[1]*.8,col[2]*.8,255)
Image.fromarray(lv.astype(np.uint8),"RGBA").save(f"{OUT}/leaves_decal.png")
# window (glowing)
wi=np.zeros((16,16,3))+(50,34,22)
wi[2:14,2:14]=(255,196,110); wi[2:14,7:9]=(60,40,25); wi[7:9,2:14]=(60,40,25)
Image.fromarray(wi.astype(np.uint8)).resize((64,64),Image.NEAREST).save(f"{OUT}/window.png")
# door
dr=np.zeros((32,32,3))
for x in range(32): dr[:,x]=np.array([96,64,38])*(0.85+0.15*((x//6)%2))
dr[:,::6]*=0.6; dr[14:17,24:27]=(200,170,90)
Image.fromarray(dr.astype(np.uint8)).resize((64,64),Image.NEAREST).save(f"{OUT}/door.png")
print(sorted(os.listdir(OUT)))
