"""Draws the addon's small button icons as 32x32 white shapes with soft edges, saved as TGA files the game
can load: Media/Filter.tga (a funnel, for the filter menu), Media/Edit.tga (a pencil, for the stat weights)
and Media/Sort.tga (three bars, each shorter than the one above, for the order of the slots). The buttons
tint them. Uses only the standard library.

    py Addon/tools/make_icons.py [preview folder]

With a preview folder it also writes each icon as a large PNG on a dark red background, to look at.
"""

import math
import struct
import sys
import zlib
from pathlib import Path

SIZE = 32
SAMPLES = 6  # per side of a pixel, for the soft edges
MEDIA = Path(__file__).resolve().parents[1] / "ItemPlanner" / "Media"


def inside(polygon, x, y):
    """Even-odd rule."""
    hit = False
    j = len(polygon) - 1
    for i, (xi, yi) in enumerate(polygon):
        xj, yj = polygon[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            hit = not hit
        j = i
    return hit


def render(polygons):
    """Coverage of each pixel, 0 to 255, rows from the top."""
    rows = []
    for py in range(SIZE):
        row = []
        for px in range(SIZE):
            hits = 0
            for sy in range(SAMPLES):
                for sx in range(SAMPLES):
                    x = px + (sx + 0.5) / SAMPLES
                    y = py + (sy + 0.5) / SAMPLES
                    if any(inside(p, x, y) for p in polygons):
                        hits += 1
            row.append(round(255 * hits / (SAMPLES * SAMPLES)))
        rows.append(row)
    return rows


def funnel():
    return [[(4, 6), (28, 6), (19, 16.5), (19, 24), (13, 28), (13, 16.5)]]


def pencil():
    """A pencil from the bottom left (its point) to the top right, in three parts with gaps between."""
    cx, cy = 16, 16
    ux, uy = 1 / math.sqrt(2), -1 / math.sqrt(2)   # along the pencil, towards the top right
    vx, vy = -uy, ux                                 # across it
    half = 3.6

    def at(u, v):
        return (cx + u * ux + v * vx, cy + u * uy + v * vy)

    point = [at(-14.5, 0), at(-9, -half), at(-9, half)]
    body = [at(-7.8, -half), at(8, -half), at(8, half), at(-7.8, half)]
    end = [at(9.4, -half), at(13.5, -half), at(13.5, half), at(9.4, half)]
    return [point, body, end]


def bars():
    """Three bars from the left, each shorter than the one above: a list in order, longest first."""
    def bar(top, right):
        return [(4, top), (right, top), (right, top + 5), (4, top + 5)]

    return [bar(5.5, 28), bar(13.5, 21), bar(21.5, 14)]


def write_tga(path, coverage):
    """32-bit, uncompressed, rows from the bottom: white, with the coverage as alpha."""
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 8)
    pixels = bytearray()
    for row in reversed(coverage):
        for a in row:
            pixels += bytes((255, 255, 255, a))
    path.write_bytes(header + bytes(pixels))


def write_preview(path, coverage, scale=8):
    """A PNG on dark red, as on the game's red buttons, with the icon in the buttons' gold."""
    back, gold = (110, 14, 10), (255, 209, 0)
    raw = bytearray()
    for row in coverage:
        line = bytearray()
        for a in row:
            t = a / 255
            line += bytes(round(back[i] + (gold[i] - back[i]) * t) for i in range(3)) * scale
        for _ in range(scale):
            raw += b"\x00" + line
    width = height = SIZE * scale

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def main():
    preview = Path(sys.argv[1]) if len(sys.argv) > 1 else None
    MEDIA.mkdir(exist_ok=True)
    for name, shape in (("Filter", funnel()), ("Edit", pencil()), ("Sort", bars())):
        coverage = render(shape)
        write_tga(MEDIA / f"{name}.tga", coverage)
        print(f"wrote {MEDIA / (name + '.tga')}")
        if preview:
            write_preview(preview / f"{name}.png", coverage)


if __name__ == "__main__":
    main()
