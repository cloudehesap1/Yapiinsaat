import math, random
from PIL import Image, ImageDraw, ImageFilter, ImageChops

SS = 1024          # süper örnekleme
OUT = 256
random.seed(7)

# --- palet
BR_DRY = [(232,196,146),(200,158,108),(168,126,84)]
BR_WET = [(118,84,60),(92,64,45),(72,50,35)]
WOOD   = [(168,120,72),(132,92,54),(104,70,40)]
WOOD_D = [(122,84,50),(96,64,38),(76,50,30)]
MUD    = [(104,72,48),(84,58,38),(66,45,30)]
STRAW  = [(226,196,126),(196,166,98),(170,140,80)]
METAL  = [(176,178,180),(130,132,136),(100,102,106)]
BELT   = [(70,62,56),(52,46,42),(40,35,32)]
GOLD   = (244,204,118)
GOLD_D = (190,140,64)
LINE   = (52,34,22)

class Canvas:
    def __init__(s, scale=150.0, cx=512, cy=560):
        s.img = Image.new('RGBA', (SS, SS), (0,0,0,0))
        s.d = ImageDraw.Draw(s.img)
        s.s = scale; s.cx = cx; s.cy = cy
        s.items = []   # (key, fn)
    def P(s, x, y, z):
        return (s.cx + (x - y) * s.s * 0.866, s.cy + (x + y) * s.s * 0.5 - z * s.s)
    def poly(s, pts, fill, outline=LINE, w=5):
        s.d.polygon(pts, fill=fill)
        if outline:
            s.d.line(pts + [pts[0]], fill=outline, width=w, joint='curve')
    def box(s, x, y, z, w, d, h, col, key=None, outline=LINE, ow=5):
        top, left, right = col
        P = s.P
        def fn():
            # sağ yüz (x+w)
            s.poly([P(x+w,y,z),P(x+w,y+d,z),P(x+w,y+d,z+h),P(x+w,y,z+h)], right, outline, ow)
            # sol yüz (y+d)
            s.poly([P(x,y+d,z),P(x+w,y+d,z),P(x+w,y+d,z+h),P(x,y+d,z+h)], left, outline, ow)
            # üst
            s.poly([P(x,y,z+h),P(x+w,y,z+h),P(x+w,y+d,z+h),P(x,y+d,z+h)], top, outline, ow)
        k = key if key is not None else (x + w*0.5) + (y + d*0.5) + z*0.9
        s.items.append((k, fn))
    def brick(s, x, y, z, along_x=True, col=BR_DRY, key=None, L=1.0, W=0.5, H=0.36):
        if along_x: s.box(x, y, z, L, W, H, col, key)
        else: s.box(x, y, z, W, L, H, col, key)
    def flush(s):
        for k, fn in sorted(s.items, key=lambda t: t[0]):
            fn()
        s.items = []
    def shadow(s, x, y, w, d, alpha=110, blur=24):
        sh = Image.new('RGBA', (SS, SS), (0,0,0,0))
        sd = ImageDraw.Draw(sh)
        P = s.P
        sd.polygon([P(x,y,0),P(x+w,y,0),P(x+w,y+d,0),P(x,y+d,0)], fill=(20,12,6,alpha))
        sh = sh.filter(ImageFilter.GaussianBlur(blur))
        s.img = Image.alpha_composite(s.img, sh)
        s.d = ImageDraw.Draw(s.img)
    def ellipse_shadow(s, cx, cy, rx, ry, alpha=110, blur=24):
        sh = Image.new('RGBA', (SS, SS), (0,0,0,0))
        ImageDraw.Draw(sh).ellipse([cx-rx, cy-ry, cx+rx, cy+ry], fill=(20,12,6,alpha))
        sh = sh.filter(ImageFilter.GaussianBlur(blur))
        s.img = Image.alpha_composite(s.img, sh)
        s.d = ImageDraw.Draw(s.img)

