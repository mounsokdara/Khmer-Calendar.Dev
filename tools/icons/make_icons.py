#!/usr/bin/env python3
"""Draws the icons for the Khmer Calendar update service and background service.

Both are the app icon with a badge in the bottom-right corner:
  update.*  down arrow  (the updater)
  bg.*      gear        (the background service)

Outputs, next to this script: <name>.png (512), <name>.ico (16-256, PNG frames),
<name>.icns (macOS). Needs Pillow:  pip install pillow
Run from anywhere:  python3 tools/icons/make_icons.py
"""
import io, math, os, struct
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = os.path.join(HERE, '..', '..', 'khmer_calendar', 'assets', 'icons', 'icon-512.png')

WHITE = (255, 255, 255, 255)
TEAL = (31, 111, 99, 255)      # calendar header colour in the app icon
GOLD = (212, 144, 15, 255)     # moon / third day colour in the app icon
SS = 4                         # supersampling for smooth edges


def gear(d, cx, cy, r, color, hole_color):
    teeth, outer, inner, tooth_w = 8, r, r * 0.74, 0.30
    pts = []
    for i in range(teeth):
        a = 2 * math.pi * i / teeth
        for da, rad in ((-tooth_w * 1.35, inner), (-tooth_w * 0.8, outer),
                        (tooth_w * 0.8, outer), (tooth_w * 1.35, inner)):
            pts.append((cx + rad * math.cos(a + da), cy + rad * math.sin(a + da)))
    d.polygon(pts, fill=color)
    d.ellipse([cx - inner, cy - inner, cx + inner, cy + inner], fill=color)
    hr = r * 0.34
    d.ellipse([cx - hr, cy - hr, cx + hr, cy + hr], fill=hole_color)


def arrow_down(d, cx, cy, r, color):
    sw = r * 0.26                                  # shaft half width
    top, neck, tip = cy - r * 0.62, cy + r * 0.02, cy + r * 0.50
    d.rectangle([cx - sw, top, cx + sw, neck], fill=color)
    d.polygon([(cx - r * 0.58, neck - r * 0.04), (cx + r * 0.58, neck - r * 0.04), (cx, tip)], fill=color)


def render(kind, size):
    base = Image.open(BASE).convert('RGBA').resize((size, size), Image.LANCZOS)
    big = size * SS
    layer = Image.new('RGBA', (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    frac = 0.60 if size <= 32 else 0.52 if size <= 64 else 0.46   # bigger badge when tiny
    r = big * frac / 2
    cx = cy = big - r - big * 0.015
    ring = max(SS * 1.2, r * 0.10)
    fill = TEAL if kind == 'update' else GOLD
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=WHITE)
    d.ellipse([cx - r + ring, cy - r + ring, cx + r - ring, cy + r - ring], fill=fill)
    inner = r - ring
    if kind == 'update':
        arrow_down(d, cx, cy, inner * 0.80, WHITE)
    else:
        gear(d, cx, cy, inner * 0.78, WHITE, fill)
    layer = layer.resize((size, size), Image.LANCZOS)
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


for kind, name in (('update', 'update'), ('bg', 'bg')):
    sizes = (16, 24, 32, 48, 64, 128, 256)
    write_ico(os.path.join(HERE, name + '.ico'), [(s, render(kind, s)) for s in sizes])
    big512 = render(kind, 512)
    big512.save(os.path.join(HERE, name + '.png'), optimize=True)
    big512.save(os.path.join(HERE, name + '.icns'), sizes=[(16, 16), (32, 32), (64, 64), (128, 128), (256, 256), (512, 512)])
    print('wrote', name)
