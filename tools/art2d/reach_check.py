# Перевірка: з точки появи в кімнаті можна дійти до кожного предмета взаємодії (BFS по сітці 4 px).
import json, numpy as np, cv2, sys
D=json.load(open('/home/claude/game/data/world2d/interiors.json'))['interiors']
bad=0
for e in D:
    if e['floor']!=0: continue
    W,H=e['size']; g=4; gw,gh=W//g+1,H//g+1
    m=np.zeros((gh,gw),np.uint8)
    poly=np.array([[x/g,y/g] for x,y in e['walk']],np.int32); cv2.fillPoly(m,[poly],1)
    for c in e['colliders']+[p['col'] for p in e.get('props',[]) if 'col' in p]:
        x,y,w,h=c; m[max(0,int(y-7)//g):int(y+h+2)//g+1, max(0,int(x-6)//g):int(x+w+6)//g+1]=0
    for p in e.get('props',[]):
        if 'colpoly' in p:
            pg=np.array([[q[0]/g,q[1]/g] for q in p['colpoly']],np.int32); cv2.fillPoly(m,[pg],0)
    m=cv2.erode(m,np.ones((2,2),np.uint8))
    sx,sy=e['spawn']; seen=np.zeros_like(m); st=[(sy//g,sx//g)]
    if not m[st[0]]: print('spawn blocked',e['role']); 
    seen[st[0]]=1
    while st:
        y,x=st.pop()
        for dy,dx in ((1,0),(-1,0),(0,1),(0,-1)):
            ny,nx=y+dy,x+dx
            if 0<=ny<gh and 0<=nx<gw and m[ny,nx] and not seen[ny,nx]: seen[ny,nx]=1; st.append((ny,nx))
    for p in e.get('props',[]):
        if p.get('act')=='rug': continue
        x,y=p['pos']
        if p.get('layer')=='wall':
            sn=p['sprite']; y=y+72; x=x+(60 if sn.endswith('_wl') else -60 if sn.endswith('_wr') else 0)
            if not (sn.endswith('_wl') or sn.endswith('_wr')):
                y=(e['gallery'][0][1]+14) if p.get('floor')==1 else e['back_y']+16
        else: y=y+12
        ok=False
        for yy in range(int(y-30),int(y+31),g):
            for xx in range(int(x-30),int(x+31),g):
                if (xx-x)**2+(yy-y)**2<=30*30 and 0<=yy//g<gh and 0<=xx//g<gw and seen[yy//g,xx//g]: ok=True;break
            if ok: break
        if not ok: print('UNREACHABLE',e['role'],e['house'],p['sprite'],p['pos']); bad+=1
print('unreachable',bad)