def speed_lines(d, pts, color=GOLD, w=14):
    for (x0,y0,x1,y1) in pts:
        d.line([(x0,y0),(x1,y1)], fill=color, width=w)
        d.ellipse([x0-w/2,y0-w/2,x0+w/2,y0+w/2], fill=color)
        d.ellipse([x1-w/2,y1-w/2,x1+w/2,y1+w/2], fill=color)

def arc_arrow(d, box, start, end, color=GOLD, w=16, head=True):
    d.arc(box, start, end, fill=color, width=w)
    if head:
        cx=(box[0]+box[2])/2; cy=(box[1]+box[3])/2; rx=(box[2]-box[0])/2; ry=(box[3]-box[1])/2
        a=math.radians(end); px=cx+rx*math.cos(a); py=cy+ry*math.sin(a)
        ta=a+math.pi/2
        tx,ty=math.cos(ta),math.sin(ta)
        nx,ny=math.cos(a),math.sin(a)
        L=46
        d.polygon([(px+tx*L*0.9,py+ty*L*0.9),(px+nx*L*0.5,py+ny*L*0.5),(px-nx*L*0.5,py-ny*L*0.5)], fill=color)

def star(d, cx, cy, r, color=GOLD, n=4):
    pts=[]
    for i in range(n*2):
        a=math.pi*i/n - math.pi/2
        rr = r if i%2==0 else r*0.36
        pts.append((cx+math.cos(a)*rr, cy+math.sin(a)*rr))
    d.polygon(pts, fill=color)

def up_arrow(d, cx, top, h, w, color=GOLD):
    d.polygon([(cx, top),(cx+w, top+w*1.05),(cx+w*0.42, top+w*1.05),(cx+w*0.42, top+h),(cx-w*0.42, top+h),(cx-w*0.42, top+w*1.05),(cx-w, top+w*1.05)], fill=color, outline=LINE, width=6)

# ------------------------------------------------------------------ medalyon
def medallion(content: Image.Image, accent=(120,86,56)) -> Image.Image:
    base = Image.new('RGBA', (SS, SS), (0,0,0,0))
    # radyal degrade arka plan
    grad = Image.new('RGBA', (SS, SS))
    gp = grad.load()
    for yy in range(0, SS, 2):
        for xx in range(0, SS, 2):
            dx=(xx-SS*0.5)/(SS*0.5); dy=(yy-SS*0.42)/(SS*0.5)
            r=min(1.0, math.sqrt(dx*dx+dy*dy))
            c0=(98,72,50); c1=(38,26,18)
            t=r**1.3
            col=tuple(int(c0[i]*(1-t)+c1[i]*t) for i in range(3))+(255,)
            gp[xx,yy]=col; gp[xx+1,yy]=col; gp[xx,yy+1]=col; gp[xx+1,yy+1]=col
    # doku gürültüsü
    noise = Image.effect_noise((SS, SS), 22).convert('L')
    noise = noise.filter(ImageFilter.GaussianBlur(1.2))
    nrgb = Image.merge('RGBA', (noise, noise, noise, Image.new('L', (SS,SS), 26)))
    grad = Image.alpha_composite(grad, nrgb)
    mask = Image.new('L', (SS, SS), 0)
    md = ImageDraw.Draw(mask)
    m = 40
    md.ellipse([m, m, SS-m, SS-m], fill=255)
    base.paste(grad, (0,0), mask)
    # iç halka ışığı
    glow = Image.new('RGBA', (SS, SS), (0,0,0,0))
    ImageDraw.Draw(glow).ellipse([m+30, m+20, SS-m-30, SS*0.62], fill=(255,226,170,40))
    glow = glow.filter(ImageFilter.GaussianBlur(60))
    gm = Image.new('L', (SS,SS), 0); ImageDraw.Draw(gm).ellipse([m,m,SS-m,SS-m], fill=255)
    base.paste(Image.alpha_composite(base, glow), (0,0), gm)
    # içerik (medalyona kırpılmış)
    cm = Image.new('L', (SS, SS), 0)
    ImageDraw.Draw(cm).ellipse([m+14, m+14, SS-m-14, SS-m-14], fill=255)
    cm2 = ImageChops.multiply(cm, content.split()[3])
    base.paste(content, (0,0), cm2)
    # çift altın halka
    rd = ImageDraw.Draw(base)
    rd.ellipse([m, m, SS-m, SS-m], outline=(70,48,28), width=30)
    rd.ellipse([m+6, m+6, SS-m-6, SS-m-6], outline=GOLD_D, width=14)
    rd.ellipse([m+22, m+22, SS-m-22, SS-m-22], outline=(232,190,110), width=5)
    # dış gölge
    out = Image.new('RGBA', (SS, SS), (0,0,0,0))
    sh = Image.new('RGBA', (SS, SS), (0,0,0,0))
    ImageDraw.Draw(sh).ellipse([m+6, m+18, SS-m+6, SS-m+18], fill=(0,0,0,120))
    sh = sh.filter(ImageFilter.GaussianBlur(14))
    out = Image.alpha_composite(out, sh)
    out = Image.alpha_composite(out, base)
    return out

