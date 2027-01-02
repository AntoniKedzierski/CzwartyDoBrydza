"""Składa rysunki z assets/suits w czcionkę - po jednej na każde pismo aplikacji, bo mają różną wysokość wersalików.

Znak stoi wtedy na linii pisma jak litera. Uruchomienie po zmianie rysunku: python tool/suits_font.py
"""
import re
import struct
from pathlib import Path

ROOT = Path(__file__).parent.parent / 'assets'
MARKS = ['clubs', 'diamonds', 'hearts', 'spades', 'no_trump']  # kolejne znaki od U+E001, jak w lib/ui/suits.dart
FONTS = {'Inconsolata': 623, 'KodeMono': 700}  # wysokość wersalików na 1000
BEARING = 7  # światło po bokach znaku, w setnych jego wysokości


def contours(name, scale):
    svg = (ROOT / 'suits' / f'{name}.svg').read_text()
    width = float(re.search(r'viewBox="0 0 ([\d.]+) 100"', svg)[1])
    shapes = []
    for part in re.search(r' d="([^"]+)"', svg)[1].split('Z')[:-1]:
        assert not re.search('[^ML0-9. -]', part), f'{name}: umiem tylko odcinki'
        numbers = [float(n) for n in re.findall(r'-?[\d.]+', part)]
        shapes.append([(round((x + BEARING) * scale), round((100 - y) * scale)) for x, y in zip(numbers[::2], numbers[1::2])])
    return shapes, round((width + 2 * BEARING) * scale)


def glyph(shapes):
    points = [point for shape in shapes for point in shape]
    if not points:
        return b'', (0, 0, 0, 0)
    xs, ys = zip(*points)
    box = min(xs), min(ys), max(xs), max(ys)
    ends, last = [], -1
    for shape in shapes:
        last += len(shape)
        ends.append(last)
    data = struct.pack('>5h', len(shapes), *box) + struct.pack(f'>{len(ends)}H', *ends) + struct.pack('>H', 0) + b'\x01' * len(points)
    for axis in xs, ys:
        data += struct.pack(f'>{len(axis)}h', *(b - a for a, b in zip((0, *axis), axis)))
    return data + b'\0' * (-len(data) % 4), box


def names(family):
    texts = {1: family, 2: 'Regular', 3: family, 4: family, 5: 'Version 1.0', 6: family.replace(' ', '')}
    records, pool = b'', b''
    for key, text in texts.items():
        raw = text.encode('utf-16-be')
        records += struct.pack('>6H', 3, 1, 0x409, key, len(raw), len(pool))
        pool += raw
    return struct.pack('>3H', 0, len(texts), 6 + len(records)) + records + pool


def build(font, cap):
    drawn = [([], cap)] + [contours(name, cap / 100) for name in MARKS]
    glyphs = [(*glyph(shapes), advance) for shapes, advance in drawn]
    offsets = [0]
    for data, _, _ in glyphs:
        offsets.append(offsets[-1] + len(data))
    boxes = [box for data, box, _ in glyphs if data]
    left, bottom, right, top = min(b[0] for b in boxes), min(b[1] for b in boxes), max(b[2] for b in boxes), max(b[3] for b in boxes)
    widest = max(advance for *_, advance in glyphs)
    first, last, count = 0xE001, 0xE000 + len(MARKS), len(glyphs)
    cmap = struct.pack('>4H', 4, 32, 0, 4) + struct.pack('>3H', 4, 1, 0) + struct.pack('>2HH2H', last, 0xFFFF, 0, first, 0xFFFF)
    cmap += struct.pack('>2H', (1 - first) & 0xFFFF, 1) + struct.pack('>2H', 0, 0)
    points = [sum(map(len, shapes)) for shapes, _ in drawn]
    tables = {
        'OS/2': struct.pack('>hHHHH', 4, sum(a for *_, a in glyphs) // count, 400, 5, 0) + struct.pack('>11h', 650, 600, 0, 75, 650, 600, 0, 350, 50, 300, 0)
        + bytes(10) + struct.pack('>4I', 0, 0, 0, 0) + b'CDB ' + struct.pack('>3H', 0x40, first, last) + struct.pack('>3h2H', cap, 0, 0, cap, 0)
        + struct.pack('>2I', 1, 0) + struct.pack('>2h3H', cap, cap, 0, 0x20, 0),
        'cmap': struct.pack('>2H', 0, 1) + struct.pack('>2HI', 3, 1, 12) + cmap,
        'glyf': b''.join(data for data, *_ in glyphs),
        'head': struct.pack('>4I2H2q4h2H3h', 0x10000, 0x10000, 0, 0x5F0F3CF5, 0b1011, 1000, 0, 0, left, bottom, right, top, 0, 8, 2, 1, 0),
        'hhea': struct.pack('>I3hH3h', 0x10000, cap, 0, 0, widest, left, 0, right) + struct.pack('>3h', 1, 0, 0) + bytes(10) + struct.pack('>H', count),
        'hmtx': b''.join(struct.pack('>Hh', advance, box[0]) for _, box, advance in glyphs),
        'loca': struct.pack(f'>{count + 1}I', *offsets),
        'maxp': struct.pack('>I14H', 0x10000, count, max(points), max(len(shapes) for shapes, _ in drawn), 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0),
        'name': names(f'Suits {font}'),
        'post': struct.pack('>IIhhI4I', 0x30000, 0, -75, 50, 0, 0, 0, 0, 0),
    }

    def checksum(data):
        return sum(struct.unpack(f'>{len(data) // 4}I', data)) & 0xFFFFFFFF

    power = len(tables).bit_length() - 1
    header = struct.pack('>I4H', 0x10000, len(tables), 16 << power, power, 16 * len(tables) - (16 << power))
    at, body = len(header) + 16 * len(tables), b''
    for tag, data in tables.items():
        padded = data + b'\0' * (-len(data) % 4)
        header += tag.encode() + struct.pack('>3I', checksum(padded), at + len(body), len(data))
        body += padded
    file = bytearray(header + body)
    head = at + sum(len(data) + -len(data) % 4 for data in list(tables.values())[: list(tables).index('head')])
    struct.pack_into('>I', file, head + 8, (0xB1B0AFBA - checksum(bytes(file))) & 0xFFFFFFFF)
    (ROOT / 'fonts' / f'Suits-{font}.ttf').write_bytes(file)


for font, cap in FONTS.items():
    build(font, cap)
