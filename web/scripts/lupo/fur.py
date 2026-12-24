# Lupo's coat from leaf green to wolf grey, on the finished pictures: the model grows him green, the site and the app show him grey.
# Eyes, coin, earring, nose, paw pads and tongue keep their colour. Run it once on freshly packed pictures.
#   python3 fur.py <picture.webp> [more pictures]
import sys
import numpy as np
from PIL import Image, ImageFilter

M1=np.array([[.4122214708,.5363325363,.0514459929],[.2119034982,.6806995451,.1073969566],[.0883024619,.2817188376,.6299787005]])
M2=np.array([[.2104542553,.7936177850,-.0040720468],[1.9779984951,-2.4285922050,.4505937099],[.0259040371,.7827717662,-.8086757660]])
I1,I2=np.linalg.inv(M1).T,np.linalg.inv(M2).T
def lab(c): return np.cbrt(np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)@M1.T)@M2.T
def rgb(l): v=(l@I2)**3@I1; return np.clip(np.where(v<=.0031308,v*12.92,1.055*np.maximum(v,0)**(1/2.4)-.055),0,1)
def ss(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)

def grey(im):
    a=np.asarray(im.convert('RGBA')).astype(np.float64)/255; L=lab(a[...,:3]); l=L[...,0]; C=np.hypot(L[...,1],L[...,2]); h=np.degrees(np.arctan2(L[...,2],L[...,1]))%360
    # lime is far more vivid than any hair: it stays, with a hair's breadth around it so that the rim of an eye does not go grey
    r=max(1,im.width//170); lime=Image.fromarray((((C>.088)&(h>98)&(h<135)&(a[...,3]>.5))*255).astype(np.uint8))
    lime=np.asarray(lime.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(2*r+3)).filter(ImageFilter.GaussianBlur(r*.8)))/255
    green=ss(98,114,h)*(1-ss(160,190,h)); cream=ss(84,98,h)*(1-ss(98,114,h)); m=(green+cream*.5)*(1-lime)
    C=C*(1-.76*m); h=np.radians(h+(84-h)*m); l=l+m*.014*ss(.1,.3,l)   # a little warmth stays, and grey needs a little more light than green
    a[...,:3]=rgb(np.stack([l,C*np.cos(h),C*np.sin(h)],-1)); return Image.fromarray((a*255+.5).astype(np.uint8),'RGBA')

if __name__=='__main__':
    for f in sys.argv[1:]: grey(Image.open(f)).save(f,quality=84,alpha_quality=100,method=6)