def straw_specks(img, region_poly, n=160, color=(250,228,170,150)):
    d = ImageDraw.Draw(img)
    xs=[p[0] for p in region_poly]; ys=[p[1] for p in region_poly]
    for _ in range(n):
        x=random.uniform(min(xs),max(xs)); y=random.uniform(min(ys),max(ys))
        a=random.uniform(0,math.pi); l=random.uniform(8,20)
        d.line([(x,y),(x+math.cos(a)*l,y+math.sin(a)*l)], fill=color, width=3)

# ------------------------------------------------------------------ sahneler
def mold(c, x, y, cav, fill_col=None, fill_h=0.0, wet=False, frame=True, board=True):
    # tahta
    depth = cav*0.62 + 0.24
    if board:
        c.box(x-0.25, y-0.25, 0, 1.75, depth+0.5, 0.12, WOOD_D, key=-10+x+y)
    zb = 0.12
    if fill_col is not None and fill_h > 0:
        for i in range(cav):
            c.box(x+0.08, y+0.14+i*0.62, zb, 1.04, 0.5, fill_h, fill_col, key=(x+0.6)+(y+0.4+i*0.62)+0.05)
    if frame:
        h=0.42; t=0.1
        c.box(x-0.04, y, zb, 1.28, t, h, WOOD, key=x+0.6+y-0.5)                     # arka
        for i in range(cav+1):
            c.box(x-0.04, y+0.04+i*0.62, zb, 1.28, t, h, WOOD, key=x+0.6+y+i*0.62+0.06)
        c.box(x-0.04, y, zb, t, depth-0.14, h, WOOD, key=x-0.3+y+depth*0.5)          # sol
        c.box(x+1.14, y, zb, t, depth-0.14, h, WOOD, key=x+1.4+y+depth*0.5+0.2)       # sağ
        # tutamaklar
        c.box(x+1.24, y+depth*0.5-0.2, zb+0.26, 0.3, 0.1, 0.1, WOOD_D, key=x+1.9+y+depth*0.5)
        c.box(x-0.34, y+depth*0.5-0.2, zb+0.26, 0.3, 0.1, 0.1, WOOD_D, key=x-0.5+y+depth*0.5)

MUD_G = [(122,86,58),(90,62,42),(70,48,32)]

def gloss(c, x, y, z, w, d, n=3):
    dd = c.d
    for k in range(n):
        px, py = c.P(x + w*(0.25+0.22*k), y + d*(0.35+0.1*k), z)
        dd.ellipse([px-22, py-7, px+22, py+7], fill=(235,205,170,200))

