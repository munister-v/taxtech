#!/usr/bin/env python3
"""Derives ios/Kopiyka/Resources/rome-places.json from web/src/city/rome.json for the app's Rome screen.

A place id is its index in rome.json "v", as on the map and on the server. "s" lists empty buildings where a client may
open a place: one in every 110 m square, so the list stays short and covers the whole centre.
Usage: python3 -I web/scripts/build-city-ios.py web/src/city/rome.json ios/Kopiyka/Resources/rome-places.json
"""
import json, sys

src, out = sys.argv[1], sys.argv[2]
D = json.load(open(src))
labels = [l for l in D['labels'] if l[3] == 0]
rioni = sorted({l[2] for l in labels})
CATS = ['cafe', 'food', 'bar', 'shop', 'stay', 'culture', 'money', 'health']


def rione(x, y):
    return rioni.index(min(labels, key=lambda l: (l[0] - x) ** 2 + (l[1] - y) ** 2)[2])


def area(r):
    p = list(zip(r[0::2], r[1::2]))
    return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(p, p[1:] + p[:1]))) / 2


taken = {v[4] for v in D['v']}
sites = {}
for i, (h, r) in enumerate((b[0], b[1]) for b in D['b']):
    a = area(r)
    if i in taken or not 140 <= a <= 900 or h < 9:
        continue
    n = len(r) // 2
    x, y = round(sum(r[0::2]) / n), round(sum(r[1::2]) / n)
    cell = (x // 110, y // 110)
    if cell not in sites or abs(a - 350) < sites[cell][0]:
        sites[cell] = (abs(a - 350), [i, x, y, rione(x, y)])
data = {
    'r': rioni,
    'v': [[v[0], v[1], CATS.index(v[2]), rione(v[0], v[1]), v[3]] for v in D['v']],
    's': [s[1] for _, s in sorted(sites.items())],
}
json.dump(data, open(out, 'w'), separators=(',', ':'), ensure_ascii=False)
print('places', len(data['v']), 'free sites', len(data['s']), 'rioni', rioni)
