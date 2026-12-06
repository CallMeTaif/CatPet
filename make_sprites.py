import math, sys, os
from PIL import Image

W, H = 40, 30

CATS = {
 "snow": dict(  # white long-hair with grey tabby patches, green eyes
    base=(246,244,240), shade=(222,218,212), patch=(150,150,155), stripe=(80,80,88),
    orange=(214,160,110), eye=(120,170,90), nose=(232,150,160), outline=(60,58,62),
    ear_in=(238,170,175), mask=None, points=None, flat=False),
 "mocha": dict(  # Himalayan / Persian: cream-grey body, dark points, flat face
    base=(196,188,178), shade=(160,150,140), patch=(138,128,120), stripe=None,
    orange=None, eye=(200,150,70), nose=(110,84,80), outline=(50,44,42),
    ear_in=(150,120,115), mask=(120,104,96), points=(104,92,86), flat=True),
}

def ellipse(px, cx, cy, rx, ry, tag):
    for y in range(H):
        for x in range(W):
            if ((x+.5-cx)/rx)**2 + ((y+.5-cy)/ry)**2 <= 1:
                px[(x,y)] = tag

def rect(px, x0, y0, x1, y1, tag):
    for y in range(max(0,int(y0)), min(H,int(y1))):
        for x in range(max(0,int(x0)), min(W,int(x1))):
            px[(x,y)] = tag

def tri(px, a, b, c, tag):
    def s(p,q,r): return (p[0]-r[0])*(q[1]-r[1])-(q[0]-r[0])*(p[1]-r[1])
    for y in range(H):
        for x in range(W):
            p=(x+.5,y+.5); d1,d2,d3=s(p,a,b),s(p,b,c),s(p,c,a)
            if not ((d1<0 or d2<0 or d3<0) and (d1>0 or d2>0 or d3>0)):
                px[(x,y)] = tag

def tail(px, pts, r, tag):
    for i in range(len(pts)-1):
        (x0,y0),(x1,y1)=pts[i],pts[i+1]
        for t in range(9):
            u=t/8; ellipse(px, x0+(x1-x0)*u, y0+(y1-y0)*u, r, r, tag)

