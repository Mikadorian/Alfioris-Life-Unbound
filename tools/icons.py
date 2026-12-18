import cv2, numpy as np, sys, os, json
from PIL import Image, ImageDraw
atlas = cv2.imread(sys.argv[1], cv2.IMREAD_COLOR)
out = sys.argv[2]; os.makedirs(out, exist_ok=True)
# name: (x0,y0,x1,y1)
B = {
 "bread":(5,580,78,645), "meat":(80,580,155,645), "cheese":(158,578,230,645), "apple":(242,575,305,645),
 "fish":(308,585,385,642), "steak":(385,585,465,642), "soup":(470,585,545,642), "bread2":(545,585,610,642),
 "sack":(612,572,668,642), "flour":(668,575,745,645),
 "potion_red":(748,575,805,645), "potion_blue":(814,575,862,645), "potion_green":(880,575,930,645),
 "potion_purple":(946,575,1003,645), "potion_orange":(1012,575,1075,645),
 "wood":(5,510,65,570), "stone":(66,510,126,570), "ore_dark":(127,510,185,570), "ore_gold":(185,510,240,570),
 "ingot":(240,510,300,570), "coal":(300,510,358,570),
 "crystal_blue":(365,500,428,572), "crystal_purple":(430,500,492,572), "crystal_green":(495,500,552,572),
 "berries":(552,505,615,568), "herb":(615,500,680,570), "lavender":(682,495,742,572), "leaf_herb":(742,500,802,570),
 "berries2":(804,510,865,570), "wheat":(866,500,925,572), "leather":(925,505,995,572),
 "sword":(4,380,72,492), "axe":(140,385,200,495), "bow":(300,385,380,495), "staff":(380,385,425,495),
 "scroll":(800,650,862,715), "map":(865,650,930,715), "gear":(252,650,305,715), "chest":(385,650,455,715),
 "coin_pouch":(458,648,530,718), "trophy":(530,650,595,715), "hourglass":(1080,650,1140,720),
 "q_exclaim":(5,650,70,715), "q_question":(72,650,135,715), "q_star":(135,650,200,715), "q_heart":(198,650,262,715),
 "sun":(612,915,670,975), "moon":(675,915,735,975), "leaf_green":(740,915,800,975), "leaf_autumn":(818,915,870,975),
 "snowflake":(915,915,985,975), "flower":(612,965,668,1020),
 "compass":(470,900,590,1024),
 "portrait_m":(8,790,135,905), "portrait_f":(140,790,265,905), "portrait_dwarf":(268,790,370,905), "portrait_elf":(370,790,475,905),
 "panel_parchment":(700,790,865,895), "panel_dark":(870,790,1025,895), "panel_dark2":(1028,790,1180,895),
 "frame_ring":(595,790,700,900), "frame_portrait":(1420,780,1536,905),
 "badge_lv":(232,915,318,1000),
}
FULL = {"portrait_m","portrait_f","portrait_dwarf","portrait_elf","panel_parchment","panel_dark","panel_dark2"}
meta = {}
for name,(x0,y0,x1,y1) in B.items():
    crop = atlas[y0:y1, x0:x1].copy()
    h,w = crop.shape[:2]
    if name in FULL:
        # trim with flood fill too but keep inner
        pass
    mask = np.zeros((h+2,w+2), np.uint8)
    flags = 4 | (255<<8) | cv2.FLOODFILL_MASK_ONLY
    for x in range(w):
        for y in (0,h-1):
            if mask[y+1,x+1]==0: cv2.floodFill(crop, mask, (x,y), 0, (7,7,7), (7,7,7), flags)
    for y in range(h):
        for x in (0,w-1):
            if mask[y+1,x+1]==0: cv2.floodFill(crop, mask, (x,y), 0, (7,7,7), (7,7,7), flags)
    bg = mask[1:-1,1:-1] > 0
    alpha = np.where(bg, 0, 255).astype(np.uint8)
    # clean: keep largest components, erode-dilate
    k = np.ones((3,3),np.uint8)
    alpha = cv2.morphologyEx(alpha, cv2.MORPH_OPEN, k)
    n, lab, stats, _ = cv2.connectedComponentsWithStats(alpha)
    if n > 1:
        keep = np.zeros_like(alpha)
        big = stats[1:,cv2.CC_STAT_AREA].max()
        for i in range(1,n):
            if stats[i,cv2.CC_STAT_AREA] >= big*0.25: keep[lab==i]=255
        alpha = keep
    alpha = cv2.GaussianBlur(alpha,(3,3),0)
    rgba = cv2.cvtColor(crop, cv2.COLOR_BGR2BGRA); rgba[:,:,3]=alpha
    ys,xs = np.where(alpha>20)
    if len(xs): rgba = rgba[ys.min():ys.max()+1, xs.min():xs.max()+1]
    im = Image.fromarray(cv2.cvtColor(rgba, cv2.COLOR_BGRA2RGBA))
    if name.startswith(("panel","portrait","frame","compass","badge")):
        im.save(f"{out}/{name}.png"); meta[name]=im.size; continue
    # square 64 icon
    s = max(im.size); canvas = Image.new("RGBA",(s,s),(0,0,0,0)); canvas.paste(im,((s-im.size[0])//2,(s-im.size[1])//2))
    canvas = canvas.resize((64,64), Image.LANCZOS)
    canvas.save(f"{out}/{name}.png"); meta[name]=(64,64)
# contact sheet
names = list(B); cols=10; cell=110
sheet = Image.new("RGBA",(cols*cell, ((len(names)+cols-1)//cols)*cell),(40,40,40,255))
d = ImageDraw.Draw(sheet)
for i,n in enumerate(names):
    im = Image.open(f"{out}/{n}.png"); im.thumbnail((90,80))
    x,y = (i%cols)*cell, (i//cols)*cell
    sheet.alpha_composite(im,(x+5,y+5)); d.text((x+3,y+92),n[:16],fill=(255,255,255,255))
sheet.save(sys.argv[3])
print(len(names))