def demolded(c, x, y, cav, brick_col):
    depth = cav*0.62 + 0.24
    c.box(x-0.25, y-0.25, 0, 1.75, depth+0.5, 0.12, WOOD_D, key=-10+x+y)
    for i in range(cav):
        c.brick(x+0.1, y+0.14+i*0.62, 0.12, True, brick_col, key=(x+0.6)+(y+0.4+i*0.62), L=1.0, W=0.5, H=0.4)

def icon_hizli_kaliplama():
    c = Canvas(150, 540, 640)
    c.shadow(-1.2, -1.3, 2.4, 2.6)
    mold(c, -0.9, -1.0, 3, MUD_G, 0.4)
    c.flush()
    for i in range(3):
        gloss(c, -0.82, -0.86+i*0.62, 0.52, 1.04, 0.5, 2)
    d = c.d
    # devrilmiş ahşap tekne
    tray_top = [(200,210),(412,140),(452,220),(240,294)]
    d.polygon([(240,294),(452,220),(462,258),(250,334)], fill=WOOD[2], outline=LINE, width=7)
    d.polygon(tray_top, fill=WOOD[1], outline=LINE, width=7)
    d.polygon([(252,262),(410,208),(432,236),(274,292)], fill=MUD_G[1])
    # akan çamur (kalın, yumuşak akış)
    stream = [(418,236),(446,270),(466,330),(476,396),(478,452)]
    d.line(stream, fill=LINE, width=64, joint='curve')
    d.line(stream, fill=MUD_G[0], width=48, joint='curve')
    d.line([(p[0]-10,p[1]) for p in stream[1:]], fill=(176,136,100), width=10, joint='curve')
    for (x,y,r) in [(478,470,58),(430,470,26),(536,476,30)]:
        d.ellipse([x-r,y-r*0.55,x+r,y+r*0.55], fill=MUD_G[0], outline=LINE, width=5)
    d.ellipse([462,452,500,466], fill=(235,205,170))
    speed_lines(d, [(650,250,810,250),(680,320,870,320),(650,390,800,390)], GOLD, 18)
    star(d, 760, 480, 40)
    return c.img

def icon_usta_elleri():
    c = Canvas(160, 520, 620)
    c.shadow(-0.9, -0.5, 2.0, 1.1)
    c.brick(-0.8, -0.4, 0, True, BR_DRY, L=1.6, W=0.8, H=0.55)
    c.flush()
    d = c.d
    # mala (perdah) — metal bıçak + ahşap sap
    blade = [(330,330),(640,250),(700,330),(420,420)]
    d.polygon(blade, fill=METAL[0], outline=LINE, width=7)
    d.polygon([(420,420),(700,330),(704,352),(426,446)], fill=METAL[2], outline=LINE, width=6)
    d.line([(560,300),(600,200)], fill=LINE, width=16)
    d.line([(560,300),(600,200)], fill=METAL[1], width=8)
    d.polygon([(585,215),(650,90),(690,110),(624,236)], fill=WOOD[0], outline=LINE, width=7)
    d.polygon([(624,236),(690,110),(700,118),(636,244)], fill=WOOD[2], outline=LINE, width=5)
    arc_arrow(d, [150,120,880,700], 200, 280, GOLD, 20)
    star(d, 300, 220, 46); star(d, 790, 460, 34); star(d, 250, 400, 26)
    return c.img

def icon_coklu_kalip():
    c = Canvas(118, 470, 690)
    c.shadow(-1.4, -1.6, 3.4, 3.6)
    demolded(c, -0.9, -1.55, 4, BR_WET)
    c.flush()
    for i in range(4):
        gloss(c, -0.8, -1.41+i*0.62, 0.52, 1.0, 0.5, 2)
    # kalıp çerçevesi tuğlaların tam üstünde, yukarı kaldırılmış
    f = Canvas(118, 470, 690 - 250); f.img = c.img; f.d = c.d
    mold(f, -0.9, -1.55, 4, board=False)
    f.flush()
    c.img = f.img
    d = ImageDraw.Draw(c.img)
    for (x0, y0) in [(300, 470), (560, 400)]:
        d.line([(x0, y0 + 60), (x0, y0 - 20)], fill=GOLD, width=12)
        d.polygon([(x0 - 18, y0 - 8), (x0 + 18, y0 - 8), (x0, y0 - 36)], fill=GOLD)
    x,y=780,210
    d.ellipse([x-80,y-80,x+80,y+80], fill=GOLD, outline=LINE, width=8)
    d.rectangle([x-48,y-12,x+48,y+12], fill=LINE)
    d.rectangle([x-12,y-48,x+12,y+48], fill=LINE)
    return c.img