def render(cat, P):
    """P: pose dict. returns RGBA image W x H, cat faces right."""
    c = CATS[cat]
    px = {}
    # tail (behind)
    tail(px, P["tail"], 2.1, "tail")
    # legs (far side first, darker)
    for i,(lx,ly,lh) in enumerate(P["legs"]):
        rect(px, lx, ly, lx+3, ly+lh, "legfar" if i%2 else "leg")
    # body
    if P.get("body"):
        cx,cy,rx,ry = P["body"]; ellipse(px, cx,cy,rx,ry,"body")
    # head
    hx,hy = P["head"]; hr = 6.2
    ellipse(px, hx, hy, hr, hr*0.9, "head")
    # ears
    eh = 6.5 if c["flat"] else 8.5
    tri(px, (hx-5.5,hy-2), (hx-4.5,hy-eh), (hx-1,hy-4.5), "ear")
    tri(px, (hx+1,hy-4.5), (hx+4.5,hy-eh), (hx+5.5,hy-2), "ear")
    img = Image.new("RGBA",(W,H),(0,0,0,0))
    def col(x,y,tag):
        base=c["base"]
        if tag in ("leg","legfar","tail") and c["points"]: base=c["points"]
        if tag=="ear":
            # inner ear
            if c["points"]: base=c["points"]
            if abs(x+.5-(hx-3.4))<1 and y>hy-6.5 or abs(x+.5-(hx+3.4))<1 and y>hy-6.5: return c["ear_in"]
            if not c["points"] and c["patch"]: base=c["patch"]
            return base
        if tag=="head":
            dx,dy=x+.5-hx,y+.5-hy
            if c["mask"] and dx*dx/16+(dy-1)**2/12<1: return c["mask"]
            if cat=="snow":
                if dy<-1.5 and dx>-4.5:
                    # tabby cap with stripes
                    if int(dx+20)%2==0 and dy<-2.5: return c["stripe"]
                    if dx>2.5 and dy<-3.5: return c["orange"]
                    return c["patch"]
            if c["mask"] is None and dy>2.5: return c["shade"]
            return base
        if tag=="body":
            cx,cy,rx,ry=P["body"]; dx,dy=(x+.5-cx)/rx,(y+.5-cy)/ry
            if cat=="snow":
                if dy<-0.15 and -0.75<dx<0.55:
                    if int(x)%3==0 and dy<-0.4: return c["stripe"]
                    return c["patch"]
            else:
                if dy<-0.3: return c["shade"]
                if ((x*73856093)^(y*19349663))%7==0: return c["patch"]
            if dy>0.55: return c["shade"]
            return base
        if tag=="legfar": return tuple(int(v*0.85) for v in base)
        if tag=="tail":
            if cat=="snow": return c["patch"] if (x+y)%3 else c["stripe"]
            return base
        if tag=="leg" and cat=="snow" and P.get("paw"): return base
        return base
    for (x,y),tag in px.items():
        img.putpixel((x,y), col(x,y,tag)+(255,))
    # face details
    ex = 1 if P.get("facing_front") else 2
    blink = P.get("blink")
    for sx in (-2.6, 2.0):
        exx=int(hx+sx); eyy=int(hy-0.2)
        if blink:
            img.putpixel((exx,eyy+1), c["outline"]+(255,)); img.putpixel((exx+1,eyy+1), c["outline"]+(255,))
        else:
            img.putpixel((exx,eyy), c["eye"]+(255,)); img.putpixel((exx+1,eyy), (30,30,30,255))
            img.putpixel((exx,eyy+1), (30,30,30,255)); img.putpixel((exx+1,eyy+1), c["eye"]+(255,))
    nx,ny=int(hx),int(hy+2)
    img.putpixel((nx,ny), c["nose"]+(255,))
    if not c["flat"]:
        img.putpixel((nx-1,ny+1), c["outline"]+(255,)); img.putpixel((nx+1,ny+1), c["outline"]+(255,))
    # fluffy fringe: long-haired cats get tufts around body, head and tail
    a0 = img.load(); add = []
    for y in range(H-1):
        for x in range(W):
            if a0[x,y][3]: continue
            for dx,dy in ((1,0),(-1,0),(0,-1),(0,1)):
                X,Y=x+dx,y+dy
                if 0<=X<W and 0<=Y<H and a0[X,Y][3] and px.get((X,Y)) in ("body","tail","head") \
                   and ((x*92821)^(y*68917))%3==0 and y < G-1:
                    add.append((x,y,a0[X,Y])); break
    for x,y,v in add: a0[x,y]=v
    # outline
    out = img.copy(); a = img.load(); o = out.load()
    for y in range(H):
        for x in range(W):
            if a[x,y][3]==0:
                for dx,dy in ((1,0),(-1,0),(0,1),(0,-1)):
                    X,Y=x+dx,y+dy
                    if 0<=X<W and 0<=Y<H and a[X,Y][3]:
                        o[x,y]=c["outline"]+(255,); break
    # Zzz for sleeping
    if P.get("z"):
        zx,zy=P["z"]
        Z=[(0,0),(1,0),(2,0),(1,1),(0,2),(1,2),(2,2)]
        for dx,dy in Z: o[zx+dx,zy+dy]=(255,255,255,255)
        for dx,dy in Z:
            if zx+4+dx<W: o[zx+4+dx-1,zy-3+dy+0]=(230,230,255,255)
    return out

G = 27  # ground line (feet bottom)
def legs_stand(bx, phase=0, amp=0):
    s=[math.sin(phase), math.sin(phase+math.pi), math.sin(phase+math.pi), math.sin(phase)]
    xs=[bx-8, bx-6, bx+5, bx+7]
    return [(xs[i]+s[i]*amp, G-6+(1 if abs(s[i])>0.7 and amp else 0)*0, 6) for i in range(4)]

