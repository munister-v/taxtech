# Relights Lupo's layers for the evening city of the landing: low key, one soft light, a pale rim along the
# fur, and the lime of the eyes left glowing. Reads src/landing/lupo, writes src/landing/lupo/dusk, and does the
# same for the iPhone app from its own full-size layers (lupo-*.webp → lupo-dusk-*.webp).   python3 scripts/lupo-dusk.py
import re, os
import numpy as np
from PIL import Image, ImageFilter
here = os.path.join(os.path.dirname(__file__), '..', 'src', 'landing')
box = {k: [float(x) for x in v.split(',')] for k, v in re.findall(r"(\w+):\s*\[([^\]]+)\]", open(os.path.join(here, 'lupoBoxes.ts')).read())}
os.makedirs(os.path.join(here, 'lupo', 'dusk'), exist_ok=True)
ios = os.path.join(here, '..', '..', '..', 'ios', 'Kopiyka', 'Resources', 'Lupo')
ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
RIM = {'grin0': 1.0, 'grin1': 1.0, 'grin2': 1.0, 'head': 1.0, 'tail': 1.15, 'arm': .9, 'body': .5, 'eyes': 0, 'grip': .35, 'coin': .5, 'cover': .6}
APP = ('tail', 'body', 'head', 'eyes', 'cover', 'grip')   # the layers of the night scenes in the app
for app, name, rim in [(False, n, r) for n, r in RIM.items()] + [(True, n, RIM[n]) for n in APP]:
    part = None
    if name.startswith('grin'):
        sheet = Image.open(os.path.join(here, 'lupo', 'grin.webp')).convert('RGBA'); gh = sheet.height // 3; i = int(name[4:])
        part = sheet.crop((0, i * gh, sheet.width, (i + 1) * gh)); im = Image.open(os.path.join(here, 'lupo', 'head.webp')).convert('RGBA')
        k1 = im.width / box['head'][2]; at = (round((box['grin'][0] - box['head'][0]) * k1), round((box['grin'][1] - box['head'][1]) * k1))
        big_ = Image.new('RGBA', (max(im.width, at[0] + part.width), max(im.height, at[1] + part.height))); big_.paste(im, (0, 0)); big_.alpha_composite(part, at); im = big_
    else: im = Image.open(os.path.join(ios, f'lupo-{name}.webp') if app else os.path.join(here, 'lupo', name + '.webp')).convert('RGBA')
    w, h = im.size
    a = np.asarray(im).astype(np.float32) / 255; al = a[..., 3]; lin = a[..., :3] ** 2.2
    tiles = 18 if name == 'eyes' else 1
    l, t, bw, bh = box.get('head' if part else name, [52, 58, 16, 8])
    if part: bw, bh = w / k1, h / k1
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    gx = (l + bw * xx / w) / 100; gy = (t + bh * ((yy % (h / tiles)) / (h / tiles))) / 100
    # shade: the sky above, the face kept readable, the street light from below
    face = np.exp(-(((gx - .47) / .26) ** 2 + ((gy - .42) / .26) ** 2))
    low = ss(.42, .95, gy)
    lum0 = lin @ np.array([.25, .67, .08], np.float32)
    lime = np.clip((np.minimum(lin[..., 0], lin[..., 1]) - lin[..., 2]) / (lin[..., 1] + 1e-3) - (.62 if name == 'eyes' else .45), 0, .4) / (.25 if name == 'eyes' else .4) * (name in ('eyes', 'coin')) * ss(.10, .25, lin[..., 1])   # the irises keep their own light
    lime = np.clip(lime, 0, 1)
    if name == 'eyes': lime[h // tiles * 16:] = 0                     # shut and smiling: nothing glows
    grey = lum0[..., None] * np.array([.97, 1.0, .93], np.float32)
    base = lin * .34 + grey * .66                                     # nearly monochrome fur
    side_ = ss(.72, .30, gx) * .75 + .25                             # one soft light from the left
    k = (.045 + .20 * face * side_ + .055 * low)
    out = base * k[..., None] + lin * lime[..., None] * (.8 if name == 'coin' else 1.0)
    if name == 'eyes':                                                # the catchlights stay white
        th = h // tiles; white = 1 - ss(.18, .42, (lin.max(-1) - lin.min(-1)) / (lin.max(-1) + 1e-3))
        for i in range(16):
            for x0, x1 in ((0, w // 2), (w // 2, w)):
                ys, xs = np.nonzero(lime[i * th:(i + 1) * th, x0:x1] > .12)
                if not len(xs): continue
                lo, hi = np.percentile(xs, (.5, 99.5)); rr = (hi - lo) / 2; cx = x0 + lo + rr; cy = np.percentile(ys, 99.5) - rr; top = np.percentile(ys, .5) - (rr * .12 if i < 15 else -2)
                iris = (np.hypot(xx[:th] - cx, yy[:th] - cy) < rr * .9) & (yy[:th] > top)
                out[i * th:(i + 1) * th] += (iris * ss(.35, .7, lum0[i * th:(i + 1) * th]) * white[i * th:(i + 1) * th])[..., None] * .8
    if name == 'eyes':                                                # the glow of the irises lies on the lids and the fur
        th = h // tiles
        for i in range(16):
            q = np.asarray(Image.fromarray((lime[i * th:(i + 1) * th] * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(w * .045))).astype(np.float32) / 255
            fade = ss(0, .22, np.minimum.reduce([xx[:th] / w, 1 - xx[:th] / w, yy[:th] / th, 1 - yy[:th] / th]))
            out[i * th:(i + 1) * th] += (base[i * th:(i + 1) * th] * (q * fade * (1 - lime[i * th:(i + 1) * th]))[..., None]) * np.array([.62, .80, .12], np.float32) * .55
    if name == 'coin':                                                # the coin lights the fur around it
        d = np.hypot(gx - .47, gy - .82); out += base * (np.exp(-(d / .20) ** 2) * (1 - lime) * .55)[..., None] * np.array([.62, .80, .12], np.float32)
    if rim:
        px = w / bw            # layer pixels in one percent of the frame
        pad = 60; big = Image.new('L', (w + pad * 2, h + pad * 2)); big.paste(im.getchannel('A'), (pad, pad))
        bl = lambda r: np.asarray(big.filter(ImageFilter.GaussianBlur(r * px))).astype(np.float32)[pad:-pad, pad:-pad] / 255
        b1, b2 = bl(.75), bl(2.0); gyy, gxx = np.gradient(b2); n = np.hypot(gxx, gyy) + 1e-5
        side = np.clip((gxx * .55 + gyy * .83) / n, -1, 1)          # the inward normal: positive where the edge looks up or left
        edge = ss(1.0, .42, b1) * ss(-.25, .75, side) * 1.25 + ss(1.0, .5, b2) * ss(0, .9, side) * .28
        lum = lin.mean(-1); fur = .55 + 1.1 * np.sqrt(np.clip(lum, 0, 1))
        out += (edge * fur * rim)[..., None] * np.array([.86, .92, .78], np.float32) * .42
    out = np.clip(out, 0, 1) ** (1 / 2.2)
    res = Image.fromarray((np.dstack([out, al]) * 255 + .5).astype(np.uint8), 'RGBA')
    if part:
        res = res.crop((*at, at[0] + part.width, at[1] + gh)); res.putalpha(part.getchannel('A'))
        if i == 0: strip = Image.new('RGBA', (part.width, gh * 3))
        strip.paste(res, (0, i * gh))
        if i < 2: continue
        name, res = 'grin', strip
    to = os.path.join(ios, f'lupo-dusk-{name}.webp') if app else os.path.join(here, 'lupo', 'dusk', name + '.webp')
    res.save(to, quality=88, method=6)
    print(name, os.path.getsize(to) // 1024, 'KB')