def icon_hizli_adimlar():
    c = Canvas(150, 520, 560)
    d = c.d
    # kum zemin şeridi
    P=c.P
    sand=[P(-2.4,-0.9,0),P(2.4,-0.9,0),P(2.4,0.9,0),P(-2.4,0.9,0)]
    sh=Image.new('RGBA',(SS,SS),(0,0,0,0)); ImageDraw.Draw(sh).polygon(sand, fill=(204,168,116,255))
    sh=sh.filter(ImageFilter.GaussianBlur(10)); c.img=Image.alpha_composite(c.img, sh); d=ImageDraw.Draw(c.img)
    # ayak izleri (iz sırasıyla)
    def foot(x, y, side, a):
        cx,cy=P(x,y,0)
        ang=math.radians(-28)
        def rot(px,py):
            return (cx+px*math.cos(ang)-py*math.sin(ang), cy+px*math.sin(ang)+py*math.cos(ang))
        col=(92,62,40,int(255*a))
        layer=Image.new('RGBA',(SS,SS),(0,0,0,0)); ld=ImageDraw.Draw(layer)
        sole=[rot(-60*math.cos(t)+0, 28*math.sin(t)) for t in [i*math.pi/20 for i in range(41)]]
        ld.polygon(sole, fill=col)
        for k,(tx,ty,r) in enumerate([(-84,-30,12),(-90,-6,11),(-88,16,10),(-80,34,9)]):
            p=rot(tx,ty); ld.ellipse([p[0]-r,p[1]-r,p[0]+r,p[1]+r], fill=col)
        hp=rot(56,0); ld.ellipse([hp[0]-26,hp[1]-20,hp[0]+26,hp[1]+20], fill=col)
        return layer
    steps=[(-1.8,0.25,0.35),(-1.0,-0.25,0.55),(-0.2,0.25,0.75),(0.6,-0.25,1.0)]
    for (x,y,a) in steps:
        c.img=Image.alpha_composite(c.img, foot(x,y,0,a))
    d=ImageDraw.Draw(c.img)
    # sandalet (son adım)
    speed_lines(d, [(170,300,330,300),(140,370,300,370),(190,440,320,440)], GOLD, 18)
    arc_arrow(d, [500,190,820,560], 250, 320, GOLD, 22)
    return c.img

def icon_guclu_kollar():
    c = Canvas(118, 470, 760)
    c.shadow(-0.8, -0.6, 1.7, 1.3)
    for layer in range(5):
        for j in range(2):
            c.brick(-0.75, -0.55 + j*0.56, layer*0.4, True, BR_DRY, key=layer*10+j, L=1.5, W=0.55, H=0.4)
    c.flush()
    d=c.d
    up_arrow(d, 790, 170, 400, 90)
    star(d, 250, 200, 40)
    return c.img

