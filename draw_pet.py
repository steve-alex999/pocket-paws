"""Draw a little bicolor cat. Native pixel coordinates, one new drawing for each frame."""
from PIL import Image, ImageDraw, ImageFilter, ImageChops, ImageOps
from math import sin, cos, pi, sqrt
from pathlib import Path
import json

HERE = Path(__file__).resolve().parent
FRAMES = HERE / 'Frames'
FRAMES.mkdir(exist_ok=True)
SIZE = (112, 88)
TAU = 2*pi
# A cool silver coat and a vanilla ruff
K = '#363041'
D = '#514958'
G = '#746979'
M = '#968a93'
L = '#b2a7ab'
A = '#d1c5c1'
C = '#e7dad3'
S = '#aaa2b4'
V = '#c9c3ce'
W = '#eee6e2'
F = '#fff7ec'
H = '#fffef7'
P = '#dc7c92'
R = '#a64f6d'
B = '#ffabc1'
J = '#ffd4da'
E = '#1e2033'

def empty():
    return Image.new('RGBA',SIZE)
def rounded(points):
    return [(round(x),round(y)) for x,y in points]
class Pen:
    def __init__(self, x=0,y=0, sx=1, sy=1):
        self.im = empty()
        self.d = ImageDraw.Draw(self.im)
        self.x,self.y,self.sx,self.sy=x,y,sx,sy
    def pts(self,pairs):
        return rounded([(self.x+self.sx*x,self.y+self.sy*y) for x,y in pairs])
    def poly(self,col,*coords):
        self.d.polygon(self.pts(zip(*[iter(coords)]*2)),fill=col)
    def ell(self,col,x,y,rx,ry=None):
        if ry==None: ry=rx
        ps=self.pts([(x-rx,y-ry),(x+rx,y+ry)])
        self.d.ellipse((min(a[0] for a in ps),min(a[1] for a in ps),max(a[0] for a in ps),max(a[1] for a in ps)),fill=col)
    def line(self,col,*coords,w=1):
        self.d.line(self.pts(zip(*[iter(coords)]*2)),col,width=w,joint='curve')
    def dot(self,col,x,y):
        self.d.point(self.pts([(x,y)]),fill=col)
    def ink(self,col=K,w=1):
        a=self.im.getchannel('A')
        ink=Image.new('RGBA',SIZE,col)
        ink.putalpha(a.filter(ImageFilter.MaxFilter(w*2+1)))
        ink.alpha_composite(self.im)
        return ink
    def clipped(self,base):
        ink=self.im.copy()
        ink.putalpha(ImageChops.multiply(self.im.getchannel('A'),base.im.getchannel('A')))
        base.im.alpha_composite(ink)
def put(im,*pieces):
    for piece in pieces:
        im.alpha_composite(piece)
def cat_ear(im,x,y,side,flick=0,turn=0):
    # Individual triangular pinnae pivot around their bases.
    q=Pen(x,y,side,1)
    tip=20+flick-side*turn
    top=-24+abs(flick)
    q.poly(G,7,-11,tip-3,top+1,tip-1,top,tip,top,tip+1,top+2,21,-7,20,-3,15,-6)
    q.poly(M,9,-11,tip-2,top+2,tip,top+1,20,-8,17,-6)
    q.poly(A,tip-2,top+2,tip,top,tip,top+3,19,-13,18,-17)
    q.poly(R,11,-11,tip-2,top+4,tip-1,top+4,18,-9)
    q.poly(P,12,-11,tip-2,top+5,18,-10)
    q.poly(J,14,-11,tip-2,top+7,17,-11)
    q.poly(F,13,-10,17,-16,17,-13,19,-15,18,-10)
    q.line(C,17,-10,18,-14,18,-12,20,-14)
    q.line(L,20,-19,tip,-24+abs(flick),tip+1,-25+abs(flick))
    put(im,q.ink())
# Coordinates are recorded during drawing. This keeps the pupils attached to
# the head through breathing, bouncing, turns, blinks and partial occlusion.
eyes_in_frame = []
def iris(horizontal,vertical,side,focused=False):
    patch=Image.new('RGBA',(13,11))
    d=ImageDraw.Draw(patch)
    d.polygon([(2,4),(4,2),(8,2),(10,4),(10,7),(8,9),(4,9),(2,7)],E)
    d.line([(4,1),(8,1)],K)
    d.line([(6+side*2,1),(6+side*4,3),(6+side*5,3)],K)
    inner=Image.new('L',patch.size)
    ImageDraw.Draw(inner).polygon([(3,4),(5,2),(7,2),(9,4),(9,7),(8,8),(4,8),(3,7)],255)
    # The coloured iris fills the socket at rest. The pale crescent on
    # the opposite side of a glance makes small movements easy to see.
    ink=Image.new('RGBA',patch.size,'#dcebf9')
    draw=ImageDraw.Draw(ink)
    x,y=6+horizontal,5-vertical
    draw.ellipse((x-4,y-5,x+4,y+4),'#344f83')
    draw.ellipse((x-3,y-3,x+3,y+3),'#518edb')
    draw.ellipse((x-3,y-1,x+3,y+3),'#61aceb')
    draw.line([(x-2,y+2),(x-1,y+3),(x+1,y+3),(x+2,y+2)],'#aff1ff')
    rx=2 if focused else 1
    draw.ellipse((x-rx,y-3,x+rx,y+1+int(focused)),E)
    draw.line((x+1,y-2,x+1,y),E)
    light=max(3,min(7,x-1))
    draw.rectangle((light,y-2,light+1,y-1),H)
    draw.point((min(9,x+2),y+1),H)
    patch.paste(ink,(0,0),inner)
    return patch

def save_gaze(index,tiles):
    atlas=Image.new('RGBA',(65,len(tiles)*33))
    for row,tile in enumerate(tiles): atlas.alpha_composite(tile,(0,row*33))
    atlas.save(HERE/'Gaze.png')
    (HERE/'Gaze.json').write_text(json.dumps(index,separators=(',',':'))+'\n')

def track_eyes(frame,focused,tiles,cache):
    records=[]
    for x,y,side,old in eyes_in_frame:
        # Preserve any tufts, paws, or other details painted over the eye.
        box=(x,y,x+13,y+11)
        front=frame.crop(box)
        mask=Image.new('L',(13,11))
        for yy in range(11):
            for xx in range(13):
                pixel=old.getpixel((xx,yy))
                if pixel[3] and pixel==front.getpixel((xx,yy)):
                    mask.putpixel((xx,yy),255)
        key=(side,focused,mask.tobytes())
        if key not in cache:
            tile=Image.new('RGBA',(65,33))
            for gy in range(-1,2):
                for gx in range(-2,3):
                    p=iris(gx,gy,side,focused)
                    p.putalpha(ImageChops.multiply(p.getchannel('A'),mask))
                    tile.alpha_composite(p,((gx+2)*13,(gy+1)*11))
            cache[key]=len(tiles)
            tiles.append(tile)
        records.append([x,y,cache[key]])
    return records

# Heavy lids for a slow blink, one character per pixel. The lid droops towards
# her cheek, which keeps the look gentle. Rows start two pixels above the middle.
iris_inks={'k':K,'e':E,'s':'#355282','b':'#518edb','c':'#61aceb','l':'#aff1ff'}
heavy_lids={
    'drowsy': ('............',
               '...kkkk.....',
               '..kseeskk...',
               '..ebeebbsk..',
               '..ecccccek..',
               '...ellle....',
               '....eee.....'),
    'dreamy': ('...kkkk.....',
               '..kseeskk...',
               '.kseeebbsk..',
               '..ebeebbbek.',
               '..ecccccek..',
               '...ellle....',
               '....eee.....'),
}
def eye(im,x,y,side,blink,gaze,turn):
    q=Pen(x,y,side,1)
    if blink=='joy':
        q.line(K,-3,1,-2,0,-1,-1,1,-1,2,0,3,1,w=2)
        q.line(D,3,1,4,0)
    elif blink=='closed':
        q.line(K,-3,0,-2,1,-1,2,1,2,3,0,4,0)
        q.line(K,-2,2,-1,3,1,3,3,1)
        q.dot(M,0,4)
    elif blink=='bliss':
        # Lids resting in a soft smile, with a little lash on the outside.
        q.line(K,-4,1,-3,2,-2,3,2,3,3,2,4,1)
        q.line(D,-2,4,2,4)
        q.dot(K,5,0)
    elif blink in heavy_lids:
        for row,inks in enumerate(heavy_lids[blink]):
            for col,ink in enumerate(inks):
                if ink!='.': q.dot(iris_inks[ink],col-5,row-2)
        q.dot(H,-side*2,1 if blink=='drowsy' else 0)
    elif blink=='half':
        q.poly(K,-3,0,3,0,3,2,1,3,-1,3,-3,2)
        q.line('#67b8ed',-1,2,1,2)
        q.dot(H,1,1)
    else:
        # Midnight lids, an indigo limbal ring, two catchlights.
        q.poly(E,-4,-1,-2,-3,2,-3,4,-1,4,2,2,4,-2,4,-4,2)
        q.line(K,-2,-4,2,-4,4,-2,5,-2)
        q.poly('#355282',-3,0,-1,-2,1,-2,3,-1,3,2,2,3,-2,3,-3,2)
        q.poly('#599edf',-3,0,-2,1,2,1,3,0,3,2,2,3,-2,3,-3,2)
        q.line('#a4e8fb',-2,2,-1,3,1,3,2,2)
        dx=side*gaze
        q.ell(E,dx,-1,1,2)
        q.line(E,dx+1,-2,dx+1,0)
        q.ell(H,-side*1.5,-1.5,.6,.6)
        q.dot(H,side*2,1)
        q.dot('#daf6ff',0,3)
        ox,oy=round(x)-6,round(y)-5
        eyes_in_frame.append((ox,oy,side,q.im.crop((ox,oy,ox+13,oy+11))))
    put(im,q.im)
