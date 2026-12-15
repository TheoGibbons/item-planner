"""Makes the addon's icon in the game, Media/Logo.tga (64x64), from the logo on CurseForge, curseforge/logo.png
(400x400). That one is drawn from curseforge/logo.svg: after a change there, save the SVG as a 400x400 PNG first.

    py -m pip install pillow
    py Addon/tools/make_logo.py
"""

import struct
from pathlib import Path

from PIL import Image

ADDON = Path(__file__).resolve().parents[1]
SIZE = 64  # the game wants a power of two

logo = Image.open(ADDON / "curseforge" / "logo.png").convert("RGBA").resize((SIZE, SIZE), Image.LANCZOS)
# 32-bit, uncompressed, rows from the bottom, blue first: as make_icons.py writes the other icons.
header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 8)
pixels = logo.transpose(Image.FLIP_TOP_BOTTOM).tobytes("raw", "BGRA")
target = ADDON / "ItemPlanner" / "Media" / "Logo.tga"
target.write_bytes(header + pixels)
print(f"wrote {target}")