def icon_usta_tasiyici():
    c = Canvas(128, 500, 600)
    c.shadow(-1.6, -0.9, 3.2, 1.9)
    P=c.P
    # tekerlek (ön, x+ tarafı)
    def wheel():
        cx,cy=P(1.75,0.0,0.42)
        d=c.d
        d.ellipse([cx-56,cy-82,cx+56,cy+82], fill=WOOD_D[1], outline=LINE, width=8)
        d.ellipse([cx-36,cy-58,cx+36,cy+58], fill=WOOD_D[0], outline=LINE, width=5)
        d.ellipse([cx-12,cy-14,cx+12,cy+14], fill=METAL[1], outline=LINE, width=4)
    c.items.append((0.5, wheel))
    # kollar (arka, x- tarafı)
    def handles():
        d=c.d
        for yy in (-0.55, 0.55):
            a=P(-2.3,yy,0.95); b=P(0.6,yy,0.55)
            d.line([a,b], fill=LINE, width=26); d.line([a,b], fill=WOOD_D[0], width=14)
    c.items.append((-5, handles))
    # ayaklar
    c.box(-0.9,-0.55,0,0.12,0.12,0.5,WOOD_D,key=-1.4)
    c.box(-0.9,0.45,0,0.12,0.12,0.5,WOOD_D,key=-0.4)
    # kasa
    c.box(-1.1,-0.65,0.5,2.3,1.3,0.55,WOOD,key=0.2)
    # yük: tuğlalar
    for layer in range(2):
        for i in range(3):
            for j in range(2):
                c.brick(-0.95+i*0.72, -0.55+j*0.56, 1.05+layer*0.34, True, BR_DRY, key=1+layer*10+i+j, L=0.68, W=0.52, H=0.34)
    c.flush()
    speed_lines(c.d, [(120,300,250,300),(90,360,230,360)], GOLD, 16)
    return c.img

def icon_hizli_kurutma():
    c = Canvas(120, 470, 650)
    P=c.P
    c.shadow(-1.6,-1.3,3.2,2.6,90)
    c.box(-1.6,-1.2,0,3.2,2.4,0.06,STRAW,key=-20)
    for i in range(3):
        for j in range(2):
            col = BR_DRY if (i+j)%3!=0 else [(206,166,118),(176,134,90),(146,106,70)]
            c.brick(-1.35+i*1.0, -0.95+j*1.05, 0.06, True, col, L=0.86, W=0.5, H=0.32)
    c.flush()
    straw_specks(c.img, [P(-1.6,-1.2,0.06),P(1.6,-1.2,0.06),P(1.6,1.2,0.06),P(-1.6,1.2,0.06)], 90)
    d=ImageDraw.Draw(c.img)
    # güneş
    sx,sy,r=740,250,92
    glow=Image.new('RGBA',(SS,SS),(0,0,0,0)); ImageDraw.Draw(glow).ellipse([sx-r*2,sy-r*2,sx+r*2,sy+r*2], fill=(255,210,120,120))
    glow=glow.filter(ImageFilter.GaussianBlur(40)); c.img=Image.alpha_composite(c.img, glow); d=ImageDraw.Draw(c.img)
    for k in range(12):
        a=k*math.pi/6
        d.line([(sx+math.cos(a)*(r+18),sy+math.sin(a)*(r+18)),(sx+math.cos(a)*(r+62),sy+math.sin(a)*(r+62))], fill=GOLD, width=16)
    d.ellipse([sx-r,sy-r,sx+r,sy+r], fill=(250,206,110), outline=GOLD_D, width=8)
    # sıcak hava dalgaları
    for k,x0 in enumerate([300,420,540]):
        pts=[(x0+math.sin(t*0.9)*14, 420-t*22) for t in range(0,9)]
        d.line(pts, fill=(255,236,190,200), width=9, joint='curve')
    return c.img