def face(im,x,y,turn=0,blink='',flick=0,gaze=0,up=0,glow=0,ears=0):
    # turn mirrors the facial landmarks around an increasingly foreshortened muzzle.
    # glow relaxes both ears, warms her cheeks and turns up the corners of her mouth.
    t=turn
    for side in (-1,1):
        cat_ear(im,x,y,side,glow+ears+(flick if side==-1 else 0),t)
    q=Pen(x,y)
    q.ell(W,0,0,20,15)
    q.poly(W,-18,-6,-21,0,-23,1,-21,2,-24,5,-21,5,-22,8,-19,8,-16,11,-8,14,1,15,12,14,19,10,21,8,22,6,24,6,21,2,23,2,20,-1,18,-7)
    a=Pen(x,y)
    a.ell(F,0,-1,21,15)
    a.ell(H,1,5,16,8)
    a.poly(V,-24,4,-18,7,-20,5,-12,10,-10,10,-7,13,3,15,-12,16,-23,10)
    a.poly(V,22,7,15,10,17,10,10,14,18,13)
    a.line(H,-19,5,-14,7)
    # Mask broken by a white blaze, with warm silver points on the outer cheeks.
    a.clipped(q)
    for side in (-1,1):
        m=Pen(x+3*t,y,side,1)
        m.poly(L,1,-17,21,-17,25,0,27,6,18,4,20,6,14,4,10,4,6,2,4,-2,4,-5,2,-8,3,-9,1,-11)
        m.poly(M,3,-16,22,-13,24,2,19,1,20,2,15,1,11,-1,7,-1,5,-4,6,-6,4,-8,5,-9)
        m.poly(G,9,-14,21,-11,23,-2,17,-5,18,-3,11,-6,10,-9,8,-11)
        m.poly(L,10,-13,16,-10,19,-7,12,-9)
        m.poly(A,1,-14,4,-10,3,-10,6,-5,4,-6)
        m.line(A,15,3,18,4)
        m.line(A,13,-5,15,-4)
        m.line(C,7,-5,9,-6,11,-6)
        m.line(H,2,-6,2,-3,4,-1)
        m.clipped(q)
    # Sideburns, wisps along the jaw and a tuft between the ears.
    for side in (-1,1):
        r=Pen(x,y,side*(1-side*t*.055))
        r.poly(V,16,-5,22,-3,24,0,23,0,27,4,24,4,28,8,24,8,25,11,21,10,22,13,17,12,18,14,10,13,12,10)
        r.poly(W,15,-5,21,-3,23,-1,21,-1,26,3,22,3,26,7,22,7,23,10,19,9,20,12,13,11,9,9)
        r.poly(F,14,1,20,3,23,5,19,5,22,8,16,7,18,10,11,9,10,11,6,10)
        r.poly(L,15,-6,20,-4,23,0,21,-1,23,2,17,0,21,3,17,3,13,1)
        r.poly(A,14,1,20,3,18,3,19,5,16,4)
        r.line(H,13,8,16,9)
        r.line(H,16,5,18,6)
        r.line(W,15,10,18,12)
        put(q.im,r.im)
    crown=Pen(x,y)
    crown.poly(L,-7,-13,-8,-16,-4,-15,-2,-14,2,-17,2,-15,6,-16,5,-12,2,-12)
    crown.poly(W,-5,-15,-1,-13,1,-16,1,-13,4,-14,2,-10,-1,-9)
    crown.poly(F,-3,-13,-1,-11,3,-13,1,-10,-1,-7)
    put(q.im,crown.im)
    # Reduce the outline under the chin into a soft shadow.
    head=q.ink()
    soft=Pen(x,y)
    soft.poly(V,-14,13,-5,15,5,15,15,12,11,16,0,17,-11,16)
    soft.im.putalpha(ImageChops.multiply(soft.im.getchannel('A'),head.getchannel('A')))
    put(im,head,soft.im)
    for side in (-1,1):
        xx=x+round(side*(9-t)+t*5)
        yy=y+1-up
        if blink is not None: eye(im,xx,yy,side,blink,gaze,t)
        q=Pen(xx,yy,side,1)
        q.ell(J,3,5,3+glow,1)
        q.line(B,2-glow,5,4+glow,5)
        put(im,q.im)
    q=Pen(x+7*t,y-up)
    q.ell(H,0,8,6,4)
    q.line(D,0,6,0,8,-1,9,-3,9,-4,8)
    q.line(D,0,8,1,9,3,9,4,8)
    if blink=='joy':
        q.poly(R,-2,9,2,9,1,11,-1,11)
        q.line(B,0,10,1,10)
    q.poly(R,-2,5,-1,4,1,4,2,5,0,7)
    q.line(P,-1,5,1,5)
    q.dot(B,-1,4)
    for side in (-1,1):
        q.dot(D if glow else A,side*5,7)
        q.dot(A,side*6,8)
    put(im,q.im)
    for side in (-1,1):
        wh=Pen(x+4*t,y,side,1)
        wh.line(M,15,6,20,6,25-side*t*3,5,30-side*t*3,5)
        wh.line(M,15,8,21,9,27-side*t*3,12)
        put(im,wh.im)
# Detailed fabrics with separate colors for the folds, face, light and
# sheen. Only the neckwear uses this palette, leaving her ears and nose pink.
satins={
    'bow': (R,P,B,J,D),
    'blue': ('#244896','#337ddd','#75c9ff','#d2f5ff','#252f61'),
    'white': ('#8592ae','#f0f5ff','#ffffff','#ffffff','#4a5068'),
}
class Neckwear:
    def __init__(self,color,bell,state,i):
        self.color=color
        self.bell=bell
        # The pendant trails a stride and swings under the knot. Its arc
        # shortens when her chest is already close to the floor.
        self.dx={
            'walk':[-2,-1,1,2,1,0,-1,-2],
            'run':[-3,-1,1,2,1,-1,-3,-4],
            'leap':[0,-3,-4,-3,-1,2,3,1],
            'climb':[-2,-2,-1,0,-1,-2,-1,-1],
            'hunt':[-1,-2,-2,1,-1,1,-1,-2],
            'knead':[1,1,0,-1,-1,-1,0,1],
            'tilt':[0,0,-1,-2,-2,-1,0,0],
            'play':[0,-1,-2,-1,1,2,1,0],
            'love':[0,0,-1,-1,0,1,1,0],
            'meow':[0,0,1,1,0,-1,-1,0],
            'purr':[0,0,-1,-1,0,0,1,1],
            'swat':[0,-1,-1,-2,-1,1,2,0],
            'reach':[0,-1,-1,-2,-1,1,2,0],
            'look':[0,-1,-1,0,1,1,0,0],
            'shake':[0,-3,4,-4,4,-3,1,0],
            'yarn':[-1,-1,0,1,1,1,0,-1],
            'spin':[-2,-3,0,0,0,-3,-2,1],
            'flop':[0,-2,-2,-1,0,0,0,0],
            'belly':[0,1,1,0,0,-1,-1,0],
            'righted':[0,0,0,0,-1,-2,-2,0],
        }.get(state,(0,)*8)[i]
        self.glint=i in (2,3) and state not in ('sleep','doze','wake')

# Underside, shade, body, light, rim highlight and outline. The white bell
# has a cool gray body and a dark outline, so that it stands out from her ruff
# and from the white ribbon.
metals={
    'gold': ('#744025','#c17225','#f6aa29','#ffe17a','#fff8d0','#52343b'),
    'white': ('#6d7795','#a3afcb','#dde5f3','#f8fbff','#ffffff','#2b2f45'),
}
# A round jingle bell with a seam and a slit, one character per pixel. It's
# small enough to keep the tails of her ribbon in view.
bell_rows=('..eeeee..',
           '.ellllge.',
           'elrrllgse',
           'elrllggse',
           'elllgggse',
           'essssssse',
           'elllelgse',
           '.eggegue.',
           '..eeeee..')
def pendant(im,x,y,dx,sheen,metal='gold'):
    # The bell hangs from a small ring and catches the light as it swings.
    inks=dict(zip('usglre',metals[metal]))
    cy=4-(abs(dx)+1)//3
    link=Pen(x,y)
    link.line(inks['e'],0,-1,dx,cy-3,w=3)
    link.line(inks['l'],0,-1,dx,cy-3)
    put(im,link.im)
    b=Pen(x+dx,y+cy)
    for row,line in enumerate(bell_rows):
        for col,ink in enumerate(line):
            if ink!='.': b.dot(inks[ink],col-4,row-4)
    if sheen:
        b.line('#fffefa',-2,-3,-2,-1)
        b.line('#fffefa',-3,-2,-1,-2)
    put(im,b.im)

def bowtie(accessory,im,x,y,flow=0,turn=0):
    if accessory.color:
        R,P,B,J,outline=satins[accessory.color]
        # Layers of satin, two folded tails with notched tips.
        q=Pen(x,y)
        for s in [-1,1]:
            a=Pen(x,y,s*(1-.18*s*turn))
            n=8+flow
            # The tails part a little to frame a bell.
            k=2 if accessory.bell else 0
            a.poly(R,1,0,5,1,6+k,n-3,8+k,n+2,5+k,n+1,3+k,n+3,2+k,n-2)
            a.poly(P,2,2,4,2,6+k,n+1,5+k,n,4+k,n+1)
            a.line(B,3,3,4+k,n-2)
            a.poly(R,1,-1,8,-5,11,-5,12,-4,12,1,10,5,7,5,1,2)
            a.poly(P,2,-1,9,-4,11,-4,11,1,9,4,7,4,2,1)
            a.poly(B,2,-1,8,-4,10,-4,9,-2,5,0)
            a.line(J,7,-3,9,-4,10,-4)
            a.line(R,2,0,7,0)
            a.line(B,3,1,7,3,9,3)
            if accessory.color=='white':
                a.poly('#c3cde4',2,-1,6,-2,9,-2,6,-1,4,0)
                a.poly('#c3cde4',3,2,8,3,10,2,9,4,7,4)
                a.line('#c3cde4',4,4,5+k,n)
                a.line('#ffffff',8,-3,10,-3,10,-1)
            put(q.im,a.im)
        q.ell(R,0,0,3,3)
        q.ell(B,0,0,2,2)
        q.line(J,-1,-1,1,-1)
        q.line(P,-1,2,1,2)
        put(im,q.ink(outline))
    if accessory.bell:
        # It dangles below the knot of a ribbon. On its own, it nestles in
        # the ruff right under her chin.
        pendant(im,x,min(73,y+(6 if accessory.color else -4)),accessory.dx,accessory.glint,accessory.bell)

def tail(im,ctrl,width=1,wrap=False):
    # Run a tapering plume along a cubic, counterbalancing the spine.
    def at(t):
        return [sum(v*w for v,w in zip(c,((1-t)**3,3*(1-t)**2*t,3*(1-t)*t*t,t**3))) for c in zip(*ctrl)]
    width*=1.54 if not wrap else 1.23
    # Let the plume widen away from the root.
    q=Pen()
    for n in range(33):
        t=n/32
        x,y=at(t)
        r=width*(4+2.45*sin(t*pi*.81) - max(0,t-.8)*11)
        q.ell(G if t<.68 else M,x,y,r)
    p=Pen()
    for n in range(32):
        t=n/32
        x,y=at(t)
        r=width*(3.4+2.5*sin(t*pi*.81)-max(0,t-.75)*10)
        col=M if t<.45 else L if t<.85 else A
        if t<.72 and .5<t<.58: col=M
        p.ell(col,x,y-1,r,r*.84)
        if .77<t<.95 or .28<t<.42: p.ell(A if t<.91 else C,x,y-3.5*width,r*.48,r*.20)
    p.clipped(q)
    # Long overlapping locks follow the curve and fan toward the tip.
    for t in (.37,.58,.75):
        x,y=at(t)
        u,v=at(t+.04)
        a,b=u-x,v-y
        mag=max(.01,sqrt(a*a+b*b))
        a,b=a/mag,b/mag
        r=width*(4+2.45*sin(t*pi*.81) - max(0,t-.8)*11)
        for side in [-1,1]:
            def tuft(color,pts):
                q.d.polygon(rounded([(x+a*h-b*side*w,y+b*h+a*side*w) for h,w in pts]),fill=color)
            top=(a*side<0)
            col=(L if t<.6 else A) if top else (G if t<.58 else M)
            tuft(col,[(-3,r-2),(5,r+1),(3,r-1),(5,r-3),(0,r-4)])
            tuft((A if t<.75 else C) if top else L,[(0,r-3),(4,r-.5),(2,r-2)])
    # Catch light across the outermost locks.
    middles=Pen()
    for t in (.66,.8,.91):
        x,y=at(t)
        dx,dy=at(t-.14)
        dx,dy=x-dx,y-dy
        col=C if t>.81 else A
        middles.line(col,x-dx+2,y-dy-3,x+1,y-3,w=2)
        middles.line(col,x-dx+3,y-dy-2,x+1,y-1)
    middles.clipped(q)
    put(im,q.ink())
