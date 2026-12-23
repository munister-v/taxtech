# Three of the app's icons to choose from show Lupo: they are put together from the layers that pack.py has written for the app.
# python3 icons.py
import os,re
from PIL import Image
R=os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','..','ios','Kopiyka','Resources')); L=R+'/Lupo/lupo-'; A=R+'/Assets.xcassets/'; S=1344
B={k:[float(x) for x in v] for k,*v in re.findall(r'let (\w+) = CGRect\(x: ([\d.]+), y: ([\d.]+), width: ([\d.]+), height: ([\d.]+)\)',open(R+'/Lupo/LupoBoxes.swift').read())}
def lupo(dusk='',eye=7,mouth=None):
    c=Image.new('RGBA',(S,S))
    def put(f,k,i=0,n=1):
        im=Image.open(f'{L}{f}.webp').convert('RGBA'); h=im.height//n; b=B[k]; c.alpha_composite(im.crop((0,i*h,im.width,i*h+h)).resize((round(b[2]*S),round(b[3]*S)),Image.LANCZOS),(round(b[0]*S),round(b[1]*S)))
    for k in ('tail','body','head'): put(dusk+k,k)
    put(dusk+'eyes','eyes',eye,18)
    if mouth is not None: put('grin','grin',mouth,3)
    return c
def icon(name,bg,im,x,y,w):   # the window: left, top, side in the pixels of the figure
    o=Image.new('RGBA',(1024,1024),bg); o.alpha_composite(im.crop((x,y,x+w,y+w)).resize((1024,1024),Image.LANCZOS)); o=o.convert('RGB')
    o.save(f'{A}{name}.appiconset/icon-1024.png',optimize=True); o.resize((216,216),Image.LANCZOS).save(f'{A}Pick{name}.imageset/pick.png',optimize=True)
icon('IconLupo',(201,218,79,255),lupo(),160,38,985)
icon('IconNight',(18,23,16,255),lupo('dusk-'),160,38,985)
icon('IconGrin',(223,230,180,255),lupo('',17,2),226,190,870)
