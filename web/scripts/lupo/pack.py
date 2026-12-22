# слои → webp по границе непрозрачных пикселей + координаты в процентах кадра
import json,sys,os
from PIL import Image,ImageDraw,ImageFilter
src=sys.argv[1]; web=os.path.abspath(os.path.join(os.path.dirname(__file__),'..','..')); out=web+'/public/landing/lupo'
os.makedirs(out,exist_ok=True)
h={}
for n in ('h1','h2','h3'):
    if os.path.exists(f'{src}/{n}.json'): h.update(json.load(open(f'{src}/{n}.json')))
c=json.load(open(f'{src}/coin.json')); RES=int(sys.argv[2]); BOX={}
def put(k,f,b):
    t=Image.open(f).convert('RGBA'); x,y=round(b[0]*RES),RES-round(b[3]*RES); bb=t.getchannel('A').point(lambda v:255 if v>6 else 0).getbbox(); t=t.crop(bb); x+=bb[0]; y+=bb[1]
    BOX[k]=[round(v/RES*100,3) for v in (x,y,t.width,t.height)]; t.save(f'{out}/{k}.webp',quality=84,alpha_quality=80,method=6)
for k in('tail','body','head','arm'): put(k,f'{src}/hero-{k}.png',h[k])
put('coin',f'{src}/coin-body.png',c['body'])
b=h.get('eyes') or [0.2145,0.516,0.6385,0.70]; T=[Image.open(f'{src}/eye-{i:02d}.png' if os.path.exists(f'{src}/eye-{i:02d}.png') else f'{src}/eye-07.png').convert('RGBA') for i in range(17)]; w,hh=T[0].size
m=Image.new('L',(w,hh),0); ImageDraw.Draw(m).rounded_rectangle((9,9,w-10,hh-10),24,fill=255); m=m.filter(ImageFilter.GaussianBlur(4))
sheet=Image.new('RGBA',(w,hh*17))
from PIL import ImageChops
for i,t in enumerate(T): t.putalpha(ImageChops.multiply(t.getchannel('A'),m)); sheet.paste(t,(0,i*hh))
sheet.save(f'{out}/eyes.webp',quality=82,alpha_quality=80,method=6)
BOX['eyes']=[round(v/RES*100,3) for v in (round(b[0]*RES),RES-round(b[3]*RES),w,hh)]
g=Image.open(f'{src}/grip.png').convert('RGBA'); g=g.crop(g.getchannel('A').point(lambda v:255 if v>6 else 0).getbbox()); g.resize((280,round(280*g.height/g.width)),Image.LANCZOS).save(f'{out}/grip.webp',quality=84,method=6)
piv=lambda k,x,z:'%.1f%% %.1f%%'%((((x-.12)/4.8+.5)*100-BOX[k][0])/BOX[k][2]*100,((.5-(z+.36)/4.8)*100-BOX[k][1])/BOX[k][3]*100)
P={'tail':piv('tail',.45,-2.1),'arm':piv('arm',-1.22,-1.44),'head':'47.5% 61%'}
q=lambda s:"'"+s+"'"
open(web+'/src/landing/lupoBoxes.ts','w').write("// Where each layer of Lupo sits in his square frame: left, top, width, height in percent. Written by the render script.\nexport const BOX = {\n"+''.join(f"  {k}: {v},\n" for k,v in BOX.items())+"};\nexport const PIVOT = { "+', '.join(f"{k}: {q(v)}" for k,v in P.items())+" };\n")
print(BOX,P); os.system(f'ls -la {out}')
