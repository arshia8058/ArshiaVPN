"""Draws every ArshiaVPN icon from one symbol: a shield with a globe inside,
neon green (#39FF14) on pure black, with a soft glow.

The vector source is assets/logo/arshiavpn-logo.svg (same geometry as
here). Run from app/ after changing the symbol or the colours (needs
Pillow):

    python tool/arshia_icons.py

It writes:
- assets/logo.png                       the logo beside the app's name (512 px)
- assets/logo/arshiavpn-icon-1024.png   the store-style tile (1024 px)
- android/app/src/main/res/mipmap-*/ic_launcher.png             legacy icon
- android/app/src/main/res/mipmap-*/ic_launcher_foreground.png  adaptive fg
- android/app/src/main/res/mipmap-*/ic_launcher_background.png  adaptive bg
- android/app/src/main/res/drawable-xhdpi/banner.png            Android TV
- ../docs/images/logo.png               the README's logo
"""

from __future__ import annotations

import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

NEON = (57, 255, 20)
NEON_SOFT = (57, 255, 20, 90)
BLACK = (0, 0, 0)

# Geometry in a 1024 x 1024 box (keep in sync with the SVG).
SHIELD = [
    ("M", (512, 92)),
    ("C", (420, 150), (300, 176), (196, 182)),
    ("L", (196, 470)),
    ("C", (196, 700), (336, 852), (512, 936)),
    ("C", (688, 852), (828, 700), (828, 470)),
    ("L", (828, 182)),
    ("C", (724, 176), (604, 150), (512, 92)),
]
GLOBE_C = (512, 492)
GLOBE_R = 214


def _bezier(p0, p1, p2, p3, n=48):
    pts = []
    for i in range(1, n + 1):
        t = i / n
        u = 1 - t
        x = u**3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t**3 * p3[0]
        y = u**3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t**3 * p3[1]
        pts.append((x, y))
    return pts


def shield_points():
    pts = []
    cur = None
    for seg in SHIELD:
        if seg[0] == "M":
            cur = seg[1]
            pts.append(cur)
        elif seg[0] == "L":
            cur = seg[1]
            pts.append(cur)
        else:
            pts += _bezier(cur, seg[1], seg[2], seg[3])
            cur = seg[3]
    return pts


def draw_symbol(size: int, stroke: float = 34, glow: bool = True,
                color=NEON) -> Image.Image:
    """The symbol alone, transparent background, [size] px square."""
    ss = 4  # supersampling
    big = size * ss
    k = big / 1024
    layer = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    w = max(1, int(stroke * k))

    sh = [(x * k, y * k) for x, y in shield_points()]
    # A faint fill inside the shield gives the "3D" depth.
    d.polygon(sh, fill=(color[0], color[1], color[2], 28))
    d.line(sh + [sh[0], sh[1]], fill=color + (255,), width=w, joint="curve")

    cx, cy, r = GLOBE_C[0] * k, GLOBE_C[1] * k, GLOBE_R * k
    gw = max(1, int(stroke * 0.72 * k))
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=color + (255,), width=gw)
    # Meridians.
    for rx in (r * 0.5,):
        d.ellipse([cx - rx, cy - r, cx + rx, cy + r], outline=color + (255,), width=gw)
    d.line([(cx, cy - r), (cx, cy + r)], fill=color + (255,), width=gw)
    # Parallels: the equator and two chords.
    d.line([(cx - r, cy), (cx + r, cy)], fill=color + (255,), width=gw)
    for dy in (-0.52, 0.52):
        y = cy + dy * r
        half = (r * r - (dy * r) ** 2) ** 0.5 - gw * 0.6
        d.line([(cx - half, y), (cx + half, y)], fill=color + (255,), width=gw)

    out = layer.resize((size, size), Image.LANCZOS)
    if not glow:
        return out
    halo = out.copy().filter(ImageFilter.GaussianBlur(radius=size * 0.035))
    halo2 = out.copy().filter(ImageFilter.GaussianBlur(radius=size * 0.012))
    base = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    base.alpha_composite(halo)
    base.alpha_composite(halo2)
    base.alpha_composite(out)
    return base


def tile(size: int, rounded: bool = True, scale: float = 0.82) -> Image.Image:
    """The symbol on a black (optionally rounded) square."""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    mask = Image.new("L", (size * 4, size * 4), 0)
    md = ImageDraw.Draw(mask)
    if rounded:
        md.rounded_rectangle([0, 0, size * 4 - 1, size * 4 - 1], radius=int(size * 4 * 0.22), fill=255)
    else:
        md.rectangle([0, 0, size * 4, size * 4], fill=255)
    mask = mask.resize((size, size), Image.LANCZOS)
    bg = Image.new("RGBA", (size, size), BLACK + (255,))
    img.paste(bg, (0, 0), mask)
    s = int(size * scale)
    sym = draw_symbol(s)
    img.alpha_composite(sym, ((size - s) // 2, (size - s) // 2))
    return img


DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    app = os.path.dirname(here)
    res = os.path.join(app, "android", "app", "src", "main", "res")
    os.makedirs(os.path.join(app, "assets", "logo"), exist_ok=True)

    draw_symbol(512).save(os.path.join(app, "assets", "logo.png"))
    tile(1024, rounded=False, scale=0.78).save(os.path.join(app, "assets", "logo", "arshiavpn-icon-1024.png"))

    for name, f in DENSITIES.items():
        folder = os.path.join(res, f"mipmap-{name}")
        os.makedirs(folder, exist_ok=True)
        tile(int(48 * f)).save(os.path.join(folder, "ic_launcher.png"))
        fg_size = int(108 * f)
        fg = Image.new("RGBA", (fg_size, fg_size), (0, 0, 0, 0))
        # The launcher's mask keeps the middle 72 dp; the symbol fits in it.
        s = int(fg_size * 0.62)
        fg.alpha_composite(draw_symbol(s), ((fg_size - s) // 2, (fg_size - s) // 2))
        fg.save(os.path.join(folder, "ic_launcher_foreground.png"))
        Image.new("RGBA", (fg_size, fg_size), BLACK + (255,)).save(
            os.path.join(folder, "ic_launcher_background.png"))

    banner = Image.new("RGBA", (320, 180), BLACK + (255,))
    banner.alpha_composite(draw_symbol(132), (14, 24))
    font_path = os.path.join(app, "assets", "fonts", "Inter", "Inter-Bold.ttf")
    try:
        font = ImageFont.truetype(font_path, 34)
    except OSError:
        font = ImageFont.load_default()
    ImageDraw.Draw(banner).text((150, 70), "ArshiaVPN", font=font, fill=(255, 255, 255, 255))
    banner.save(os.path.join(res, "drawable-xhdpi", "banner.png"))

    docs = os.path.join(os.path.dirname(app), "docs", "images")
    os.makedirs(docs, exist_ok=True)
    tile(512, rounded=True).save(os.path.join(docs, "logo.png"))


if __name__ == "__main__":
    main()
