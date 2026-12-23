#!/usr/bin/env python3
"""Вузький пробіл у Cousine застосунку: у моноширинному він завширшки з цифру і рве суму навпіл.

python3 web/scripts/cousine-space.py [частка кегля, типово 0.25]
"""
import pathlib, struct, sys

EM = float(sys.argv[1]) if len(sys.argv) > 1 else 0.25
FONTS = pathlib.Path(__file__).resolve().parents[2] / 'ios/Kopiyka/Resources/Fonts'
SPACES = (0x20, 0xA0, 0x202F, 0x2009)


def u16(b, o): return struct.unpack_from('>H', b, o)[0]
def u32(b, o): return struct.unpack_from('>I', b, o)[0]


def glyphs(b, cmap):
    """Гліфи пробілів з таблиці cmap, формат 4."""
    for i in range(u16(b, cmap + 2)):
        sub = cmap + u32(b, cmap + 4 + 8 * i + 4)
        if u16(b, sub) != 4:
            continue
        n = u16(b, sub + 6) // 2
        ends, starts = sub + 14, sub + 16 + 2 * n
        deltas, ranges = starts + 2 * n, starts + 4 * n
        out = {}
        for ch in SPACES:
            k = next(k for k in range(n) if u16(b, ends + 2 * k) >= ch)
            if u16(b, starts + 2 * k) > ch:
                continue
            r = u16(b, ranges + 2 * k)
            g = u16(b, ranges + 2 * k + r + 2 * (ch - u16(b, starts + 2 * k))) if r else ch
            if g:
                out[ch] = (g + u16(b, deltas + 2 * k)) & 0xFFFF
        return out


def checksum(b):
    b = bytes(b) + b'\0' * (-len(b) % 4)
    return sum(struct.unpack(f'>{len(b) // 4}I', b)) & 0xFFFFFFFF


for path in sorted(FONTS.glob('Cousine-*.ttf')):
    b = bytearray(path.read_bytes())
    tables = {bytes(b[o:o + 4]).decode(): o for o in range(12, 12 + 16 * u16(b, 4), 16)}
    at = {t: u32(b, o + 8) for t, o in tables.items()}
    width = round(u16(b, at['head'] + 18) * EM)
    metrics = u16(b, at['hhea'] + 34)
    found = glyphs(b, at['cmap'])
    for g in set(found.values()):
        assert g < metrics, 'гліф без власної ширини'
        struct.pack_into('>H', b, at['hmtx'] + 4 * g, width)
    struct.pack_into('>I', b, at['head'] + 8, 0)
    for t, o in tables.items():
        struct.pack_into('>I', b, o + 4, checksum(b[at[t]:at[t] + u32(b, o + 12)]))
    struct.pack_into('>I', b, at['head'] + 8, (0xB1B0AFBA - checksum(b)) & 0xFFFFFFFF)
    path.write_bytes(b)
    print(path.name, {hex(k): v for k, v in found.items()}, 'ширина', width)
