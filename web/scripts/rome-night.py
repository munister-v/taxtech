# The night Rome over the app's home screen: crops the still made by flight-still.mjs, warms it to the app's olive ink,
# melts its top into one flat colour and hides the banding of the sky.   python3 web/scripts/rome-night.py still.png
import os, sys
import numpy as np
from PIL import Image
out = os.path.join(os.path.dirname(__file__), '..', '..', 'ios', 'Kopiyka', 'Resources', 'rome-night.webp')
SKY = np.array([0x12, 0x17, 0x10], np.float32) / 255            # Theme.sky
im = Image.open(sys.argv[1]).convert('RGB'); k = im.width / 1206
im = im.crop([round(v * k) for v in (246, 330, 1206, 1290)]).resize((1320, 1320), Image.LANCZOS)   # the dome stands at 36 %
a = np.asarray(im).astype(np.float32) / 255
lum = a @ np.array([.25, .67, .08], np.float32)
a = lum[..., None] * np.array([1.0, 1.05, .90], np.float32) * .55 + a * .45      # the grey haze turns olive
a = np.clip((a - .012) * 1.10, 0, 1) ** 1.22                                     # less fog: the dome and the windows glow
warm = np.clip((lum - .5) / .3, 0, 1)[..., None]                                 # lit windows stay warm
a = a * (1 - warm) + a * np.array([1.05, 1.0, .82], np.float32) * warm
y = np.linspace(0, 1, 1320, dtype=np.float32)[:, None, None]
t = np.clip(y / .30, 0, 1); t = t * t * (3 - 2 * t)
a = SKY * (1 - t) + np.maximum(a, SKY * (1 - y)) * t
a += np.random.default_rng(3).normal(0, .0045, a.shape[:2])[..., None] * t       # film grain instead of steps
Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)).save(out, quality=82, method=6)
print(os.path.getsize(out) // 1024, 'KB')