def paw(im,x,y,far=False,pads=False):
    q=Pen(x,y)
    q.ell(S if far else V,0,0,5,4)
    q.ell(V if far else F,0,-1,5,4)
    q.line(S if far else A,-2,2,-2,3)
    q.line(S if far else A,1,2,1,3)
    if pads:
        for k in [-3,0,3]: q.ell(P,k,-2-(k==0),1)
        q.ell(P,0,1,2,1)
        q.line(B,-1,0,0,0)
    put(im,q.ink())
def bib(im,x,y,height=1,side=0):
    # A wide, tiered mane. The last few locks hang over the wrists.
    q=Pen(x,y,1,height)
    for s in [-1,1]:
        m=Pen(x,y,s*(1 if not side else .82),height)
        m.poly(V,0,-9,19,-10,25,-5,24,-5,27,1,26,1,28,6,25,5,27,12,23,10,24,15,20,14,19,18,16,16,15,21,12,19,9,23,7,21,4,24,2,23,0,26)
        m.poly(W,0,-9,19,-9,24,-5,22,-5,27,0,24,0,27,4,22,3,25,10,21,8,22,13,18,11,18,16,14,14,14,19,11,17,9,21,7,19,3,22,1,21,0,24)
        m.poly(F,0,-7,17,-8,23,-3,19,-4,24,1,20,0,22,6,19,4,20,9,16,8,16,12,14,10,12,16,10,14,7,18,5,16,0,21)
        m.poly(H,0,-5,15,-7,20,-2,17,-3,18,2,14,0,15,6,12,4,10,10,9,7,6,12,4,10,0,15)
        m.poly(V,17,-3,20,2,19,1,19,4,16,0,13,-3)
        m.line(V,19,11,20,13)
        m.line(W,16,5,17,8)
        m.line(H,16,7,17,9)
        m.line(H,11,10,12,8)
        m.line(H,4,15,6,14)
        put(q.im,m.im)
    if side:
        a = q.ink(G)
        put(im,a)
    else:
        put(im,q.ink())
    # Keep the long hairs over the paws softly shaded.
    if not side:
        edge=Pen(x,y,1,height)
        edge.poly(S,-24,15,-17,14,0,18,17,14,24,15,14,27,-14,27)
        mask=q.ink().getchannel('A')
        edge.im.putalpha(ImageChops.multiply(mask,edge.im.getchannel('A')))
        put(im,edge.im,q.im)
def sitting(im,x,breathe,lift=False):
    q=Pen(x,0)
    q.ell(V,0,59,20,21)
    q.ell(W,-1,58,19,20)
    for s in (-1,1):
        b=Pen(x,0,s)
        b.ell(S,14,68,11,12)
        b.poly(V,12,56,25,54,28,61,26,60,28,67,26,66,26,72,24,71,24,75,20,77,14,73)
        b.poly(W,12,57,23,54,27,60,24,59,26,65,23,63,25,70,22,68,23,73,18,72,14,69)
        b.poly(F,12,57,20,55,24,61,22,60,24,67,20,65,22,70,18,69)
        b.ell(V,15,67,9,11)
        b.ell(W,16,65,7,10)
        b.ell(F,17,63,6,8)
        b.poly(V,17,51,23,55,22,56,24,60,23,66,20,64,19,62,14,61)
        b.poly(L,17,51,22,55,21,56,23,60,20,59,21,62,16,59)
        b.line(H,21,67,20,70)
        b.ell(V,15,77,6,3)
        b.ell(F,15,76,6,3)
        b.line(A,16,78,16,79)
        if lift and (s==1 or lift=='both'):
            b.ell(V,6,71,5,6)
            b.ell(W,6,69,5,6)
            put(q.im,b.im)
            continue
        b.poly(S,3,58,14,56,11,69,11,73,10,79,0,79,0,67)
        b.poly(V,3,57,14,57,10,66,10,74,9,79,1,79,1,70)
        b.poly(F,3,58,13,58,9,69,9,78,3,79,2,74)
        b.line(H,8,68,7,73)
        put(q.im,b.im)
    for s in (-1,1):
        if lift and (s==1 or lift=='both'): continue
        q.ell(V,s*6,78,5,4)
        q.ell(F,s*6,77,5,4)
        q.line(A,s*5,80,s*5,81)
        q.line(A,s*8,80,s*8,81)
    if lift!='both': q.line(G,0,70,0,78 if lift else 82)
    put(im,q.ink())
    bib(im,x,50+breathe,.88)
def heart(im,x,y,r=1):
    q=Pen(x,y,r,r)
    q.poly(R,-6,-2,-5,-4,-3,-5,-1,-4,0,-3,2,-5,4,-5,6,-3,6,0,0,6,-6,0)
    q.poly('#ff7198',-5,-2,-4,-4,-2,-4,0,-2,2,-4,4,-4,5,-3,5,0,0,4,-5,0)
    q.line(J,-4,-2,-3,-3,-2,-3)
    q.dot(H,-4,-2)
    put(im,q.ink(H))
def star(im,x,y,sz=2):
    q=Pen(x,y)
    q.line('#e89748',0,-sz,0,sz)
    q.line('#e89748',-sz,0,sz,0)
    q.dot('#fff6ab',0,0)
    put(im,q.ink(H))
