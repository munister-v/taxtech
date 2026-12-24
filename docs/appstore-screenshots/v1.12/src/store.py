"""App Store pictures for TaxTech 1.12: one night Rome panorama across six frames, real app screens in upright phones.
usage: python3 store.py <outdir>   (screens and pano.png are read from this script's folder)
"""
import os, subprocess, sys
from PIL import Image, ImageDraw, ImageEnhance

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.abspath(sys.argv[1]); os.makedirs(OUT, exist_ok=True)
WORK = os.path.join(HERE, "work"); os.makedirs(WORK, exist_ok=True)
FONT = "/Users/vyacheslawmunister/dev/kopiyka-landing/ios/Kopiyka/Resources/Fonts/Nunito.ttf"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

W, H = 1320, 2868
SW = 1000                      # screen width inside the phone
S = SW / 1179                  # capture pixels -> picture pixels
SH = round(2556 * S)
BEZEL = 20
TOP = 724                      # phone top
LEFT = (W - SW - 2 * BEZEL) // 2
LIME, PAPER = "#C9DB4F", "#F6F5EC"

# file, headline (two lines, the second in lime), pop-out (crop box in capture pixels, corner radius, zoom) or None
FRAMES = [
    ("home.png",   "Money,",        "with a friend",  None),
    ("s_15.png",   "Pay with",      "a smile",        None),
    ("month0.png", "Your month,",   "told as a story", None),
    ("spend.png",  "See where",     "it all goes",    ((28, 814, 1152, 2050), 72, 1.14, 796)),
    ("balance.png","Know what's",   "coming next",    ((28, 1478, 1150, 1812), 66, 1.11)),
    ("taxes.png",  "Taxes without", "surprises",      ((106, 786, 1074, 1054), 44, 1.17)),
]

def rounded(im, radius):
    mask = Image.new("L", (im.width * 3, im.height * 3), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, im.width * 3 - 1, im.height * 3 - 1], radius * 3, fill=255)
    im = im.convert("RGBA"); im.putalpha(mask.resize(im.size, Image.LANCZOS))
    return im

n = len(FRAMES)
pano = Image.open(os.path.join(HERE, "pano.png")).convert("RGB")
assert pano.size == (W * n, H), pano.size
ImageEnhance.Brightness(pano).enhance(1.06).save(os.path.join(WORK, "pano.jpg"), quality=95)

parts = []
for i, (shot, a, b, pop) in enumerate(FRAMES):
    x = i * W
    parts.append(f'<h1 style="left:{x}px">{a}<br><em>{b}</em></h1>')
    sx, sy = x + LEFT + BEZEL, TOP + BEZEL
    parts.append(f'<div class="phone" style="left:{x + LEFT}px;top:{TOP}px;width:{SW + 2 * BEZEL}px;height:{SH + 2 * BEZEL}px"></div>')
    parts.append(f'<img class="screen" src="file://{HERE}/{shot}" style="left:{sx}px;top:{sy}px;width:{SW}px;height:{SH}px">')
    parts.append(f'<div class="island" style="left:{sx + round(402 * S)}px;top:{sy + round(34 * S)}px;width:{round(375 * S)}px;height:{round(110 * S)}px"></div>')
    if pop:
        box, radius, zoom, *anchor = pop
        piece = rounded(Image.open(os.path.join(HERE, shot)).crop(box), radius)
        name = os.path.join(WORK, f"pop{i}.png"); piece.save(name)
        pw, ph = piece.width * S * zoom, piece.height * S * zoom
        cx, cy = sx + (box[0] + box[2]) / 2 * S, sy + (box[1] + box[3]) / 2 * S
        parts.append(f'<img class="pop" src="file://{name}" style="left:{cx - pw / 2:.0f}px;top:{(sy + anchor[0] * S if anchor else cy - ph / 2):.0f}px;width:{pw:.0f}px;height:{ph:.0f}px">')

