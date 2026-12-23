# Rendered layers → webp for the site and the iPhone app, cropped to their pixels, plus their boxes in Lupo's square frame.
# python3 pack.py <folder with the day layers> <folder with the evening layers> <frame size of the render>
# Both sets come from render.py: the evening one is a second render with its own lamps ("light":"dusk"), so it needs no relighting.
import json,sys,os,glob
from PIL import Image,ImageChops,ImageDraw,ImageFilter,ImageOps
SRC={'day':sys.argv[1],'dusk':sys.argv[2]}; RES=int(sys.argv[3]); web=os.path.abspath(os.path.join(os.path.dirname(__file__),'..','..'))
out=web+'/src/landing/lupo'; ios=os.path.join(web,'..','ios','Kopiyka','Resources','Lupo'); WEB,EYES,IOS=1400,1344,1344
APP=('tail','body','head','arm','coin','eyes','cover','grip')   # the evening layers the app uses: coin and arm too, or he stands in the night as a head without a body
os.makedirs(out+'/dusk',exist_ok=True); os.makedirs(ios,exist_ok=True)
load=lambda n: json.load(open(f"{SRC['day']}/{n}.json"))
h=load('hero-head'); h['coin']=load('coin-body')['body']; h['cover']=load('hide-cover')['cover']; h['grin']=load('grin')['grin']
FILES={'tail':'hero-tail','body':'hero-body','head':'hero-head','arm':'hero-arm','coin':'coin-body','cover':'hide-cover'}; BOX={}; P={}
pic=lambda s,f: Image.open(f'{SRC[s]}/{f}.png').convert('RGBA')
solid=lambda im: im.getchannel('A').point(lambda v:255 if v>10 else 0).getbbox()
fit=lambda im,to: im.resize((round(im.width*to/RES),round(im.height*to/RES)),Image.LANCZOS)
def save(im,k,s,q=74,at=WEB):
    fit(im,at).save(f"{out}/{'dusk/' if s=='dusk' else ''}{k}.webp",quality=q,alpha_quality=100,method=6)
    if k!='laugh' and (s=='day' or k in APP): fit(im,IOS).save(f"{ios}/lupo-{'dusk-' if s=='dusk' else ''}{k}.webp",quality=82,alpha_quality=78,method=6)
at=lambda b:(round(b[0]*RES),RES-round(b[3]*RES)); pc=lambda *v:[round(x/RES*100,3) for x in v]
for k,f in FILES.items():
    t={s:pic(s,f) for s in SRC}; bb=[solid(t[s]) for s in SRC]; bb=(min(b[0] for b in bb),min(b[1] for b in bb),max(b[2] for b in bb),max(b[3] for b in bb)); x,y=at(h[k])
    BOX[k]=pc(x+bb[0],y+bb[1],bb[2]-bb[0],bb[3]-bb[1])
    for s in SRC: save(t[s].crop(bb),k,s)
# the eyes: 5×3 gazes, half shut, shut, smiling. Their frame fades into the head
e=RES/960
# Only what differs from the picture below stays in the frames: the fur around the eyes is in the head already, so a sheet is lighter and has no seams.
# One outline for the whole sheet, in a few steps: a mask of its own for every frame weighs more than the drawing.
def changed(T,under):
    k=lambda x:int(x*e)//2*2+1; m=Image.new('L',T[0].size)
    for t in T:
        a,b=(Image.alpha_composite(Image.new('RGBA',t.size,(128,128,128,255)),x).convert('RGB') for x in (t,under)); d=ImageChops.difference(a,b).split(); d=ImageChops.lighter(ImageChops.lighter(d[0],d[1]),d[2]).filter(ImageFilter.GaussianBlur(1.2*e))
        m=ImageChops.lighter(m,d.point(lambda v:255 if v>13 else 0))
    m=m.filter(ImageFilter.MaxFilter(k(5))).filter(ImageFilter.MinFilter(k(17))).filter(ImageFilter.MaxFilter(k(21))); f=ImageOps.expand(m,1,0); ImageDraw.floodfill(f,(0,0),128); m=f.crop((1,1,f.width-1,f.height-1)).point(lambda v:0 if v==128 else 255)
    return m.filter(ImageFilter.GaussianBlur(9*e)).point(lambda v:max(0,min(255,(v-96)*4))).filter(ImageFilter.GaussianBlur(3*e))
