# Lupo's wardrobe: render.py with "gear":[…] → webp for the iPhone app (day and evening) and the site, plus where each thing sits in his square frame.
# python3 gear.py <folder with gear-*.png> <frame size of the render>
import json,sys,os
import numpy as np
from PIL import Image
src=sys.argv[1]; RES=int(sys.argv[2]); ios=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','..','ios','Kopiyka','Resources','Lupo'); web=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','src','landing'); WEB,IOS=1400,1344; BOX={}
os.makedirs(web+'/lupo/gear',exist_ok=True)
for k in ('scarf','boater','phones','glasses','bow','medal','chef','wreath'):
    b=json.load(open(f'{src}/gear-{k}.json'))[k]; im=Image.open(f'{src}/gear-{k}.png').convert('RGBA'); x,y=round(b[0]*RES),RES-round(b[3]*RES)
    bb=im.getchannel('A').point(lambda v:255 if v>6 else 0).getbbox(); im=im.crop(bb); x+=bb[0]; y+=bb[1]; BOX[k]=[v/RES for v in (x,y,im.width,im.height)]
    app=im.resize((round(im.width*IOS/RES),round(im.height*IOS/RES)),Image.LANCZOS); app.save(f'{ios}/lupo-gear-{k}.webp',quality=84,alpha_quality=84,method=6)
    im.resize((round(im.width*WEB/RES),round(im.height*WEB/RES)),Image.LANCZOS).save(f'{web}/lupo/gear/{k}.webp',quality=80,alpha_quality=82,method=6)
    a=np.asarray(app).astype(np.float32)/255; lin=a[...,:3]**2.2; h,w=a.shape[:2]; yy,xx=np.mgrid[0:h,0:w]; gx=x/RES+xx/IOS
    side=np.clip((.78-gx)/.5,0,1)*.7+.3   # the same soft light from the left as on his fur
    grey=(lin@np.array([.25,.67,.08],np.float32))[...,None]; out=np.clip((lin*.9+grey*.1)*(.09+.30*side)[...,None],0,1)**(1/2.2)
    Image.fromarray((np.dstack([out,a[...,3]])*255).round().astype(np.uint8),'RGBA').save(f'{ios}/lupo-dusk-gear-{k}.webp',quality=82,alpha_quality=84,method=6)
f=lambda v:('%.5f'%v).rstrip('0').rstrip('.')
open(ios+'/LupoGear.swift','w').write("import SwiftUI\n\nextension LupoBox {\n    /// Де на ньому сидить кожна річ гардероба. Файл пише web/scripts/lupo/gear.py.\n    static let gear: [String: CGRect] = [\n"+''.join(f'        "{k}": CGRect(x: {f(v[0])}, y: {f(v[1])}, width: {f(v[2])}, height: {f(v[3])}),\n' for k,v in BOX.items())+"    ]\n}\n")
open(web+'/gearBoxes.ts','w').write("// Where each thing of Lupo's wardrobe sits on him: left, top, width, height in percent. Written by scripts/lupo/gear.py.\nexport const GEAR = {\n"+''.join(f"  {k}: [{', '.join(f(x*100) for x in v)}],\n" for k,v in BOX.items())+"};\nexport type Gear = keyof typeof GEAR;\n")
print(BOX); os.system(f'du -ch {ios}/*gear* | tail -1')
