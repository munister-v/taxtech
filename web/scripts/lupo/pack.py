# Rendered layers → webp for the site and the iPhone app, cropped to their pixels, plus their boxes in Lupo's square frame.
# python3 pack.py <folder with layers> <frame size of the render>
import json,sys,os
from PIL import Image,ImageChops,ImageDraw,ImageFilter
src=sys.argv[1]; RES=int(sys.argv[2]); web=os.path.abspath(os.path.join(os.path.dirname(__file__),'..','..'))
out=web+'/public/landing/lupo'; ios=os.path.join(web,'..','ios','Kopiyka','Resources','Lupo'); WEB=1120
os.makedirs(out,exist_ok=True); os.makedirs(ios,exist_ok=True)
load=lambda n: json.load(open(f'{src}/{n}.json'))
h={}
for n in('hero-head','hero-body','hero-arm','hero-eyes'): h.update(load(n))
h['coin']=load('coin-body')['body']; h['cover']=load('hide-cover')['cover']
FILES={'tail':'hero-tail','body':'hero-body','head':'hero-head','arm':'hero-arm','coin':'coin-body','cover':'hide-cover'}; BOX={}
def save(im,k,scale=1):
    im.save(f'{ios}/lupo-{k}.webp',quality=84,alpha_quality=80,method=6)
    im.resize((round(im.width*WEB/RES*scale),round(im.height*WEB/RES*scale)),Image.LANCZOS).save(f'{out}/{k}.webp',quality=82,alpha_quality=80,method=6)
for k,f in FILES.items():
    t=Image.open(f'{src}/{f}.png').convert('RGBA'); b=h[k]; x,y=round(b[0]*RES),RES-round(b[3]*RES)
    bb=t.getchannel('A').point(lambda v:255 if v>6 else 0).getbbox(); t=t.crop(bb)
    BOX[k]=[round(v/RES*100,3) for v in (x+bb[0],y+bb[1],t.width,t.height)]; save(t,k)
# the eyes: 5×3 gazes, half shut, shut, smiling
N=18; b=h['eyes']; T=[Image.open(f'{src}/eye-{i:02d}.png').convert('RGBA') for i in range(N)]; w,hh=T[0].size; e=RES/960
m=Image.new('L',(w,hh),0); ImageDraw.Draw(m).rounded_rectangle((9*e,9*e,w-10*e,hh-10*e),24*e,fill=255); m=m.filter(ImageFilter.GaussianBlur(4*e))
sheet=Image.new('RGBA',(w,hh*N))
for i,t in enumerate(T): t.putalpha(ImageChops.multiply(t.getchannel('A'),m)); sheet.paste(t,(0,i*hh))
sheet.save(f'{ios}/lupo-eyes.webp',quality=82,alpha_quality=80,method=6)
tw,th=round(w*960/RES),round(hh*960/RES); small=Image.new('RGBA',(tw,th*N))
for i in range(N): small.paste(sheet.crop((0,i*hh,w,(i+1)*hh)).resize((tw,th),Image.LANCZOS),(0,i*th))
small.save(f'{out}/eyes.webp',quality=80,alpha_quality=80,method=6)
BOX['eyes']=[round(v/RES*100,3) for v in (round(b[0]*RES),RES-round(b[3]*RES),w,hh)]
g=Image.open(f'{src}/grip.png').convert('RGBA'); g=g.crop(g.getchannel('A').point(lambda v:255 if v>6 else 0).getbbox()); g=g.resize((300,round(300*g.height/g.width)),Image.LANCZOS)
g.save(f'{out}/grip.webp',quality=84,method=6); g.save(f'{ios}/lupo-grip.webp',quality=84,method=6)
piv=lambda k,x,z:(round((((x-.12)/4.8+.5)*100-BOX[k][0])/BOX[k][2]*100,1),round(((.5-(z+.36)/4.8)*100-BOX[k][1])/BOX[k][3]*100,1))
P={'tail':piv('tail',.45,-2.1),'arm':piv('arm',-1.22,-1.44),'head':(47.5,61)}
open(web+'/src/landing/lupoBoxes.ts','w').write("// Where each layer of Lupo sits in his square frame: left, top, width, height in percent. Written by scripts/lupo/pack.py.\nexport const BOX = {\n"+''.join(f"  {k}: {v},\n" for k,v in BOX.items())+"};\nexport const PIVOT = { "+', '.join(f"{k}: '{x}% {y}%'" for k,(x,y) in P.items())+" };\n")
fr=lambda v:('%.5f'%(v/100)).rstrip('0').rstrip('.')
open(ios+'/LupoBoxes.swift','w').write("import SwiftUI\n\n/// Місце кожного шару Лупо в його квадратному кадрі, у частках. Файл пише web/scripts/lupo/pack.py.\nenum LupoBox {\n"+''.join(f"    static let {k} = CGRect(x: {fr(v[0])}, y: {fr(v[1])}, width: {fr(v[2])}, height: {fr(v[3])})\n" for k,v in BOX.items())+''.join(f"    static let {k}Pivot = UnitPoint(x: {fr(x)}, y: {fr(y)})\n" for k,(x,y) in P.items())+"}\n")
print(BOX,P); os.system(f'du -ch {out}/* | tail -9; du -ch {ios}/* | tail -10')