# payments flying from frame to frame: each arc starts and lands in the gap between two phones and rises above them
arcs = []
for k, (y0, y1, peak) in enumerate([(1460, 1250, 150), (1250, 1610, 190), (1610, 1330, 130), (1330, 1540, 200), (1540, 1380, 160)]):
    x0, x1 = (k + 1) * W - 66, (k + 2) * W - 66
    arcs.append(f'<path d="M{x0},{y0} C{x0 + 260},{peak + 260} {x1 - 260},{peak + 260} {x1},{y1}"/>')
    arcs.append(f'<circle cx="{x0}" cy="{y0}" r="13"/>')
arcs.append(f'<path d="M-40,1180 C260,520 900,500 {W - 66},1460"/><circle cx="{W * 6 - 66}" cy="1380" r="13"/>')

html = f"""<!doctype html><meta charset="utf-8"><style>
@font-face{{font-family:Nunito;src:url('file://{FONT}');font-weight:200 1000}}
html,body{{margin:0;padding:0;width:{W * n}px;height:{H}px;overflow:hidden;background:#10150F}}
.bg{{position:absolute;left:0;top:0;width:{W * n}px;height:{H}px}}
.shade{{position:absolute;left:0;top:0;width:{W * n}px;height:{H}px;background:linear-gradient(180deg,rgba(13,18,12,.92) 0,rgba(13,18,12,.55) 620px,rgba(13,18,12,0) 1040px,rgba(13,18,12,0) 2300px,rgba(13,18,12,.45) 100%)}}
svg{{position:absolute;left:0;top:0;fill:{LIME};filter:drop-shadow(0 0 16px rgba(201,219,79,.55))}}
svg path{{fill:none;stroke:{LIME};stroke-width:7;stroke-linecap:round}}
h1{{position:absolute;top:208px;width:{W}px;margin:0;text-align:center;font:850 138px/1.08 Nunito;letter-spacing:-3px;color:{PAPER}}}
h1 em{{font-style:normal;color:{LIME}}}
.phone{{position:absolute;border-radius:176px;background:#07090650;background:#070906;box-shadow:0 0 0 3px #4a5142,0 0 0 9px #14180f,0 70px 130px rgba(0,0,0,.66)}}
.screen{{position:absolute;border-radius:156px}}
.island{{position:absolute;border-radius:80px;background:#000}}
.pop{{position:absolute;filter:drop-shadow(0 46px 62px rgba(0,0,0,.52))}}
</style>
<img class="bg" src="file://{WORK}/pano.jpg"><div class="shade"></div>
<svg width="{W * n}" height="{H}" viewBox="0 0 {W * n} {H}">{''.join(arcs)}</svg>
{''.join(parts)}
"""
page = os.path.join(WORK, "store.html")
open(page, "w").write(html)
wide = os.path.join(WORK, "wide.png")
subprocess.run([CHROME, "--headless=new", "--hide-scrollbars", "--force-device-scale-factor=1", f"--window-size={W * n},{H}",
                "--allow-file-access-from-files", "--virtual-time-budget=8000", f"--screenshot={wide}", "file://" + page],
               check=True, capture_output=True)
big = Image.open(wide).convert("RGB")
assert big.size == (W * n, H), big.size
os.makedirs(os.path.join(OUT, "1206x2622"), exist_ok=True)
for i in range(n):
    f = big.crop((i * W, 0, (i + 1) * W, H))
    f.save(os.path.join(OUT, f"{i + 1:02d}.png"))
    f.resize((1206, 2622), Image.LANCZOS).save(os.path.join(OUT, "1206x2622", f"{i + 1:02d}.png"))
# one look at all six, side by side with the gaps the store leaves
ph = 1000; pw = round(ph * W / H)
sheet = Image.new("RGB", (n * pw + (n - 1) * 14, ph), (255, 255, 255))
for i in range(n):
    sheet.paste(Image.open(os.path.join(OUT, f"{i + 1:02d}.png")).resize((pw, ph), Image.LANCZOS), (i * (pw + 14), 0))
sheet.save(os.path.join(OUT, "preview.png"))
print("done", OUT)
