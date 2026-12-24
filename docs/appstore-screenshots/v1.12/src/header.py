"""The wide 3840x1646 header in the same night look. usage: python3 header.py <outdir> (run store.py first: it writes work/pano.jpg)"""
import os, subprocess, sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.abspath(sys.argv[1]); WORK = os.path.join(HERE, "work")
FONT = "/Users/vyacheslawmunister/dev/kopiyka-landing/ios/Kopiyka/Resources/Fonts/Nunito.ttf"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
W, H = 3840, 1646
LIME, PAPER = "#C9DB4F", "#F6F5EC"

# the stretch of the panorama with the dome, so the city sits behind the phones
Image.open(os.path.join(WORK, "pano.jpg")).crop((1500, 330, 6300, 2388)).resize((W, H), Image.LANCZOS).save(os.path.join(WORK, "head-bg.jpg"), quality=95)

def phone(shot, x, y, sw):
    s = sw / 1179; sh = round(2556 * s); b = round(sw * .02)
    return (f'<div class="phone" style="left:{x}px;top:{y}px;width:{sw + 2 * b}px;height:{sh + 2 * b}px;border-radius:{round(sw * .176)}px"></div>'
            f'<img style="position:absolute;left:{x + b}px;top:{y + b}px;width:{sw}px;height:{sh}px;border-radius:{round(sw * .156)}px" src="file://{HERE}/{shot}">'
            f'<div class="island" style="left:{x + b + round(402 * s)}px;top:{y + b + round(34 * s)}px;width:{round(375 * s)}px;height:{round(110 * s)}px"></div>')

html = f"""<!doctype html><meta charset="utf-8"><style>
@font-face{{font-family:Nunito;src:url('file://{FONT}');font-weight:200 1000}}
html,body{{margin:0;padding:0;width:{W}px;height:{H}px;overflow:hidden;background:#10150F}}
.bg{{position:absolute;left:0;top:0}}
.shade{{position:absolute;left:0;top:0;width:{W}px;height:{H}px;background:linear-gradient(90deg,rgba(13,18,12,.93) 0,rgba(13,18,12,.72) 1500px,rgba(13,18,12,.05) 2300px,rgba(13,18,12,.2) 100%)}}
svg{{position:absolute;left:0;top:0;fill:{LIME};filter:drop-shadow(0 0 16px rgba(201,219,79,.55))}}
svg path{{fill:none;stroke:{LIME};stroke-width:6;stroke-linecap:round}}
.name{{position:absolute;left:300px;top:506px;font:800 76px Nunito;color:{PAPER};opacity:.82}}
h1{{position:absolute;left:292px;top:620px;margin:0;font:850 196px/1.06 Nunito;letter-spacing:-5px;color:{PAPER}}}
h1 em{{font-style:normal;color:{LIME}}}
.phone{{position:absolute;background:#070906;box-shadow:0 0 0 3px #4a5142,0 0 0 9px #14180f,0 60px 120px rgba(0,0,0,.66)}}
.island{{position:absolute;border-radius:80px;background:#000}}
</style>
<img class="bg" src="file://{WORK}/head-bg.jpg"><div class="shade"></div>
<svg width="{W}" height="{H}" viewBox="0 0 {W} {H}"><path d="M1560,1240 C1800,160 2500,60 2920,300 S3520,260 3760,900"/><circle cx="1560" cy="1240" r="12"/><circle cx="3760" cy="900" r="12"/></svg>
<div class="name">TaxTech</div><h1>Money,<br><em>with a friend</em></h1>
{phone("s_15.png", 1960, 420, 600)}{phone("month0.png", 3090, 420, 600)}{phone("home.png", 2482, 200, 690)}
"""
page = os.path.join(WORK, "header.html"); open(page, "w").write(html)
out = os.path.join(OUT, "header_3840x1646.png")
subprocess.run([CHROME, "--headless=new", "--hide-scrollbars", "--force-device-scale-factor=1", f"--window-size={W},{H}",
                "--allow-file-access-from-files", "--virtual-time-budget=8000", f"--screenshot={out}", "file://" + page],
               check=True, capture_output=True)
im = Image.open(out).convert("RGB"); assert im.size == (W, H), im.size; im.save(out)
im.resize((1600, round(1600 * H / W)), Image.LANCZOS).save(os.path.join(WORK, "header-small.jpg"), quality=90)
print("done", out)