def icon_genis_kurutma():
    c = Canvas(100, 512, 520)
    c.shadow(-2.4,-2.0,4.8,4.0,90)
    for r in range(4):
        c.box(-2.4,-2.0+r*1.0,0,4.8,0.86,0.05,STRAW,key=-30+r)
    for r in range(4):
        for i in range(4):
            t=(i+r)/6.0
            col=[tuple(int(BR_WET[k][q]*(1-t)+BR_DRY[k][q]*t) for q in range(3)) for k in range(3)]
            c.brick(-2.2+i*1.2, -1.83+r*1.0, 0.05, True, col, L=0.95, W=0.5, H=0.3)
    c.flush()
    d=c.d
    # genişleme okları (sol ve sağ)
    for (x0,y0,x1,y1,hx,hy) in [(230,560,140,560,-1,0),(790,560,880,560,1,0)]:
        d.line([(x0,y0),(x1,y1)], fill=GOLD, width=22)
        d.polygon([(x1+hx*30,y1),(x1-hx*10,y1-36),(x1-hx*10,y1+36)], fill=GOLD)
    return c.img

def icon_verimli_uretim():
    c = Canvas(104, 470, 620)
    c.shadow(-2.3,-1.3,2.0,2.4); c.shadow(0.4,-0.9,2.0,2.4)
    mold(c, -2.0, -1.2, 3, MUD_G, 0.4)
    demolded(c, 0.7, -0.8, 3, BR_WET)
    c.flush()
    for i in range(3):
        gloss(c, -1.92, -1.06+i*0.62, 0.52, 1.04, 0.5, 2)
        gloss(c, 0.8, -0.66+i*0.62, 0.52, 1.0, 0.5, 2)
    d=c.d
    x,y=790,240
    d.ellipse([x-84,y-84,x+84,y+84], fill=GOLD, outline=LINE, width=8)
    d.rectangle([x-50,y-13,x+50,y+13], fill=LINE)
    d.rectangle([x-13,y-50,x+13,y+50], fill=LINE)
    return c.img

def icon_usta_insaatci():
    c = Canvas(104, 470, 700)
    c.shadow(-2.2,-0.6,4.0,1.2)
    for row in range(5):
        n = 4 if row%2==0 else 3
        off = 0.0 if row%2==0 else 0.5
        for i in range(n):
            if row==4 and i>=2: continue
            c.brick(-2.1+off+i*1.0, -0.5, row*0.4, True, BR_DRY, key=row*20+i, L=0.98, W=0.75, H=0.4)
    c.flush()
    d=c.d
    # uçan tuğla
    fb=Canvas(104, 470, 700)
    fb.img=c.img; fb.d=d
    fb.brick(-0.1+1.3, -0.5-0.6, 4*0.4+1.2, True, BR_DRY, L=0.98, W=0.75, H=0.4)
    fb.flush()
    c.img=fb.img; d=ImageDraw.Draw(c.img)
    # yay izi
    for k in range(7):
        t=k/6.0
        x=760-150*t; y=200+80*math.sin(t*math.pi)*-1+ t*90
        d.ellipse([x-9,y-9,x+9,y+9], fill=GOLD)
    speed_lines(d, [(760,150,860,110),(800,210,900,190)], GOLD, 14)
    return c.img

def icon_usta_organizasyonu():
    c = Canvas(98, 520, 560)
    P=c.P
    c.shadow(-2.6,-0.55,5.0,1.1)
    # bant gövdesi
    c.box(-2.6,-0.5,0.0,5.0,1.0,0.5,WOOD_D,key=-5)
    c.box(-2.6,-0.45,0.5,5.0,0.9,0.08,BELT,key=-4)
    c.flush()
    d=c.d
    # kayış şeritleri
    for i in range(12):
        x=-2.5+i*0.42
        d.line([P(x,-0.45,0.58),P(x,0.45,0.58)], fill=(90,80,72), width=6)
    # bant üstünde tuğlalar
    for i in range(4):
        c.brick(-2.2+i*1.15, -0.28, 0.58, True, BR_DRY, key=10+i, L=0.8, W=0.56, H=0.34)
    # toplayıcı direk + kol
    c.box(2.0,-1.7,0,0.36,0.36,2.6,WOOD,key=-8)
    c.box(-0.4,-1.65,2.4,2.8,0.26,0.24,WOOD,key=-7)
    c.flush()
    d=c.d
    a=P(-0.2,-1.5,2.4); b=P(-0.2,-1.5,1.3)
    d.line([a,b], fill=(220,200,160), width=8)
    speed_lines(d, [(160,700,300,780),(200,640,330,715)], GOLD, 16)
    # dişli
    gx,gy,gr=800,230,70
    for k in range(10):
        an=k*math.pi/5
        d.line([(gx+math.cos(an)*gr*0.7,gy+math.sin(an)*gr*0.7),(gx+math.cos(an)*gr*1.15,gy+math.sin(an)*gr*1.15)], fill=GOLD, width=26)
    d.ellipse([gx-gr*0.85,gy-gr*0.85,gx+gr*0.85,gy+gr*0.85], fill=GOLD, outline=LINE, width=6)
    d.ellipse([gx-gr*0.32,gy-gr*0.32,gx+gr*0.32,gy+gr*0.32], fill=(70,50,34))
    return c.img

