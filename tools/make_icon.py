"""Make the NgcFarm_Bags textures from the NgcFarm logo (needs Pillow):

    python tools/make_icon.py <NgcFarm>/curseforge/logo.png [preview.png]

Media/bags.tga (64 px: TOC IconTexture, Modules list, module menu) and Media/bags_logo.tga (128 px:
page header) = the original logo (paw, gold ring) with the round badge of the other modules in the
bottom-right corner, here with a small leather bag. Transparent background, 32-bit TGA.
"""
import pathlib
import sys

from PIL import Image, ImageDraw

S = 512
base = Image.open(sys.argv[1]).convert('RGBA').resize((S, S), Image.LANCZOS)
d = ImageDraw.Draw(base)
DARK, GOLD = (18, 18, 20, 255), (217, 161, 107, 255)
LEATHER, FLAP = (176, 108, 58, 255), (206, 136, 78, 255)

r = 114                      # badge radius (the same as the other modules')
cx, cy = S - r - 10, S - r - 10
d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=DARK)
d.ellipse((cx - r + 10, cy - r + 10, cx + r - 10, cy + r - 10), outline=GOLD, width=10)

d.arc((cx - 30, cy - 78, cx + 30, cy - 14), 180, 360, fill=GOLD, width=13)                # handle
d.rounded_rectangle((cx - 62, cy - 46, cx + 62, cy + 62), radius=24, fill=LEATHER)        # body
d.rounded_rectangle((cx - 66, cy - 48, cx + 66, cy + 10), radius=22, fill=FLAP)           # flap
d.line((cx - 60, cy + 12, cx + 60, cy + 12), fill=DARK, width=7)
d.rounded_rectangle((cx - 15, cy - 6, cx + 15, cy + 30), radius=7, fill=GOLD, outline=DARK, width=6)  # clasp

ROOT = pathlib.Path(__file__).resolve().parent.parent
(ROOT / 'Media').mkdir(exist_ok=True)
for size, out in ((64, 'bags.tga'), (128, 'bags_logo.tga')):
    base.resize((size, size), Image.LANCZOS).save(ROOT / 'Media' / out)
if len(sys.argv) > 2:        # optional preview sheet on the NgcFarm background
    sheet = Image.new('RGBA', (290, 140), (14, 14, 15, 255))
    x = 10
    for size in (16, 32, 64, 128):
        sheet.alpha_composite(base.resize((size, size), Image.LANCZOS), (x, 6))
        x += size + 10
    sheet.save(sys.argv[2])