def sit(im,state,i,bow):
    beat=i*pi/4
    b=[0,0,-1,-1,-1,0,0,1][i]
    happy=state=='love'
    play=state=='play'
    x=52
    if happy: b=[0,1,-2,-3,-2,-1,0,0][i]
    if play: b=[0,1,0,-2,-2,0,1,0][i]
    tail(im,((x+10,68),(x+30,72),(91+4*cos(beat),72-2*sin(beat)),(95+3*cos(beat),57-8*sin(beat))))
    sitting(im,x,b,play and 0<i<7)
    dx=[0,0,0,0,1,1,1,0][i]
    up=[0,0,1,1,1,0,0,0][i]
    blink=['','','','','','','closed',''][i]
    if happy:
        # Her lids droop into the hop and stay closed for the purr that follows.
        blink=['','dreamy','joy','joy','joy','joy','joy','bliss'][i]
        dx=0
    if play:
        blink=''
        dx=[0,2,4,5,6,4,2,0][i]
    face(im,x+dx,34+b,0,blink,[0,0,0,0,2,0,0,0][i],int(play) or dx, up, int(happy and i==7))
    if bow: bowtie(bow,im,x+dx//2,55+b,b//2)
    if play:
        height=[0,7,17,27,33,27,13,0][i]
        if height:
            px=x+7+round(height*.65)
            py=78-height
            arm=Pen()
            ax,ay=x+10,65
            mx,my=round(ax+.52*(px-ax)),round(ay+.44*(py-ay))+2
            arm.line(V,ax,ay,mx,my,px,py,w=11)
            arm.ell(V,ax,ay,5)
            arm.ell(V,mx,my,5)
            arm.line(F,ax-1,ay-1,mx-1,my-1,px-1,py-1,w=9)
            arm.ell(F,ax-1,ay-1,5)
            arm.ell(F,mx-1,my-1,4)
            stroke=arm.ink(D)
            blend=Pen()
            blend.ell(W,ax-1,ay,6)
            blend.ell(F,ax,ay-1,5)
            put(im,stroke,blend.im)
            paw(im,px,py,pads=True)
        bx=[80,85,88,87,90,94,95,88][i]
        by=[32,28,32,38,36,27,21,24][i]
        a=Pen(bx,by)
        f=[2,3,1,3,4,2,1,3][i]
        for s in (-1,1):
            a.ell('#e48e49',s*f,-2,f-1,2)
            a.ell('#ffda7b',s*f,-3,f-1,1)
            a.ell('#ffb356',s*2,1,1,1)
        a.line(D,0,-2,0,2)
        put(im,a.ink())
    if happy and i>=1:
        heart(im,82+i,32-i*3,[0,.4,.7,1,1,1,.8,.5][i])
        if 2<=i<=6: star(im,18,32-i,2 if i in (3,4) else 1)
        if 4<=i<=6: star(im,74,26-i*2,1)

def limb(im,x0,y0,x1,y1,hind,far):
    # The rear hock trails the knee, while the front wrist bends forward.
    outer = S if far else V
    inner = V if far else F
    q=Pen()
    off=5 if hind else -2
    kx,ky=x0+off+.24*(x1-x0),y0+.44*(y1-y0)
    hx,hy=(x0+x1)*.5-off*.55,y0+.77*(y1-y0)
    for col,r,dy in [(outer,6,0),(inner,5,-1)]:
        q.line(col,x0,y0+dy,kx,ky+dy,hx,hy+dy,x1,y1+dy,w=2*r-2)
        q.ell(col,kx,ky+dy,r+(1 if hind else 0),r)
        q.ell(col,hx,hy+dy,r-1,r-1)
        q.ell(col,x1+1,y1+dy,5,4)
    q.line(S if far else A,x1+3,y1+2,x1+3,y1+3)
    put(im,q.ink(D if far else K))
def torso(im,hip,shoulder):
    x,y=hip
    sx,sy=shoulder
    q=Pen()
    q.ell(V,x,y,17,17)
    q.poly(V,x-13,y-11,x-20,y-3,x-18,y-4,x-20,y+3,x-17,y+1,x-18,y+8,x-14,y+7,x-11,y+13,x+1,y+18,x+3,y+15,x+10,y+18,x+14,y+14,sx,sy+17,sx,sy)
    q.poly(W,x-12,y-11,x-19,y-4,x-16,y-4,x-19,y+2,x-16,y+1,x-17,y+7,x-13,y+6,x-11,y+12,x+1,y+16,x+2,y+13,x+11,y+16,x+14,y+13,sx,sy+15,sx,sy)
    q.line(V,x,y,sx,sy,w=29)
    q.ell(V,x,y,15,15)
    q.ell(V,sx,sy,14,15)
    q.poly(V,x+3,y+10,x+7,y+16,x+10,y+14,sx-8,sy+16,sx-6,sy+14,sx-3,sy+16,sx+6,sy+10,sx+3,sy-4,x,y-4)
    q.line(W,x,y-1,sx,sy-1,w=25)
    q.ell(W,x,y-1,14,12)
    q.ell(F,x+5,y,13,10)
    q.ell(F,sx,sy-1,13,12)
    p=Pen(x,y)
    p.poly(M,-16,-17,sx-x+1,-24,sx-x-2,-10,16,-5,17,-2,11,-5,12,-2,6,-4,4,0,1,-2,-6,2,-12,2,-15,1)
    p.poly(L,-16,-13,2,-16,7,-8,8,-5,4,-7,4,-4,0,-6,-2,-3,-10,0,-13,2)
    p.poly(A,-14,-16,-3,-15,3,-11,-3,-12,-1,-9,-6,-11,-11,-7,-13,-7)
    p.line(C,-10,-10,-7,-12,-4,-12)
    p.poly(H,-12,5,-9,3,0,1,-2,4,1,4,-4,7,-6,11,-11,9)
    p.poly(W,-15,0,-11,3,-13,4,-8,9,-2,10,-3,12,-11,12)
    p.clipped(q)
    put(im,q.ink())
def gait(i,rear,far,run):
    if not run:
        phase=(i+4*far+2*rear)%8
        shift=[7,4,1,-2,-5,-7,-4,2][phase]
        lift=[0,0,0,0,0,1,5,4][phase]
    else:
        phase=(i+far+4*rear)%8
        shift=[12,8,2,-5,-11,-9,-3,6][phase]
        lift=[7,1,0,0,4,9,11,10][phase]
    return shift,lift
def locomotion(im,state,i,bow):
    run=state=='run'
    jump=state=='leap'
    stretch=state=='stretch'
    beat=TAU*i/8
    if jump:
        hip=(40,[61,55,51,47,43,41,51,61][i])
        shoulder=(65,[61,43,37,40,44,50,55,61][i])
        ty=[42,38,56,51,40,23,26,43][i]
        hd=[46,30,27,31,35,42,45,47][i]
    elif stretch:
        depth=[0,4,10,15,17,14,9,4][i]
        hip=(40,54-depth*.50)
        shoulder=(64,54+depth*.65)
        ty=26-depth*.5
        hd=40+depth*.74
    elif run:
        hip=(39+round(2*sin(beat)),[49,51,54,53,47,49,52,50][i])
        shoulder=(64,[47,50,53,51,50,53,55,51][i])
        ty=37+8*sin(beat+.3)
        hd=shoulder[1]-9
    else:
        hip=(39,54+round(1.6*sin(beat*2+.4)))
        shoulder=(63,54+round(1.6*sin(beat*2-.7)))
        ty=23+5*sin(beat)
        hd=shoulder[1]-14
    hx,hy=hip
    sx,sy=shoulder
    tail(im,((hx,hy-1),(hx-19,hy+2),(16+cos(beat)*2,ty+11),(17+2*cos(beat),ty)))
    for far in [True,False]:
        for rear in [True,False]:
            x,y=hip if rear else shoulder
            x=x+3 if far else x-3
            if jump:
                dx=([-3,-7,-12,-10,-6,-3,3,0] if rear else [4,17,27,30,29,25,15,5])[i]
                dy=([17,23,21,17,14,13,15,17] if rear else [17,15,13,14,17,20,23,17])[i]
                px,py=x+dx+(3 if far else -1),y+dy-2*far
            elif stretch:
                px,py=x+(-depth*.44 if rear else 1.64*depth)+3*far,78-far*2
            else:
                shift,lift=gait(i,rear,far,run)
                px,py=x+shift,78-lift-far*2
                if run and not rear:
                    reach=[7,6,5,1,0,0,2,4][(i+far)%8]
                    px+=reach
                    py+=min(3,lift)
                elif not rear: px+=3
            limb(im,x,y+3,px,py,rear,far)
        if far:
            torso(im,hip,shoulder)
    # Blend the upper limbs into the coat.
    q=Pen()
    for x,y in (hip,shoulder):
        q.ell(W,x-3,y+5,9,7)
        q.ell(F,x-2,y+5,8,6)
        q.ell(H,x-5,y+3,4,3)
        q.line(H,x-10,y+6,x-8,y+8)
    put(im,q.im)
    xx=sx+(11 if run or jump else 8)
    bib(im,xx-3,hd+11,.52 if stretch else .61,1)
    if jump and i in (1,2,3,4,5):
        # Extend the near foreleg below the far one.
        pawx=sx+[0,17,27,30,29,25,0,0][i]-4
        pawy=sy+[0,15,13,14,17,20,0,0][i]+3
        arm=Pen()
        ax,ay=xx-7,hd+21
        arm.line(V,ax,ay,pawx,pawy,w=9)
        arm.line(F,ax,ay-1,pawx,pawy-1,w=7)
        arm.ell(F,ax,ay-1,4)
        put(im,arm.ink(D))
        paw(im,pawx,pawy)
    if stretch and depth>9:
        paw(im,sx-2+depth*1.64,78)
    blink='closed' if stretch and i in (2,3,4,5,6) else ''
    face(im,xx,hd,1,blink,2 if run or jump else 0,1,1 if jump and i<4 else 0)
    if bow: bowtie(bow,im,xx+(0 if jump else 2),hd+17,-3 if not stretch else -5,1)

def curled_body(im,b):
    q=Pen(0,b)
    q.ell(V,45,59,32,22)
    q.poly(W,17,60,14,54,17,54,16,50,20,51,21,46,23,47,27,41,29,43,34,38,37,41,42,36,46,38,52,35,54,40,58,39,62,50,50,62)
    q.ell(V,47,61,31,20)
    q.ell(W,46,59,29,18)
    q.ell(F,43,57,25,15)
    q.ell(L,46,54,25,13)
    q.ell(M,51,52,22,11)
    q.ell(A,39,52,16,9)
    q.ell(C,39,50,12,7)
    q.ell(L,42,54,18,9)
    q.ell(W,38,63,18,12)
    q.ell(F,39,61,16,10)
    q.line(H,27,60,29,57,33,56)
    put(im,q.ink())
def snooze(im,i,bow):
    b=[0,-1,-2,-2,-1,0,1,1][i]
    curled_body(im,b)
    paw(im,84,78)
    paw(im,71,78)
    if bow: bowtie(bow,im,50,66,-1)
    face(im,72,59+(b//2),0,'closed',2 if i==7 else 0,0,1)
    tail(im,((26,56+b),(2,79),(53,76),(61+2*sin(i*pi/4),73+b//2)),1.03,True)
    for step in range(2):
        t=(i+4*step)%8
        if t<7:
            z=Pen(76+round(t*1.8),27-t*3)
            w=2 if t<3 else 3
            z.line('#847997',-w,-w,w,-w,-w,w,w,w,w=2)
            put(im,z.ink(H))

def mitt(im,x,y,far=False,pads=True):
    # Turn the wrist towards us so the toe pads show at full reach.
    p=Pen(x,y)
    p.ell(S if far else V,0,0,7,7)
    p.ell(W if far else H,0,-1,7,6)
    if pads:
        for dx,dy in [(-4,-2),(-1,-4),(2,-4),(5,-2)]:
            p.ell(P,dx,dy,1,1)
            p.dot(B,dx,dy-1)
        p.ell(R,0,2,3,2)
        p.ell(P,0,1,3,2)
        p.line(B,-2,1,0,0)
    else:
        p.line(V,2,2,5,2)
        p.line(V,1,4,4,4)
    put(im,p.ink())
def foreleg(im,shoulder,wrist,bend,far=False):
    ax,ay=shoulder
    px,py=wrist
    mx,my=round(.51*ax+.49*px)+bend[0],round(.51*ay+.49*py)+bend[1]
    q=Pen()
    for color,thick,up in [(S if far else V,6,0),(W if far else F,5,1)]:
        q.line(color,ax,ay-up,mx,my-up,px,py-up,w=thick*2)
        for x,y in [(ax,ay),(mx,my)]: q.ell(color,x,y-up,thick)
    put(im,q.ink(D))
    p=Pen(ax,ay)
    p.ell(V if far else W,0,0,7,7)
    p.ell(W if far else F,1,-1,6,6)
    put(im,p.im)

def catch_cursor(im,kind,i,bow):
    # Crouch, uncoil, hold the pads open, curl the toes, then draw the paws in.
    extension=[0,.06,.44,.95,1,.79,.32,0][i]
    high=kind=='reach'
    low=kind in ('scoop','clasp')
    both=kind=='clasp'
    def between(a,b):
        return round(a+(b-a)*extension)
    def point(a,b):
        return tuple(between(x,y) for x,y in zip(a,b))
    dip=[0,3,0,-1,0,1,1,0][i]
    x=between(52,55 if both else 44 if high else 54)
    hd=between(34,34 if high else 42 if low else 36)+dip
    head=x+between(1,0 if both else 5 if high else 6)
    ty=[58,53,45,36,34,38,48,56][i]
    # The tail counterbalances a sideways pounce.
    if both:
        tail(im,((x+10,68),(x+30,70),(96,73),(96,ty)))
    else:
        tail(im,((x-9,66),(x-22,74),(13,ty+14),(14,ty)))
    if both:
        sitting(im,x,dip,'both')
    else:
        sitting(im,x,dip,True)
    palm={'swat':(99,44),'reach':(84,15),'scoop':(88,74),'clasp':(62,78)}[kind]
    wrist=point((x+6,77),palm)
    lift=[0,6,10,3,0,-2,1,0][i]
    wx,wy=wrist[0],wrist[1]-lift
    if i in (2,3,5,6):
        wx+= (5 if high else 0) if i<4 else (-4 if not both else 0)
    if both:
        # Open the forelegs, then close them around the cursor tip.
        spread=[6,10,18,13,6,7,10,6][i]
        wx=56+spread
        wy=[77,70,62,71,78,77,74,77][i]
        second=(56-spread,wy-[0,0,1,1,0,2,1,0][i])
        foreleg(im,(x-10,58),second,(-2,2),True)
        mitt(im,*second,True,i in (2,3,4))
    if high: 
        foreleg(im,(x+15,56),(wx,wy),(5,4))
    face(im,head,hd,int(not both and i in (2,3,4,5)), '',
         2 if i in (1,2,5) else 0,0 if both else 1,2 if high else -1 if low else 0)
    if bow: bowtie(bow,im,head-1,hd+20,dip//2-1)
    if not high:
        origin=(x+11,60 if both else 58)
        foreleg(im,origin,(wx,wy),(1,4 if not low else 1))
    mitt(im,wx,wy,False,i in (1,2,3,4,5))
def reaction(im,kind,i,bow):
    if kind=='hunt':
        # Plant the paws, lower the chest and rock her weight between the hind feet.
        hx=[43,41,37,46,36,45,38,44][i]
        hy=[55,58,52,56,51,55,52,49][i]
        sx=[62,63,65,65,65,65,64,69][i]
        sy=[56,61,65,65,65,65,63,53][i]
        tx=[15,16,22,14,23,14,24,16][i]
        ty=[49,36,23,31,20,29,22,41][i]
        tail(im,((hx,hy),(hx-15,hy+2),(13,ty+13),(tx,ty)),.94)
        limb(im,hx+3,hy+4,47,76,True,True)
        limb(im,sx+5,sy+4,86,76,False,True)
        torso(im,(hx,hy),(sx,sy))
        # Fold the near knee into the flank without moving the foot.
        q=Pen(hx,hy)
        q.ell(V,-1,6,12,12)
        q.ell(W,-1,5,12,11)
        q.ell(F,0,5,10,9)
        q.ell(H,-2,3,5,4)
        q.line(W,-9,7,-6,10)
        limb(im,hx-3,hy+5,34,78,True,False)
        put(im,q.im)
        limb(im,sx-3,sy+5,69,78,False,False)
        paw(im,87,77,True)
        paw(im,69,78)
        hd=[40,47,52,53,52,53,51,40][i]
        head=[67,71,74,74,74,74,72,77][i]
        bib(im,head-5,hd+11,.55,1)
        face(im,head,hd,1,'',[1,2,4,2,4,2,5,1][i],1,1)
        if bow: bowtie(bow,im,head+2,hd+17,-5,1)
        return

    x=56
    if kind=='caught':
        # Draw the paws to her cheeks, then tuck them in around the prize.
        bounce=[1,-2,-5,-4,-2,-3,0,1][i]
        ty=[54,45,34,27,28,35,45,54][i]
        tail(im,((47,66),(26,76),(12,ty+13),(17,ty)))
        sitting(im,x,bounce,'both')
        face(im,x,34+bounce,0,'joy',2 if i in (1,4) else 0)
        if bow: bowtie(bow,im,x,54+bounce,-3)
        span=[14,12,8,6,6,6,9,13][i]
        height=[69,60,55,56,57,56,62,71][i]
        for side in [-1,1]:
            wrist=(x+span*side,height)
            foreleg(im,(x+15*side,65+bounce),wrist,(4*side,2))
            if i in (0,1,6,7):
                mitt(im,*wrist,False,True)
            else:
                p=Pen(*wrist,side)
                p.ell(V,0,0,6,6)
                p.ell(F,0,-1,6,5)
                p.ell(H,-2,-2,2,2)
                p.line(A,-5,-2,-3,-2)
                p.line(A,-5,1,-3,1)
                put(im,p.ink(D))
        if 1<=i<=6:
            heart(im,90+i,39-4*i,[0,.45,.75,1,1,.9,.62,0][i])
            star(im,22,26-i,2 if i in (2,3,4) else 1)
            if i>=3: star(im,87,38-i,1)

    if kind=='miss':
        # A startled dip, turning one ear outward and cocking the head.
        offset=[0,-3,-4,2,6,6,4,0][i]
        drop=[2,3,0,-1,0,1,1,0][i]
        ear=[0,4,0,3,8,5,7,0][i]
        ty=[58,47,41,43,53,56,53,57][i]
        tail(im,((47,67),(26,75),(11,ty+10),(17,ty)))
        sitting(im,x,drop)
        cx,cy=x+offset,34+drop
        head=empty()
        face(head,cx,cy,0,'',ear,[0,-1,-1,0,1,1,0,0][i],int(i in (3,4,5)))
        # Roll the ear line toward the turned head, leaving the eye cells untouched.
        tilt=[0,-1,-1,1,2,2,1,0][i]
        if tilt:
            for row in range(cy-27,cy-5):
                shift=round(tilt*(cy-row-5)/9)
                if shift:
                    band=head.crop((0,row,112,row+1))
                    head.paste((0,0,0,0),(0,row,112,row+1))
                    head.paste(band,(shift,row))
        put(im,head)
        if i in (2,3,4,5,6):
            mouth=Pen(cx,cy+9-int(i in (3,4,5)))
            mouth.ell(H,0,0,5,2)
            mouth.ell(D,0,1,1,2)
            mouth.dot(P,0,2)
            put(im,mouth.im)
        if bow: bowtie(bow,im,x+offset//2,55+drop,-1)
        if 1<=i<=6:
            # A stepped, high-contrast question mark, with its own little bounce.
            q=Pen(95,[0,19,12,8,10,9,8,0][i],1,1)
            q.poly(D,-5,3,-2,0,3,0,6,3,6,6,2,10,2,12,-1,12,-1,8,3,5,3,4,2,3,-1,3,-2,5,-5,5)
            q.line('#ffce79',-4,4,-4,3,-2,1,3,1,5,3,5,5,1,9,1,11,w=2)
            q.ell(D,0,16,2,2)
            q.ell('#ffce79',0,16,1,1)
            put(im,q.ink(H))

def nap_art(im,kind,i,bow):
    waking=kind=='wake'
    # Lift the head first on waking. At bedtime she yawns, eases her weight
    # onto the haunches, then tucks her nose over the soft end of her tail.
    stage=7-i if waking else i
    hx=([52,52,53,55,60,66,71,72] if not waking else [52,52,53,56,60,65,70,72])[stage]
    hy=([34,32,31,36,43,50,56,59] if not waking else [34,31,33,36,41,45,53,59])[stage]
    lids='' if waking else ['half','closed','closed','closed','half','closed','closed','closed'][stage]
    flick=[0,1,1,2,1,0,2,4][stage] if waking else [0,1,2,0,3,2,1,0][stage]
    if stage < 4:
        tip=[97,95,88,79][stage]
        tail(im,((62,68),(82,72),(tip-3,70),(tip,[54,49,60,69][stage])),[1,.98,.83,.66][stage])
        sitting(im,52,[0,-1,0,2][stage])
        face(im,hx,hy,0,lids,flick,0,1 if stage in (1,2,3) else 0)
        if bow: bowtie(bow,im,hx-1,hy+21,-int(stage==3))
        if not waking and stage in (1,2,3):
            q=Pen(hx,hy+10)
            size=[0,2,4,2][stage]
            q.ell(H,0,0,5,5)
            q.ell(D,0,0,size-1,size)
            q.ell(R,0,1,size-1,size-1)
            q.ell(B,0,size-1,max(1,size-2),1)
            q.dot(J,-1,size-1)
            q.poly(P,-1,-6,1,-6,0,-4)
            put(im,q.im)
        return
    # Slide the chest down between the forepaws. The plume sweeps around
    # the haunch before wrapping across the front.
    if stage==4:
        q=Pen()
        q.ell(V,48,62,28,19)
        q.ell(W,48,60,27,19)
        q.ell(L,41,53,18,14)
        q.ell(A,38,52,14,11)
        q.ell(F,41,66,20,13)
        q.ell(H,39,65,15,9)
        put(im,q.ink())
    else:
        curled_body(im,0)
    shift=[0,0,0,0,0,7,11,13][stage]
    paw(im,71+shift,78)
    paw(im,58+shift,78)
    if stage<=5: bib(im,hx-5,hy+12,.74 if stage==4 else .64,1)
    if bow: bowtie(bow,im,[0,0,0,0,57,56,52,50][stage],min(66,hy+19),-1)
    face(im,hx,hy,0,lids,flick,0,1)
    points=[((35,59),(24,50),(10,68),(28,73)),
            ((27,56),(5,68),(31,77),(45,72)),
            ((26,56),(1,77),(48,77),(56,73)),
            ((26,56),(2,79),(53,76),(61,73))][stage-4]
    tail(im,points,[.9,1,1.02,1.03][stage-4],True)


def biscuit_paw(im,x,y,s,pressure):
    # The wrist rolls back to show the toes on the upstroke. On contact
    # the pads turn under, the paw spreads and its bottom flattens.
    q=Pen(x,y,s)
    radius=6+max(0,pressure)
    h=6-max(0,pressure)
    q.ell(V,0,0,radius,h)
    q.ell(F,0,-1,radius,h-1)
    q.ell(H,1,-2,radius-2,h-2)
    if pressure<0:
        for dx,dy in [(-4,0),(-1,-1),(2,-1),(4,0)]:
            q.ell(P,dx,dy,1)
            q.dot(J,dx,dy-1)
        q.ell(P,0,3,3,1)
        q.line(B,-1,2,1,2)
    else:
        for dx in (-2-pressure//2,2+pressure//2):
            q.line(A,dx,h-3,dx,h-1)
        if pressure==2:
            q.line(V,-6,3,6,3)
            for dx in (-3,3): q.line(M,dx,2,dx,3)
    put(im,q.ink())

def biscuits(im,i,bow):
    # Two weight transfers per cycle. Keep the rear paws planted and let
    # the chin and tail counterbalance the pressing shoulder.
    lean=[0,-2,-3,-2,0,2,3,2][i]
    bounce=[0,1,3,2][i%4]
    tip=[55,54,53,53,55,56,57,56][i]
    tail(im,((62,68),(83,73),(94-lean,70),(97-lean,tip)))
    sitting(im,52,bounce,'both')
    hx=52+lean
    hy=34+bounce
    bib(im,hx,hy+15,.78)
    face(im,hx,hy,0,'joy',1 if i in (2,3) else 0)
    if bow: bowtie(bow,im,hx,hy+20,-1)
    for s in (-1,1):
        j=i if s==-1 else (i+4)%8
        px=52+s*[10,11,12,12,10,10,11,11][j]
        py=[75,77,78,78,76,71,65,67][j]
        # The elbows stay out, even when the wrists flex under the ruff.
        foreleg(im,(hx+15*s,58+bounce),(px,py),(2*s,0))
        biscuit_paw(im,px,py,s,[0,1,2,2,0,0,-1,-1][j])

def loaf_body(im,progress,breath=0):
    # Fold the legs underneath. The haunch settles into a low, wide
    # silhouette with a flat base and silver saddle behind the ruff.
    hip=round(57+11*progress)
    top=round(40+3*progress)+breath
    width=round(20+8*progress)
    left=round(24-11*progress)
    q=Pen()
    q.d.rounded_rectangle((left,top+8,hip+width,82),radius=15,fill=V)
    q.ell(V,hip,top+18,width,18)
    q.ell(W,hip,top+17,width-1,17)
    q.ell(F,hip-2,top+16,width-1,16)
    q.poly(W,hip+width-8,top+6,hip+width-2,top+10,hip+width-4,top+10,
           hip+width+1,top+17,hip+width-1,top+16,hip+width+1,top+22,hip+width-7,top+19)
    q.ell(L,hip,top+11,width-4,11)
    q.ell(A,hip-3,top+10,width-6,9)
    q.ell(C,hip-1,top+6,width-10,4)
    q.ell(M,hip+5,top+13,width-11,8)
    q.ell(L,hip+3,top+11,width-11,7)
    q.poly(L,hip+9,top+7,hip+width-5,top+12,hip+width-9,top+12,
           hip+width-4,top+17,hip+width-15,top+14)
    q.line(W,hip-3,top+4,hip+3,top+4,hip+6,top+5)
    q.d.rounded_rectangle((left+1,top+14,hip+width-1,80),radius=12,fill=W)
    q.d.rounded_rectangle((left+2,top+13,hip+width-4,78),radius=11,fill=F)
    q.poly(V,hip+width-3,65,hip+width-1,70,hip+width,69,hip+width-3,76,
           hip+width-12,80,hip+width-6,74,hip+width-10,75)
    q.poly(W,hip+width-5,65,hip+width-3,69,hip+width-2,68,hip+width-6,74,
           hip+width-11,75,hip+width-9,71)
    q.line(W,hip-4,76,hip+3,76,hip+7,74)
    put(im,q.ink())

def tucked_tail(im,tip,dy=0):
    tail(im,((89,59),(105,72),(91,75),(tip,72+dy)),.95,True)

def tuck(im,i,bow,rising=False):
    # Shift back, tuck one paw at a time, then lower the chin.
    if i==0:
        sit(im,'sit',0,bow)
        return
    p=[0,.07,.19,.4,.65,.85,1,1][i]
    hx=[52,52,51,49,46,43,41,41][i]
    hy=([34,32,34,38,42,45,46,47] if rising else [34,35,37,40,43,46,48,47])[i]
    tx=[98,98,99,100,100,99,97,96][i]
    ty=[57,59,62,65,68,70,71,71][i]
    if i<5: tail(im,((62,68),(81,72),(95,73),(tx,ty)),1-.22*p)
    loaf_body(im,p)
    if i>=5: tucked_tail(im,[94,84,76][i-5],-1 if i==5 else 0)
    if i<6:
        paw(im,hx-6+max(0,i-2),[78,78,78,77,75,72][i])
    if i<5:
        paw(im,hx+6-max(0,i-1),[78,78,76,74,70][i])
    bib(im,hx,hy+15,.9-.22*p)
    lids='' if rising else ['','','half','closed','closed','half','',''][i]
    face(im,hx,hy,0,lids,int(i in (3,4)))
    if bow: bowtie(bow,im,hx,hy+20,-round(p*3))

def loaf(im,i,bow):
    b=[0,-1,-2,-2,-1,0,1,1][i]
    loaf_body(im,1,b)
    tucked_tail(im,76,[0,0,0,-1,-3,-1,0,0][i])
    hy=47+b
    bib(im,41,hy+15,.68-b*.026)
    face(im,41,hy,0,'closed' if i==5 else '',[0,0,0,0,1,3,0,0][i])
    if bow: bowtie(bow,im,41,hy+20,-3)

def groom(im,i,bow):
    # Draw one wrist in to lick it, then sweep it over the ear and
    # down the cheek. The other forepaw stays planted throughout the loop.
    hx=[52,53,54,54,51,50,51,52][i]
    hy=[34,36,39,37,34,34,35,34][i]
    tx=[98,97,95,94,95,96,98,98][i]
    ty=[57,58,60,59,54,51,52,55][i]
    tail(im,((62,68),(82,72),(tx-3,72),(tx,ty)))
    sitting(im,52,(hy-34)//2,lift=i!=0)
    turn=1 if i in (1,2,3) else 0
    lids='' if i in (0,7) else 'half' if i==1 else 'closed'
    face(im,hx,hy,turn,lids,2 if i in (4,5) else 0)
    if bow: bowtie(bow,im,52,55+(hy-34)//2,-turn)
    if not i: return
    px=[58,62,61,70,65,69,67,61][i]
    py=[78,58,58,45,29,39,52,68][i]
    foreleg(im,(67,64),(px,py),([0,5,5,5,7,6,4,2][i],2))
    p=Pen(px,py)
    p.ell(V,0,0,6,7)
    p.ell(F,0,-1,6,6)
    p.ell(H,-1,-2,4,4)
    for x in (-2,2): p.line(L,x,-6,x,-4)
    put(im,p.ink())
    if i in (1,2,3):
        q=Pen(hx+7,hy+10)
        length=[0,3,5,1][i]
        q.line(R,0,0,0,length,w=5)
        q.ell(R,0,length,2,2)
        q.line(P,0,1,0,length,w=3)
        q.ell(B,0,length,1,1)
        q.dot(J,-1,length-1)
        put(im,q.im)
    if i in (5,6,7): star(im,85,[0,0,0,0,0,32,27,23][i],3 if i==6 else 1)

def tilt(im,i,bow):
    # Roll the head about the neck. The eye centers travel with the skull,
    # but the round sockets keep their native shape for gaze tracking.
    angle=[0,5,14,22,22,18,8,0][i]
    cx=[52,54,56,58,58,57,54,52][i]
    cy=[34,33,34,36,36,35,34,34][i]
    flick=[0,3,0,0,6,0,1,0][i]
    ty=[57,54,49,44,43,48,53,57][i]
    tail(im,((62,68),(82,72),(95,72),(98-angle//4,ty)))
    sitting(im,52,(cy-34)//2)
    head=empty()
    face(head,cx,cy,blink=None,flick=flick)
    put(im,head.rotate(-angle,center=(cx+.5,cy+.5)))
    a=angle*pi/180
    for s in (-1,1):
        x=cx+round(9*s*cos(a)-sin(a))
        y=cy+round(9*s*sin(a)+cos(a))
        eye(im,x,y,s,'',0,0)
    if bow:
        ribbon=empty()
        bx,by=52+angle//9,55+(cy-34)//2
        bowtie(bow,ribbon,bx,by,-int(angle>10))
        put(im,ribbon.rotate(-angle/3,center=(bx+.5,by+.5)))

def meow(im,i,bow):
    # The mouth follows the sound: a closed "m", a narrow "ee", a wide "a",
    # then a small round "ow". Her chin lifts with it and settles in a smile.
    b=[0,-1,-2,-3,-3,-2,-1,0][i]
    tail(im,((62,68),(82,72),([95,96,97,98,98,97,96,95][i],72),([98,99,100,101,101,100,99,98][i],[57,55,52,50,50,52,55,57][i])))
    sitting(im,52,[0,0,-1,-1,-1,-1,0,0][i])
    face(im,52,34+b,0,'',[0,1,2,3,2,1,0,0][i],0,int(0<i<7))
    if bow: bowtie(bow,im,52,55+[0,0,-1,-1,-1,-1,0,0][i],[0,0,-1,-1,-1,-1,0,0][i])
    wide,tall=[(0,0),(3,1),(4,2),(4,4),(3,4),(2,3),(1,2),(0,0)][i]
    if tall:
        q=Pen(52,42+b)
        q.ell(H,0,0,6,4)
        # The nose stays put while the jaw drops below it.
        q.poly(R,-2,-4,-1,-5,1,-5,2,-4,0,-2)
        q.line(P,-1,-4,1,-4)
        q.dot(B,-1,-5)
        q.line(D,0,-2,0,0)
        q.line(D,-wide-1,-1,-wide,0,wide,0,wide+1,-1) if wide>2 else None
        q.ell(D,0,tall//2+1,wide,tall//2+1)
        if wide>1:
            q.ell(R,0,tall//2+1,wide-1,max(1,tall//2))
            if tall>2: q.ell(P,0,tall+1,max(1,wide-2),1)
            if tall>3: q.line(B,-1,tall,1,tall)
        put(im,q.im)
    if 2<=i<=5:
        # Two little call marks beside her cheek keep their shape when mirrored.
        reach=[0,0,0,1,2,3][i]
        for (x0,y0),(x1,y1) in (((-1,0),(2,-3)),((1,4),(5,3))):
            q=Pen(81+reach,32+b)
            q.line('#e89748',x0,y0,x1,y1)
            put(im,q.ink(H))

def nuzzle(im,x,y,lean,lids,up=0):
    # Lean her head into your hand. Whole rows slide, further towards the ears,
    # so the outline stays crisp. Only tracked eyes need an upright head.
    head=empty()
    face(head,x,y,0,lids,up=up,glow=1)
    for row in range(SIZE[1]):
        slide=round(lean*max(0,min(1,(y+18-row)/36)))
        strip=head.crop((0,row,SIZE[0],row+1))
        im.alpha_composite(ImageChops.offset(strip,-slide,0),(0,row))

def purr(im,i,bow):
    # One loop is one breath of the purr. Her chest fills with the louder half
    # and settles with the quieter one, and her head follows a moment later.
    beat=i*pi/4
    b=[0,-1,-1,-1,0,0,1,1][i]
    tail(im,((62,68),(82,72),(92+3*cos(beat),72-sin(beat)),(95+3*cos(beat),57-4*sin(beat))))
    sitting(im,52,b)
    nuzzle(im,51,[35,35,34,34,34,35,35,35][i],[1,1,1,2,2,2,1,1][i],'bliss',-int(i>5))
    if bow: bowtie(bow,im,52,55+b)

def slow_blink(im,i,bow):
    # As the purr fades she looks up, closes her eyes once more and opens them.
    # Cats save a slow blink for someone they trust.
    lids=['bliss','drowsy','dreamy','drowsy','bliss','drowsy','dreamy',''][i]
    b=-int(i in (2,3))
    tail(im,((62,68),(82,72),(95,72),([98,98,97,97,97,98,98,98][i],[57,56,55,55,55,56,57,57][i])))
    sitting(im,52,b)
    nuzzle(im,51+int(i>5),[35,35,34,34,35,35,34,34][i],int(i<6),lids)
    if bow: bowtie(bow,im,52,55+b)

def grip(im,x,y,far):
    # Show the toes curling over the edge on the outside of each wrist.
    q=Pen(x,y)
    q.ell(S if far else V,0,0,6,6)
    q.ell(W if far else F,0,-1,6,5)
    q.ell(V if far else H,1,-2,4,3)
    for dy in [-2,1]:
        q.line(M if far else L,2,dy,5,dy)
        q.dot(W if far else H,4,dy+1)
    q.line(W if far else H,1,-4,4,-4)
    put(im,q.ink(D if far else K))

def climb(im,i,bow):
    # Each paw holds the edge at x=104 for five cels, then rolls back
    # and reaches up. A planted paw drops six pixels per climbing step.
    hx=[64,65,67,66,65,66,68,67][i]
    hy=[33,31,30,32,33,31,30,32][i]
    hip=(hx-4,[61,60,61,62,61,60,61,62][i])
    shoulder=(hx+11,hy+16)
    tail(im,(hip,(37,78),(12,61+3*cos(i*pi/4)),(16+3*sin(i*pi/4),38+6*cos(i*pi/4))))
    for far in (True,False):
        j=(i+4*far)%8
        k=(j+4)%8
        # Push with the rear leg opposite the leading front paw.
        foot=([100,100,100,100,100,95,87,93][k],[52,58,64,70,76,77,66,53][k])
        foreleg(im,(hip[0]+7,hip[1]-3),foot,(-3,8),far)
        grip(im,*foot,far)
        if not far:
            q=Pen(*hip)
            q.ell(G,6,1,14,12)
            q.ell(W,5,2,15,12)
            q.ell(F,7,1,12,10)
            q.ell(H,8,0,8,6)
            q.poly(W,-7,2,-1,7,-3,8,5,13,-5,10)
            q.line(V,11,9,14,7,15,5)
            q.line(W,6,8,8,9)
            put(im,q.im)
        wrist=([100,100,100,100,100,95,91,94][j],[12,18,24,30,36,37,26,13][j])
        foreleg(im,shoulder,wrist,(6,9),far)
        if far:
            grip(im,*wrist,far)
            torso(im,hip,shoulder)
            bib(im,hx,hy+14,.68,1)
        else:
            face(im,hx,hy,1,'',[0,1,2,1,0,0,1,0][i],1,2)
            if bow: bowtie(bow,im,hx+1,hy+19,[-2,-1,0,-1][i%4],1)
            grip(im,*wrist,far)

def perch(im,i,bow):
    # Keep the haunches on the sill at y=75. Let the two wrists drop
    # across the lip independently while she leans down for a closer look.
    b=[0,-1,-2,-1,0,2,2,1][i]
    dx=[0,0,0,1,2,2,1,0][i]
    tx=[96,94,91,93,96,98,99,98][i]
    ty=[49,42,38,40,49,54,57,54][i]
    tail(im,((64,62),(85,68),(95,62),(tx,ty)))
    q=Pen(52,0)
    q.d.rounded_rectangle((25,46,79,73),10,V)
    q.d.rounded_rectangle((26,46,78,71),10,W)
    for s in (-1,1):
        p=Pen(52,0,s)
        p.poly(V,10,49,22,47,26,51,25,51,29,57,27,56,29,63,26,62,26,65,15,66)
        p.poly(W,10,50,20,48,25,51,22,51,27,55,25,54,27,61,26,60,24,66,15,66)
        p.ell(F,19,62,6,8)
        p.poly(A,15,49,23,50,26,54,23,53,24,57,19,54)
        p.line(H,23,64,21,67,18,68)
        put(q.im,p.im)
    put(im,q.ink())
    for s in (-1,1):
        j=(i+4*int(s==1))%8
        px=52+s*12
        py=[78,78,77,76,76,77,78,79][j]
        p=Pen(px,py,s)
        p.ell(V,1,-8,6,12)
        p.ell(F,1,-9,5,11)
        p.ell(V,0,0,6,6)
        p.ell(F,0,-1,6,5)
        p.ell(H,0,-2,4,4)
        p.line(L,-2,2,-2,5)
        p.line(L,2,2,2,5)
        p.line(H,3,-6,4,-9)
        put(im,p.ink())
    bib(im,52+dx,49+b,.78)
    face(im,52+dx,33+b,0,'closed' if i==6 else '',[0,0,3,1,0,0,0,0][i],0,-int(i in (4,5)))
    if bow: bowtie(bow,im,52+dx,54+b,-2)

def stamp(im,piece,dx,dy):
    # Shift a whole tile. Nothing wraps round to the other side.
    moved=empty()
    moved.paste(piece,(dx,dy))
    put(im,moved)

def glance(im,across,up=0):
    # A look that's part of the drawing, instead of following the cursor.
    for x,y,side,_ in eyes_in_frame: im.alpha_composite(iris(across,up,side),(x,y))
    eyes_in_frame.clear()

def rolled_head(im,x,y,angle=180,lids='joy',ears=5,across=0,up=0):
    # Turn her head counterclockwise about its middle. Quarter turns keep
    # every pixel. At 180 degrees her crown rests on the floor.
    head=empty()
    face(head,56,44,0,lids,ears=ears)
    glance(head,across,up)
    quarter={90:Image.Transpose.ROTATE_90,180:Image.Transpose.ROTATE_180}.get(angle)
    if angle==180: head=head.transpose(quarter)
    else: head=head.rotate(angle,center=(55.5,43.5))
    stamp(im,head,x-55,y-43)

def belly_body(im,b,legs,far):
    # Four paws in the air, from just behind her chin to the hind feet.
    # legs gives each paw's position, so every one can paddle on its own.
    roots=((64,60),(84,63)) if far else ((58,61),(78,65))
    for (ax,ay),(px,py),bend in zip(roots,legs,((2,0),(3,-2)) if far else ((-1,0),(-2,0))):
        foreleg(im,(ax,ay+b),(px,py+b),bend,far)
        if not far:
            root=Pen(ax,ay+b)
            root.ell(F,0,1,9,7)
            put(im,root.im)
        mitt(im,px,py-1+b,far)
    if not far: return
    q=Pen(0,b)
    q.poly(V,38,58,46,52,56,50,68,51,78,52,87,57,92,65,92,74,87,80,80,82,44,82,37,75)
    q.poly(W,39,58,47,53,56,51,68,52,78,53,86,58,90,65,90,72,84,77,44,78,38,72)
    q.ell(F,66,64,24,11)
    q.ell(H,64,60,19,7)
    coat=Pen(0,b)
    coat.poly(L,36,74,44,78,50,76,56,79,62,76,69,79,75,76,81,78,87,74,95,70,95,84,36,84)
    coat.poly(M,36,78,48,81,60,79,72,81,82,79,95,75,95,84,36,84)
    coat.clipped(q)
    q.poly(F,52,53,56,49,58,52,62,48,64,52,69,48,71,52,76,49,78,53,82,51,82,56,60,58)
    put(im,q.ink())

def belly_fluff(im,b):
    q=Pen(0,b)
    for x,y in ((69,66),(75,69),(81,65),(86,70)): q.line(W,x,y,x+2,y+3,x+4,y)
    q.line(V,70,72,73,74)
    put(im,q.im)

def belly_up(im,i,bow):
    # Wriggle on her back, each paw paddling a beat behind the one before.
    beat=i*pi/4
    b=[0,-1,-1,0,0,-1,-1,0][i]
    kick=[(round(2*sin(beat+k*pi/2)),round(2*cos(beat+k*pi/2))) for k in range(4)]
    tail(im,((84,73),(93,81),(101,74),(95+2*cos(beat),60+3*sin(beat))),.86)
    belly_body(im,b,((66+kick[0][0],45+kick[0][1]),(89+kick[1][0],49+kick[1][1])),True)
    belly_body(im,b,((54+kick[2][0],47+kick[2][1]),(77+kick[3][0],50+kick[3][1])),False)
    belly_fluff(im,b)
    rolled_head(im,33+[0,1,2,1,0,-1,-2,-1][i],57+b//2,180,'joy')
    if bow: bowtie(bow,im,61,60+b)

def flop(im,i,bow,rising=False):
    # Lean over, drop onto one shoulder and roll the rest of the way.
    if i==0:
        sit(im,'sit',0,bow)
        return
    if i==1:
        tail(im,((62,68),(82,72),(95,72),(99,55)))
        sitting(im,51,1)
        rolled_head(im,48,37,14,'',2,-1,-1)
        if bow: bowtie(bow,im,50,56)
        return
    if i==2:
        tail(im,((64,68),(84,72),(96,72),(100,58)))
        loaf_body(im,.45)
        paw(im,60,78)
        paw(im,46,78)
        bib(im,47,56,.8)
        rolled_head(im,42,45,42,'closed',3)
        if bow: bowtie(bow,im,51,58,-1)
        return
    if i==3:
        # On her side, with her back to the wall and both near paws out front.
        tail(im,((82,72),(92,80),(101,73),(97,60)),.86)
        body=empty()
        loaf_body(body,.5)
        stamp(im,body,11,3)
        for (ax,ay),(px,py) in (((60,66),(68,75)),((80,68),(89,75))):
            foreleg(im,(ax,ay),(px,py),(1,-1))
            mitt(im,px,py-1)
        bib(im,53,57,.72)
        rolled_head(im,38,53,90,'closed',4)
        if bow: bowtie(bow,im,57,60,-1)
        return
    drop={4:9,5:2,6:-2,7:0}[i]
    b={4:0,5:1,6:-1,7:0}[i]
    tail(im,((84,73),(93,81),(101,74),(97,60)),.86)
    belly_body(im,b,((66,45+drop),(89+drop//3,49+drop)),True)
    belly_body(im,b,((54+drop//3,47+drop),(77,50+drop)),False)
    belly_fluff(im,b)
    if i==4: rolled_head(im,36,53,135,'closed',7)
    else: rolled_head(im,33,57+b,180,'' if i>5 or rising else 'joy')
    if bow: bowtie(bow,im,61,60+b)

def yarn_ball(im,x,y,turn,slack):
    # A ball of coral wool, unwinding from a loose end on the floor. The
    # strands turn with it as it rolls.
    loose=Pen()
    end=13
    points=[(end+k*(x-end)/6,81-round(slack*sin(k*pi/3)) if 0<k<6 else 81) for k in range(7)]
    loose.line(P,*[v for point in points for v in point])
    put(im,loose.ink(R))
    q=Pen(x,y)
    q.ell(R,0,0,7,7)
    q.ell(P,0,-1,6,6)
    strands=Pen(x,y)
    c,s=cos(turn*pi/6),sin(turn*pi/6)
    for away,ink in ((-5,R),(-3,B),(-1,R),(2,B),(4,R)):
        strands.line(ink,-8*c-away*s,-8*s+away*c,8*c-away*s,8*s+away*c)
    for away,ink in ((-4,J),(0,B),(3,R)):
        strands.line(ink,away*c,away*s,away*c-8*s,away*s+8*c)
    strands.clipped(q)
    q.dot(H,-3,-4)
    put(im,q.ink(D))

def yarn(im,i,bow):
    # Pat a ball of wool from paw to paw. Her head follows a moment later.
    ball=[37,43,52,61,67,61,52,43][i]
    b=[1,0,0,0,1,0,0,0][i]
    hx=52+[-3,-2,0,2,3,2,0,-2][i]
    hy=36+b
    swish=[0,3,4,2,0,-3,-4,-2][i]
    tail(im,((62,68),(82,72),(94+swish//2,72),(97+swish,[55,53,55,58,60,58,55,54][i])))
    sitting(im,52,b,'both')
    bib(im,52+(hx-52)//2,51+b,.78)
    face(im,hx,hy,0,'',2 if i in (3,4) else 0,0,-1)
    glance(im,[-2,-1,0,1,2,1,0,-1][i],-1)
    if bow: bowtie(bow,im,52+(hx-52)//2,57+b,-1)
    yarn_ball(im,ball,74,(ball-52)/4,[0,1,1,1,0,1,2,1][i])
    for s in (-1,1):
        j=i if s==-1 else (i+4)%8
        # Reach out, tap, follow through, then wait for it to come back.
        px=52+s*[26,17,12,11,11,12,18,25][j]
        py=[71,72,77,78,78,77,69,66][j]
        foreleg(im,(52+15*s,59+b),(px,py),(2*s,0))
        biscuit_paw(im,px,py,s,[0,0,1,1,1,0,-1,-1][j])

def look_around(im,i,bow):
    # Something's over there. No, over there!
    side=[0,-1,-1,-1,1,1,1,0][i]
    rise=[0,0,-1,-2,-1,-2,-2,0][i]
    lean=[0,-2,-4,-4,2,4,4,0][i]
    tail(im,((62,68),(82,72),(94+lean//2,72),([98,100,101,99,96,95,97,98][i],[57,54,51,50,52,50,53,56][i])))
    sitting(im,52,min(0,rise+1))
    if side:
        # Both sides use the same drawing, so she looks equally far each way.
        head=empty()
        x=52+abs(lean)
        face(head,x,34+rise,1,'',[0,0,3,0,0,4,0,0][i],1)
        glance(head,2,int(i in (3,6)))
        if side<0: head=ImageOps.mirror(head); stamp(im,head,-7,0)
        else: put(im,head)
    else: face(im,52,34+rise,0)
    if bow: bowtie(bow,im,52+lean//2,55+min(0,rise+1))

def shake(im,i,bow):
    # A quick shake from nose to ears, with her bell flying the other way.
    side=[0,1,-1,1,-1,1,0,0][i]
    b=[0,1,1,0,0,1,0,0][i]
    tail(im,((62,68),(82,72),(95,72),(98+[0,2,-2,3,-3,2,0,0][i],57+b)))
    sitting(im,52,b)
    head=empty()
    if side: face(head,54,35+b,1,'closed',3,1,0,0,4)
    else: face(head,52,35+b,0,'closed' if i<7 else '',0,0,0,0,2 if i==6 else 0)
    if side<0: head=ImageOps.mirror(head); stamp(im,head,-7,0)
    else: put(im,head)
    if bow: bowtie(bow,im,52-side,55+b,[0,-1,0,-1,0,-1,0,0][i])
    if 1<=i<=5:
        fluff=Pen(52,0)
        for x,y in ((-28-i,[0,21,16,12,10,9][i]),(29+i,[0,17,13,11,10,11][i]),(-23-2*i,[0,11,9,9,11,14][i])): fluff.dot(H,x,y)
        put(im,fluff.ink(S))

def ear_back(im,x,y,side,flick=0):
    # The same ears from behind, with all the pink facing the other way.
    q=Pen(x,y,side,1)
    tip,top=20+flick,-24+abs(flick)
    q.poly(G,7,-11,tip-3,top+1,tip-1,top,tip,top,tip+1,top+2,21,-7,20,-3,15,-6)
    q.poly(M,9,-11,tip-2,top+2,tip,top+1,20,-8,17,-6)
    q.poly(L,13,-11,tip-1,top+4,tip,top+5,19,-9)
    q.line(D,9,-10,18,-8)
    put(im,q.ink())

def from_behind(im,x,y,lean,i):
    # Silver from her crown to her saddle, with the ruff showing at the edges.
    q=Pen(x,0)
    q.ell(V,0,61,23,20)
    for s in (-1,1):
        h=Pen(x,0,s)
        h.ell(V,15,68,11,12)
        h.ell(W,16,67,9,10)
        h.poly(W,14,52,24,54,28,61,25,60,27,67,24,66,24,71,14,66)
        h.ell(F,18,68,5,6)
        h.ell(V,11,79,6,3)
        h.ell(F,11,78,5,3)
        put(q.im,h.im)
    q.ell(L,0,59,17,17)
    q.ell(M,0,57,13,14)
    q.poly(G,-5,44,5,44,4,62,0,70,-4,62)
    q.poly(M,-3,44,3,44,2,60,0,66,-2,60)
    for s in (-1,1): q.line(A,s*15,52,s*16,58,s*14,64)
    put(im,q.ink())
    for s in (-1,1): ear_back(im,x+lean,y,s,2 if (i+s)%3==0 else 0)
    h=Pen(x+lean,y)
    h.ell(L,0,0,20,15)
    h.poly(L,-18,-6,-21,0,-23,1,-21,2,-24,5,-21,5,-22,8,-19,8,-16,11,-8,14,1,15,12,14,19,10,21,8,22,6,24,6,21,2,23,2,20,-1,18,-7)
    for s in (-1,1):
        r=Pen(x+lean,y,s)
        r.poly(V,16,-3,22,-2,24,0,23,1,27,5,24,5,27,9,23,9,24,12,20,11,21,14,15,13,12,10)
        r.poly(W,17,0,21,0,25,4,21,4,24,8,20,8,21,11,16,10,14,6)
        put(h.im,r.im)
    h.ell(M,0,-2,17,12)
    h.poly(G,-7,-13,-3,-15,3,-15,7,-13,5,-4,0,2,-5,-4)
    h.poly(M,-3,-14,3,-14,2,-6,0,-2,-2,-6)
    h.line(A,-14,-6,-10,-10)
    h.line(A,10,-10,14,-6)
    h.poly(V,-14,11,-9,13,-7,16,-3,13,0,17,3,13,7,16,9,13,14,11,9,9,-9,9)
    put(im,h.ink())

def chasing(im,i,bow):
    # Seen from the side, bent so far round that her tail is just out of reach.
    near=i%2
    tail(im,((40,55),(20,58),([13,16][near],42),([17,21][near],29)))
    limb(im,45,60,40+6*near,77,True,True)
    limb(im,66,60,78-5*near,76,False,True)
    torso(im,(41,56),(62,57))
    limb(im,38,61,31+7*near,78,True,False)
    limb(im,60,62,66+6*near,78,False,False)
    bib(im,70,54,.6,1)
    face(im,74,43,1,'joy' if near else '',3,1)
    eyes_in_frame.clear()
    if bow: bowtie(bow,im,75,60,-3,1)

def spin(im,i,bow):
    # One full turn after her own tail, an eighth at a time.
    layer=empty()
    if i in (1,5): chasing(layer,i//4,bow)
    elif i in (0,6):
        tail(layer,((46,68),(26,74),(12,66),(13,50)))
        sitting(layer,54,2)
        face(layer,61,39,1,'',3,1)
        glance(layer,2,-1)
        if bow: bowtie(bow,layer,58,58,-1,1)
    elif i in (2,3,4):
        lean={2:6,3:0,4:6}[i]
        from_behind(layer,54,39,lean,i)
        # Her tail is nearest to us now, and swings across as she turns.
        tail(layer,((54,69),(45,79),(25,77),(22,52)) if i!=3 else ((54,69),(62,79),(84,77),(88,52)),.92)
    else:
        tail(layer,((62,68),(82,74),(96,70),(97,54)))
        sitting(layer,52,2)
        face(layer,52,38,0,'')
        glance(layer,1,-1)
        if bow: bowtie(bow,layer,52,58,-1)
    if i in (4,5,6):
        # Going back the other way. Keep her middle in the same place.
        layer=ImageOps.mirror(layer)
        stamp(im,layer,-5,0)
    else: put(im,layer)

whims={'look': look_around,'shake': shake,'yarn': yarn,'spin': spin,'flop': flop,'belly': belly_up,'righted': lambda im,i,bow: flop(im,7-i,bow,True)}

def window_art(im,kind,i,bow):
    if kind=='climb': climb(im,i,bow)
    else: perch(im,i,bow)

reaction_poses=['hunt','caught','miss']
catch_poses=['swat','reach','scoop','clasp']
poses=['sit','walk','run','leap','sleep','stretch','play','love']+catch_poses+reaction_poses+['doze','wake','knead','tuck','loaf','rise','groom','tilt','climb','perch','meow','purr','blink']+list(whims)
def render(state,i,bow=True,bell=None):
    color='bow' if bow is True else bow
    bell='gold' if bell is True else bell
    bow=Neckwear(color,bell,state,i) if color or bell else None
    eyes_in_frame.clear()
    im=empty()
    if state in ['doze','wake']: nap_art(im,state,i,bow)
    elif state=='knead': biscuits(im,i,bow)
    elif state=='tuck': tuck(im,i,bow)
    elif state=='rise': tuck(im,7-i,bow,True)
    elif state=='loaf': loaf(im,i,bow)
    elif state=='groom': groom(im,i,bow)
    elif state=='tilt': tilt(im,i,bow)
    elif state=='meow': meow(im,i,bow)
    elif state=='purr': purr(im,i,bow)
    elif state=='blink': slow_blink(im,i,bow)
    elif state in whims: whims[state](im,i,bow)
    elif state in ['climb','perch']: window_art(im,state,i,bow)
    elif state in reaction_poses: reaction(im,state,i,bow)
    elif state in catch_poses: catch_cursor(im,state,i,bow)
    elif state=='sleep': snooze(im,i,bow)
    elif state in ['sit','play','love']: sit(im,state,i,bow)
    else: locomotion(im,state,i,bow)
    return im
def export():
    index,tiles,cache={},[],{}
    sheet=Image.new('RGBA',(112*8,88*len(poses)))
    for y,act in enumerate(poses):
        for i in range(8):
            for color,bell in [(c,b) for b in (None,'gold','white') for c in (None,'bow','blue','white')]:
                frame=render(act,i,color,bell)
                stem=f'{act}-{i}'+('-'+color if color else '')+{None:'','gold':'-bell','white':'-whitebell'}[bell]
                index[stem]=track_eyes(frame,act=='hunt',tiles,cache)
                if color=="blue" and bell=="gold": sheet.alpha_composite(frame,(112*i,88*y))
                l,t,r,b=frame.getbbox()
                if l<=0 or t<=0 or r>=112 or b>=88: print('CROP',act,i,l,t,r,b)
                frame.save(FRAMES / (stem+'.png'))
    # Four individual pixel-art menu icons use the same thread and gold as the sprites.
    icons=Image.new('RGBA',(4*32,24))
    for k,color in enumerate(['bow','blue','white',None]):
        tile=empty()
        if color: bowtie(Neckwear(color,None,'sit',0),tile,16,9)
        else: pendant(tile,16,9,0,True)
        icons.alpha_composite(tile.crop((0,0,32,24)),(k*32,0))
    icons.save(HERE/'Accessories.png')
    save_gaze(index,tiles)
    sheet.save(HERE / 'Pocket-Paws.png')
    bg=Image.new('RGBA',sheet.size,'#b2d2df')
    bg.alpha_composite(sheet)
    bg.resize((1344,132*len(poses)),0).save(HERE / 'frames.png')
if __name__=='__main__': export()