def icon_usta_teknigi():
    c = Canvas(78, 520, 720)
    c.shadow(-3.0,-3.0,6.0,6.0,80,30)
    levels=5
    for lv in range(levels):
        s=5-lv
        for i in range(s):
            for j in range(s):
                if 0<i<s-1 and 0<j<s-1 and lv<levels-1: continue
                c.box(-2.5+lv*0.5+i*1.0, -2.5+lv*0.5+j*1.0, lv*0.62, 0.98, 0.98, 0.62, BR_DRY, key=lv*100+i+j)
    c.flush()
    d=c.d
    # altın madalya
    x,y,r=512,190,86
    glow=Image.new('RGBA',(SS,SS),(0,0,0,0)); ImageDraw.Draw(glow).ellipse([x-r*1.9,y-r*1.9,x+r*1.9,y+r*1.9], fill=(255,214,130,110))
    glow=glow.filter(ImageFilter.GaussianBlur(40)); c.img=Image.alpha_composite(c.img, glow); d=ImageDraw.Draw(c.img)
    d.polygon([(x-60,y+40),(x-110,y+170),(x-40,y+140),(x-10,y+60)], fill=(160,70,48), outline=LINE, width=5)
    d.polygon([(x+60,y+40),(x+110,y+170),(x+40,y+140),(x+10,y+60)], fill=(160,70,48), outline=LINE, width=5)
    d.ellipse([x-r,y-r,x+r,y+r], fill=GOLD, outline=LINE, width=8)
    d.ellipse([x-r*0.72,y-r*0.72,x+r*0.72,y+r*0.72], outline=GOLD_D, width=6)
    star(d, x, y, r*0.55, (255,240,190), 5)
    return c.img

ICONS = {
    "hizli_kaliplama": icon_hizli_kaliplama, "usta_elleri": icon_usta_elleri, "coklu_kalip": icon_coklu_kalip,
    "hizli_adimlar": icon_hizli_adimlar, "guclu_kollar": icon_guclu_kollar, "usta_tasiyici": icon_usta_tasiyici,
    "hizli_kurutma": icon_hizli_kurutma, "genis_kurutma": icon_genis_kurutma, "verimli_uretim": icon_verimli_uretim,
    "usta_insaatci": icon_usta_insaatci, "usta_organizasyonu": icon_usta_organizasyonu, "usta_teknigi": icon_usta_teknigi,
}

if __name__ == '__main__':
    import sys, os
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    tiles=[]
    for k, fn in ICONS.items():
        content = fn()
        # içerik altı yumuşak gölge
        im = medallion(content)
        im = im.resize((OUT, OUT), Image.LANCZOS)
        im.save(os.path.join(out, k + ".png"))
        tiles.append(im)
    sheet = Image.new('RGBA', (OUT*6, OUT*2), (30,22,16,255))
    for i, t in enumerate(tiles):
        sheet.alpha_composite(t, ((i%6)*OUT, (i//6)*OUT))
    sheet.convert('RGB').save(os.path.join(out, "_sheet.jpg"), quality=90)
