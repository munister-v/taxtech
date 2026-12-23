# Іній для замороженої картки: крижані «папороті» ростуть від країв. python3 frost.py <out.webp>
import math, random, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
random.seed(11); W, H, K = 1000, 631, 2
im = Image.new('L', (W*K, H*K), 0); d = ImageDraw.Draw(im)
def fern(x, y, a, length, w, depth, bright, bend=None):
    """перо: гнучкий стрижень, густі бічні промені під гострим кутом, до кінця коротшають і тоншають"""
    bend = random.uniform(-.0045, .0045) * (4 - depth) * .7 if bend is None else bend
    gap = (9.5, 7.0, 5.0)[2 - min(depth, 2)] ; n = max(3, int(length / gap)); side = random.choice((-1, 1))
    for i in range(n):
        t = i / n; nx, ny = x + math.cos(a) * gap, y + math.sin(a) * gap
        d.line((x*K, y*K, nx*K, ny*K), fill=int(255 * bright * (1 - t * .35)), width=max(1, round(w * K * (1 - t * .8))))
        x, y = nx, ny; a += bend * gap
        if depth and i:
            for s in (-1, 1):
                r = length * (.33 if depth == 2 else .24) * (1 - t) ** .8 * (.55 + .45 * min(1, t * 5)) * random.uniform(.75, 1.1)
                if r > 4: fern(x, y, a + s * math.radians(random.uniform(38, 50)), r, max(.5, w * .5), depth - 1, bright * .86, -s * .006 + bend)
def edge(t):
    p = t * 2 * (W + H)
    if p < W: return p, 0, math.pi/2
    p -= W
    if p < H: return W, p, math.pi
    p -= H
    if p < W: return W - p, H, -math.pi/2
    return 0, H - (p - W), 0
for i in range(64):
    x, y, a = edge((i + random.uniform(-.35, .35)) / 64 % 1)
    big = random.random() < .38
    fern(x, y, a + random.uniform(-.55, .55), random.uniform(170, 290) if big else random.uniform(60, 130), 2.6 if big else 1.7, 2, random.uniform(.75, 1))
for cx, cy, a in ((0, 0, .62), (W, 0, 2.52), (W, H, -2.52), (0, H, -.62)): fern(cx, cy, a, 360, 3.2, 2, 1)
a = np.asarray(im.resize((W, H), Image.LANCZOS)).astype(np.float32) / 255
yy, xx = np.mgrid[0:H, 0:W]; near = np.minimum.reduce([xx, yy, W - xx, H - yy]) / 150.0
haze = np.clip(1 - near, 0, 1) ** 1.6
soft = np.asarray(Image.fromarray((a * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(4))).astype(np.float32) / 255
al = np.clip(a * .80 + soft * .45 + haze * .34 + .05 + (np.random.default_rng(3).random((H, W)) - .5) * .02, 0, 1)
rgb = np.stack([.90 + .10 * a, .96 + .04 * a, np.ones_like(a)], -1)
Image.fromarray((np.dstack([np.clip(rgb, 0, 1), al]) * 255 + .5).astype(np.uint8), 'RGBA').save(sys.argv[1], quality=70, alpha_quality=88, method=6)
