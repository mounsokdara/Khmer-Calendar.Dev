#!/usr/bin/env python3
"""Draws the icons for the Khmer Calendar updater, background service and uninstaller.

Each is the app icon with a badge in the bottom-right corner. The badges are the SVG
files in the svg folder, so edit those to change a shape or colour:
  svg/update.svg     down arrow  (the updater)
  svg/bg.svg         gear        (the background service)
  svg/uninstall.svg  trash can   (the uninstaller)

The app icon underneath is khmer_calendar/assets/icons/icon-512.png. CI runs this before
packaging (see generate.sh).

Outputs, next to this script and not committed: <name>.png (512, Linux menu) for update
and bg, <name>.ico (16-256, Windows) for all three. Needs Pillow and resvg:
  pip install pillow resvg_py
Run from anywhere:  python3 tools/icons/make_icons.py
Options:  --base FILE  --out DIR
"""
import argparse, base64, io, os, struct
import resvg_py
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SVG = os.path.join(HERE, 'svg')
BASE = os.path.join(HERE, '..', '..', 'khmer_calendar', 'assets', 'icons', 'icon-512.png')

def visible_box(base):
    """Fraction box (x0, y0, x1, y1) of the icon's visible shape (transparent margins are skipped)."""
    b = base.getchannel('A').point(lambda a: 255 if a > 16 else 0).getbbox() or (0, 0) + base.size
    w, h = base.size
    return b[0] / w, b[1] / h, b[2] / w, b[3] / h


def badge(kind, size):
    """The SVG badge drawn at exactly size x size pixels."""
    with open(os.path.join(SVG, kind + '.svg'), encoding='utf-8') as f:
        data = resvg_py.svg_to_bytes(svg_string=f.read(), width=size, height=size)
    return Image.open(io.BytesIO(bytes(data))).convert('RGBA')


def render(kind, size):
    base = BASE_IMG.resize((size, size), Image.LANCZOS)
    frac = 0.60 if size <= 32 else 0.50 if size <= 64 else 0.38   # bigger badge when tiny
    side = round(size * frac)
    x1, y1 = BOX[2], BOX[3]                  # bottom-right corner of the visible icon
    layer = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    layer.paste(badge(kind, side), (round(size * x1) - side, round(size * y1) - side))
    return Image.alpha_composite(base, layer)


def png_bytes(im):
    b = io.BytesIO(); im.save(b, 'PNG', optimize=True); return b.getvalue()


def write_ico(path, frames):
    out = struct.pack('<HHH', 0, 1, len(frames))
    data, off = b'', 6 + 16 * len(frames)
    for s, im in frames:
        p = png_bytes(im)
        out += struct.pack('<BBBBHHII', 0 if s >= 256 else s, 0 if s >= 256 else s, 0, 0, 1, 32, len(p), off + len(data))
        data += p
    open(path, 'wb').write(out + data)


ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
ap.add_argument('--base', default=BASE)
ap.add_argument('--out', default=HERE)
args = ap.parse_args()
BASE_IMG = Image.open(args.base).convert('RGBA')
BOX = visible_box(BASE_IMG)
os.makedirs(args.out, exist_ok=True)
HERE = args.out

for kind, name in (('update', 'update'), ('bg', 'bg'), ('uninstall', 'uninstall')):
    sizes = (16, 24, 32, 48, 64, 128, 256)
    write_ico(os.path.join(HERE, name + '.ico'), [(s, render(kind, s)) for s in sizes])
    if kind != 'uninstall':            # the uninstaller is Windows only
        render(kind, 512).save(os.path.join(HERE, name + '.png'), optimize=True)
    print('wrote', name)


# The large picture inside the uninstaller windows (trash can only), built into uninstall.exe.
with open(os.path.join(SVG, 'trash.svg'), encoding='utf-8') as f:
    art = base64.b64encode(bytes(resvg_py.svg_to_bytes(svg_string=f.read(), width=128, height=128))).decode()
with open(os.path.join(HERE, '..', 'uninstaller', 'trash.g.dart'), 'w', encoding='utf-8') as f:
    f.write("// Drawn from tools/icons/svg/trash.svg by tools/icons/make_icons.py. Do not commit.\n"
            f"const trashPng = '{art}';\n")
print('wrote trash.g.dart')