steps=lambda a:a.point(lambda v:round(v/17)*17)
def sheet(s,name,n,mask,at_,q,under):
    T=[pic(s,f'{name}-{i:02d}' if name=='eye' else f'{name}-{i}') for i in range(n)]; w,hh=T[0].size; tw,th=round(w*at_/RES),round(hh*at_/RES); W2,H2=round(w*IOS/RES),round(hh*IOS/RES)
    a,b=Image.new('RGBA',(tw,th*n)),Image.new('RGBA',(W2,H2*n)); m=ImageChops.multiply(mask(w,hh),changed(T,under))
    for i,t in enumerate(T):
        t.putalpha(ImageChops.multiply(t.getchannel('A'),m)); a.paste(t.resize((tw,th),Image.LANCZOS),(0,i*th)); b.paste(t.resize((W2,H2),Image.LANCZOS),(0,i*H2))
    for x in (a,b): x.putalpha(steps(x.getchannel('A')))
    k='eyes' if name=='eye' else name; a.save(f"{out}/{'dusk/' if s=='dusk' else ''}{k}.webp",quality=q,alpha_quality=100,method=6)
    if s=='day' or k in APP: b.save(f"{ios}/lupo-{'dusk-' if s=='dusk' else ''}{k}.webp",quality=q,alpha_quality=100,method=6)
    return T
def m_eye(w,hh): m=Image.new('L',(w,hh),0); ImageDraw.Draw(m).rounded_rectangle((9*e,9*e,w-10*e,hh-10*e),24*e,fill=255); return m.filter(ImageFilter.GaussianBlur(4*e))
def m_grin(w,hh): m=Image.new('L',(w,hh),0); ImageDraw.Draw(m).rounded_rectangle((22*e,6*e,w-22*e,hh+60*e),40*e,fill=255); m=m.filter(ImageFilter.GaussianBlur(5*e)); m.paste(0,(0,0,w,1)); return m
for s in SRC:
    face=Image.new('RGBA',(RES,RES)); face.alpha_composite(pic(s,'hero-head'),at(h['head'])); cut=lambda k:face.crop((*at(h[k]),round(h[k][2]*RES),RES-round(h[k][1]*RES)))
    ey=sheet(s,'eye',18,m_eye,EYES,76,cut('eyes')); face.alpha_composite(ey[17],at(h['eyes'])); gr=sheet(s,'grin',3,m_grin,WEB,80,cut('grin'))   # he laughs with his eyes smiling: the mouth lies over them
    if s=='day': joy,open_=ey[17],gr[2]
for k,t in (('eyes',joy),('grin',open_)): BOX[k]=pc(*at(h[k]),*t.size)
# the laughing head in one picture: the landing lights it over the evening one when the payment is through
full=Image.new('RGBA',(RES,RES)); full.alpha_composite(pic('day','hero-head'),at(h['head'])); full.alpha_composite(joy,at(h['eyes'])); full.alpha_composite(open_,at(h['grin']))
bb=solid(full); BOX['laugh']=pc(bb[0],bb[1],bb[2]-bb[0],bb[3]-bb[1]); save(full.crop(bb),'laugh','day')
for s in SRC:   # the paw over the edge of a card has a frame of its own
    g=pic(s,'grip'); g=g.crop(solid(g)); g=g.resize((420,round(420*g.height/g.width)),Image.LANCZOS); g.save(f"{out}/{'dusk/' if s=='dusk' else ''}grip.webp",quality=82,method=6); g.save(f"{ios}/lupo-{'dusk-' if s=='dusk' else ''}grip.webp",quality=84,method=6)
piv=lambda k,x,z:(round((((x-.12)/4.8+.5)*100-BOX[k][0])/BOX[k][2]*100,1),round(((.5-(z+.36)/4.8)*100-BOX[k][1])/BOX[k][3]*100,1))
P={'tail':piv('tail',.45,-2.1),'arm':piv('arm',-1.22,-1.44),'head':(47.5,61)}
open(web+'/src/landing/lupoBoxes.ts','w').write("// Where each layer of Lupo sits in his square frame: left, top, width, height in percent. Written by scripts/lupo/pack.py.\nexport const BOX = {\n"+''.join(f"  {k}: {v},\n" for k,v in BOX.items())+"};\nexport const PIVOT = { "+', '.join(f"{k}: '{x}% {y}%'" for k,(x,y) in P.items())+" };\n")
fr=lambda v:('%.5f'%(v/100)).rstrip('0').rstrip('.')
open(ios+'/LupoBoxes.swift','w').write("import SwiftUI\n\n/// Місце кожного шару Лупо в його квадратному кадрі, у частках. Файл пише web/scripts/lupo/pack.py.\nenum LupoBox {\n"+''.join(f"    static let {k} = CGRect(x: {fr(v[0])}, y: {fr(v[1])}, width: {fr(v[2])}, height: {fr(v[3])})\n" for k,v in BOX.items() if k!='laugh')+''.join(f"    static let {k}Pivot = UnitPoint(x: {fr(x)}, y: {fr(y)})\n" for k,(x,y) in P.items())+"}\n")
print(BOX,P); os.system(f'du -ch {out}/*.webp {out}/dusk/*.webp; du -ch {ios}/*.webp | tail -1')