def pose_walk(f, n=4, amp=1.5):
    ph=2*math.pi*f/n; bob=0 if f%2==0 else -0.5
    return dict(body=(19,G-8+bob,11,5.5), head=(29,G-13+bob), legs=legs_stand(19,ph,amp),
                tail=[(9,G-9),(5,G-12),(4,G-17+math.sin(ph))])
def pose_run(f):
    ext=[(-2,2),(2,-2),(0,0),(-1,1)][f%4]
    by=G-10+(0 if f%2 else -1)
    L=[(11+ext[0]*2-2,by+2,5),(13+ext[0],by+2,5),(25+ext[1]*2,by+2,5),(27+ext[1],by+2,5)]
    return dict(body=(19,by,12,4.8), head=(31,by-4), legs=L, tail=[(8,by-1),(4,by-2),(1,by-4)])
def pose_idle(f):
    p=pose_walk(0,amp=0); p["blink"]=(f==1)
    p["tail"]=[(9,G-9),(5,G-12),(4+f*0.5,G-17)]; return p
def pose_sit(f):
    return dict(body=(18,G-8,7,8), head=(21,G-17), legs=[(17,G-6,6),(15,G-6,6),(21,G-8,8),(19,G-8,8)],
                tail=[(12,G-1),(18,G),(26+f,G-1)], blink=(f==1))
def pose_sleep(f):
    return dict(body=(18,G-4.5+f*0.3,11,4.8), head=(27,G-6), legs=[],
                tail=[(9,G-2),(14,G),(22,G)], blink=True, z=(33,5-f))
def pose_jump(f):
    if f==0:   # crouch
        return dict(body=(18,G-6,11,4.5), head=(29,G-9), legs=[(10,G-4,4),(12,G-4,4),(23,G-4,4),(25,G-4,4)],
                    tail=[(8,G-7),(4,G-9),(2,G-13)])
    return dict(body=(19,G-12,12,4.5), head=(30,G-16), legs=[(7,G-11,5),(9,G-10,5),(28,G-12,5),(30,G-11,5)],
                tail=[(8,G-12),(4,G-13),(1,G-15)])
def pose_stretch(f):
    if f==0:
        return dict(body=(18,G-9,12,4.5), head=(31,G-7), legs=[(8,G-10,10),(10,G-10,10),(29,G-3,3),(31,G-3,3)],
                    tail=[(7,G-12),(4,G-17),(6,G-22)])
    return pose_walk(0,amp=0)
def pose_play(f):
    p=pose_sit(0); p["blink"]=False
    up=[(23,G-14,5),(20,G-8,8)] if f==0 else [(24,G-16,5),(20,G-8,8)]
    p["legs"]=[(17,G-6,6),(15,G-6,6)]+up
    p["tail"]=[(12,G-1),(18,G),(26-f*2,G-2)]
    return p

ANIMS = [("idle",pose_idle,2),("walk",pose_walk,4),("run",pose_run,4),("sit",pose_sit,2),
         ("sleep",pose_sleep,2),("jump",pose_jump,2),("stretch",pose_stretch,2),("play",pose_play,2)]

if __name__=="__main__":
    outdir=sys.argv[1]; os.makedirs(outdir,exist_ok=True)
    for cat in CATS:
        rows=len(ANIMS); cols=4
        sheet=Image.new("RGBA",(W*cols,H*rows),(0,0,0,0))
        for r,(name,fn,n) in enumerate(ANIMS):
            for f in range(n):
                fr=render(cat, fn(f)); sheet.paste(fr,(f*W,r*H))
                fr.save(f"{outdir}/{cat}_{name}_{f}.png")
        sheet.resize((sheet.width*4,sheet.height*4),Image.NEAREST).save(f"{cat}_sheet.png")
