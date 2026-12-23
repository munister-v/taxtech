# The night Rome behind the web bank's home: a wide strip and a square one for phones, in the colours of the app's header.
#   node --experimental-websocket web/scripts/flight-still.mjs http://localhost:3068/ still.png 1600 1000 1.75
#   python3 web/scripts/rome-wide.py still.png
import os, sys
import numpy as np
from PIL import Image
here = os.path.dirname(os.path.abspath(__file__)); out = os.path.join(here, '..', 'src', 'cabinet', 'night'); os.makedirs(out, exist_ok=True)
SKY = np.array([0x12, 0x17, 0x10], np.float32) / 255
im = Image.open(sys.argv[1]).convert('RGB'); W, H = im.size
im = im.crop((0, round(H * .09), W, round(H * .715))).resize((2400, round(2400 * H * .625 / W)), Image.LANCZOS)
a = np.asarray(im).astype(np.float32) / 255; h, w = a.shape[:2]
lum = a @ np.array([.25, .67, .08], np.float32)
a = lum[..., None] * np.array([1.0, 1.05, .90], np.float32) * .55 + a * .45
a = np.clip((a - .012) * 1.10, 0, 1) ** 1.22
warm = np.clip((lum - .5) / .3, 0, 1)[..., None]
a = a * (1 - warm) + a * np.array([1.05, 1.0, .82], np.float32) * warm
y = np.linspace(0, 1, h, dtype=np.float32)[:, None, None]
t = np.clip(y / .34, 0, 1); t = t * t * (3 - 2 * t)
a = SKY * (1 - t) + np.maximum(a, SKY * (1 - y)) * t
a += np.random.default_rng(3).normal(0, .0045, a.shape[:2])[..., None] * t
Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)).save(os.path.join(out, 'rome-wide.webp'), quality=74, method=6)
Image.open(os.path.join(here, '..', '..', 'ios', 'Kopiyka', 'Resources', 'rome-night.webp')).convert('RGB').resize((1000, 1000), Image.LANCZOS).save(os.path.join(out, 'rome-square.webp'), quality=76, method=6)
for f in sorted(os.listdir(out)): print(f, os.path.getsize(os.path.join(out, f)) // 1024, 'KB', Image.open(os.path.join(out, f)).size)
