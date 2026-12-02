"""Draws every ArshiaVPN icon from one mark: a bold geometric "A" made of two
emerald (#10B981) strokes, a keyhole in its crossbar, on a black/graphite
glass tile with a neon green (#39FF14) underglow.

The geometry lives here (built with shapely) and is written out as:

- assets/branding/arshiavpn-mark.svg        the mark alone (vector master)
- assets/branding/arshiavpn-icon.svg        the full icon tile (vector master)
- assets/branding/arshiavpn-icon-1024.png   the tile, 1024 px
- assets/branding/play-store-512.png        Google Play's 512 px icon (full bleed)
- assets/logo.png                           the mark with its glow, 512 px
- lib/ui/brand_mark.dart                    the mark's outline for Flutter
- android res: the adaptive icon (vector foreground, background, monochrome),
  legacy ic_launcher / ic_launcher_round PNGs for every density, the
  notification icon, the Quick Settings tile icon, the splash logo, the
  home-screen widget's buttons and the Android TV banner
- ../docs/images/logo.png                   the README's logo

Run from app/ after changing the mark or the colours (needs Pillow, shapely):

    python tool/arshia_icons.py [--previews DIR]
"""

from __future__ import annotations

import argparse
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont
from shapely import affinity
from shapely.geometry import Point, Polygon, box
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

EMERALD = (16, 185, 129)      # #10B981
EMERALD_LIGHT = (92, 242, 190)  # #5CF2BE
EMERALD_DARK = (11, 138, 95)  # #0B8A5F
NEON = (57, 255, 20)          # #39FF14
GRAPHITE = (46, 51, 56)       # #2E3338
INK = (5, 6, 6)               # #050606

# ---------------------------------------------------------------------------
# The mark, in a 1024 x 1024 box.
# ---------------------------------------------------------------------------
TOP, FOOT = 210.0, 840.0
SLOPE = 276.0 / 630.0  # how far a leg moves sideways per unit of height


def _x(x_top: float, y: float, sign: float) -> float:
    return x_top + sign * SLOPE * (y - TOP)


def build_mark(small: bool = False):
    """Returns (mark, dark): the mark, and the dark cut-outs inside it that a
    glow must not fill (keyhole, the moat around the keyhole's ring, the
    slit at the apex). [small] is the variant for icons under ~64 px: no
    moat, and a larger keyhole so it still reads at 24 px."""
    # Left stroke: flat-topped, from the apex down to the left foot.
    left = Polygon([(476, TOP), (566, TOP), (_x(566, FOOT, -1), FOOT), (_x(476, FOOT, -1), FOOT)])
    # Right stroke: starts in a point below the left one's top, separated
    # from it by a slit parallel to the left stroke.
    slit_x = 590.0  # the slit's right edge at TOP (left stroke's inner edge + 24)
    t_tip = (slit_x - 548.0) / (2 * SLOPE)
    t_in = (slit_x - 458.0) / (2 * SLOPE)
    right = Polygon([
        (548 + SLOPE * t_tip, TOP + t_tip),
        (_x(548, FOOT, 1), FOOT),
        (_x(458, FOOT, 1), FOOT),
        (458 + SLOPE * t_in, TOP + t_in),
    ])
    slit = Polygon([(566, TOP - 40), (slit_x, TOP - 40), (_x(slit_x, 420, -1), 420), (_x(566, 420, -1), 420)])
    hull = Polygon([(476, TOP), (548, TOP), (_x(548, FOOT, 1), FOOT), (_x(476, FOOT, -1), FOOT)])

    c = (512.0, 498.0)
    ring_r, moat_r = (92.0, 92.0) if small else (86.0, 102.0)
    moat = Point(c).buffer(moat_r, quad_segs=24)
    legs = unary_union([left, right])
    if not small:
        legs = legs.difference(moat)
    crossbar = box(250, 578, 774, 634).intersection(hull)
    medallion = unary_union([
        Point(c).buffer(ring_r, quad_segs=24),
        box(c[0] - 72, c[1], c[0] + 72, 672),
    ])
    if small:
        keyhole = unary_union([
            Point((512, 482)).buffer(52, quad_segs=24),
            Polygon([(488, 500), (536, 500), (556, 640), (468, 640)]),
        ])
    else:
        keyhole = unary_union([
            Point((512, 488)).buffer(40, quad_segs=24),
            Polygon([(494, 505), (530, 505), (544, 630), (480, 630)]),
        ])
    mark = unary_union([legs, crossbar, medallion]).difference(keyhole)
    dark = unary_union([keyhole, moat.difference(medallion), slit]).difference(mark)
    return mark.buffer(0), dark


MARK, DARK = build_mark()
SMALL_MARK, _ = build_mark(small=True)


def polys(geom):
    if geom.geom_type == "Polygon":
        return [geom]
    return list(geom.geoms)


def fit(geom, size: float, box_size: float = 1024.0, center=None):
    """Scales the mark so its bounding circle (around the bbox centre) has
    diameter [size], centred on [center] (default the middle of box_size)."""
    minx, miny, maxx, maxy = MARK.bounds
    cx, cy = (minx + maxx) / 2, (miny + maxy) / 2
    r = max(((x - cx) ** 2 + (y - cy) ** 2) ** 0.5
            for p in polys(MARK) for x, y in p.exterior.coords)
    k = size / (2 * r)
    tx, ty = center if center else (box_size / 2, box_size / 2)
    g = affinity.translate(geom, -cx, -cy)
    g = affinity.scale(g, k, k, origin=(0, 0))
    return affinity.translate(g, tx, ty), k


def fit_box(geom, width: float, box_size: float, center=None):
    """Scales the mark so its bbox is [width] wide/tall (the larger side)."""
    minx, miny, maxx, maxy = MARK.bounds
    cx, cy = (minx + maxx) / 2, (miny + maxy) / 2
    k = width / max(maxx - minx, maxy - miny)
    tx, ty = center if center else (box_size / 2, box_size / 2)
    g = affinity.translate(geom, -cx, -cy)
    g = affinity.scale(g, k, k, origin=(0, 0))
    return affinity.translate(g, tx, ty), k


def _fmt(v: float, nd: int) -> str:
    s = f"{v:.{nd}f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def path_data(geom, nd: int = 2) -> str:
    """SVG / VectorDrawable path data; outer rings clockwise, holes
    counter-clockwise, so both nonzero and evenodd fill it right."""
    out = []
    for p in polys(geom):
        p = orient(p, sign=-1.0)  # y points down: CW on screen
        for ring in [p.exterior, *p.interiors]:
            pts = list(ring.coords)[:-1]
            out.append("M" + "L".join(f"{_fmt(x, nd)},{_fmt(y, nd)}" for x, y in pts) + "Z")
    return "".join(out)


# ---------------------------------------------------------------------------
# Raster rendering (Pillow).
# ---------------------------------------------------------------------------
SS = 4


def mask_of(geom, size: int, ss: int = SS) -> Image.Image:
    """An L mask of [geom] (in [size] px coordinates), antialiased."""
    big = Image.new("L", (size * ss, size * ss), 0)
    d = ImageDraw.Draw(big)
    for p in polys(geom):
        d.polygon([(x * ss, y * ss) for x, y in p.exterior.coords], fill=255)
        for h in p.interiors:
            d.polygon([(x * ss, y * ss) for x, y in h.coords], fill=0)
    return big.resize((size, size), Image.LANCZOS)


def vgradient(size, stops, y0=0.0, y1=None) -> Image.Image:
    """A vertical RGBA gradient; stops are (t, (r, g, b[, a]))."""
    w, h = size
    y1 = h if y1 is None else y1
    col = Image.new("RGBA", (1, h))
    for y in range(h):
        t = min(1.0, max(0.0, (y - y0) / max(1e-6, (y1 - y0))))
        for i in range(len(stops) - 1):
            (ta, ca), (tb, cb) = stops[i], stops[i + 1]
            if ta <= t <= tb:
                u = (t - ta) / max(1e-6, tb - ta)
                ca = ca + (255,) * (4 - len(ca))
                cb = cb + (255,) * (4 - len(cb))
                col.putpixel((0, y), tuple(int(ca[j] + (cb[j] - ca[j]) * u) for j in range(4)))
                break
    return col.resize((w, h))


def colored(mask: Image.Image, color, alpha: float = 1.0) -> Image.Image:
    layer = Image.new("RGBA", mask.size, color + (0,))
    layer.putalpha(mask.point(lambda v: int(v * alpha)))
    return layer


def render_mark(size: int, mark_px: float, glow: float = 1.0, center=None) -> Image.Image:
    """The glowing mark on transparent, [size] px, mark's bounding circle
    [mark_px] across (the simpler variant when it is small)."""
    g, _ = fit(SMALL_MARK if mark_px < 60 else MARK, mark_px, size, center)
    m = mask_of(g, size)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    if glow > 0:
        for radius, color, a in ((0.075, NEON, 0.55), (0.03, NEON, 0.55), (0.012, EMERALD, 0.9)):
            halo = m.filter(ImageFilter.GaussianBlur(max(0.6, mark_px * radius)))
            out.alpha_composite(colored(halo, color, a * glow))
    minx, miny, maxx, maxy = g.bounds
    grad = vgradient((size, size), [(0, EMERALD_LIGHT), (0.45, EMERALD), (1, EMERALD_DARK)], miny, maxy)
    grad.putalpha(m)
    out.alpha_composite(grad)
    # A thin highlight on the upper edges: the mark minus itself moved down.
    off = max(1, round(mark_px * 0.012))
    shifted = ImageChops.offset(m, 0, off)
    hl = ImageChops.subtract(m, shifted)
    out.alpha_composite(colored(hl, (200, 255, 230), 0.35))
    return out


def render_tile(size: int, shape: str = "rounded", mark_scale: float = 0.94) -> Image.Image:
    """The full icon: glass tile, underglow, glowing mark. shape is
    'rounded', 'circle' or 'square' (full bleed)."""
    s = size
    shape_mask = Image.new("L", (s * SS, s * SS), 0)
    d = ImageDraw.Draw(shape_mask)
    if shape == "rounded":
        d.rounded_rectangle([0, 0, s * SS - 1, s * SS - 1], radius=int(s * SS * 0.2), fill=255)
    elif shape == "circle":
        d.ellipse([0, 0, s * SS - 1, s * SS - 1], fill=255)
    else:
        d.rectangle([0, 0, s * SS, s * SS], fill=255)
    shape_mask = shape_mask.resize((s, s), Image.LANCZOS)

    tile = vgradient((s, s), [(0, GRAPHITE), (0.55, (11, 12, 13)), (1, INK)])
    # Glass sheen: a soft diagonal band over the upper left.
    sheen = Image.new("L", (s, s), 0)
    ImageDraw.Draw(sheen).polygon([(0, 0), (s * 0.95, 0), (0, s * 0.62)], fill=26)
    tile.alpha_composite(colored(sheen.filter(ImageFilter.GaussianBlur(s * 0.03)), (255, 255, 255), 1.0))
    # Neon underglow along the bottom, and a faint spill under the mark.
    under = Image.new("L", (s, s), 0)
    ImageDraw.Draw(under).ellipse([s * 0.08, s * 0.86, s * 0.92, s * 1.10], fill=255)
    tile.alpha_composite(colored(under.filter(ImageFilter.GaussianBlur(s * 0.07)), NEON, 0.55))
    spill = Image.new("L", (s, s), 0)
    ImageDraw.Draw(spill).ellipse([s * 0.25, s * 0.45, s * 0.75, s * 0.85], fill=255)
    tile.alpha_composite(colored(spill.filter(ImageFilter.GaussianBlur(s * 0.1)), EMERALD, 0.18))
    tile.alpha_composite(render_mark(s, s * mark_scale, center=(s / 2, s * 0.52)))
    # Rim: a hairline lighter edge.
    if shape != "square" and s >= 64:
        rim = Image.new("L", (s * SS, s * SS), 0)
        rd = ImageDraw.Draw(rim)
        w = max(SS, int(s * SS * 0.006))
        if shape == "rounded":
            rd.rounded_rectangle([0, 0, s * SS - 1, s * SS - 1], radius=int(s * SS * 0.2), outline=255, width=w)
        else:
            rd.ellipse([0, 0, s * SS - 1, s * SS - 1], outline=255, width=w)
        tile.alpha_composite(colored(rim.resize((s, s), Image.LANCZOS), (90, 98, 106), 0.7))
    out = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    out.paste(tile, (0, 0), shape_mask)
    return out


# ---------------------------------------------------------------------------
# Vector outputs.
# ---------------------------------------------------------------------------
HEADER = '<?xml version="1.0" encoding="utf-8"?>\n'
VEC = ('<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
       '    xmlns:aapt="http://schemas.android.com/aapt"\n'
       '    android:width="{w}dp"\n    android:height="{h}dp"\n'
       '    android:viewportWidth="{vw}"\n    android:viewportHeight="{vh}">\n')


def _hex(rgb, a=255):
    return "#%02X%02X%02X%02X" % ((a,) + tuple(rgb))


def glow_paths(geom_fn, k_unit: float, nd: int) -> str:
    """Soft glow behind the mark for VectorDrawables: three outward
    buffers of the mark at low alpha, keeping the keyhole, the moat and
    the slit dark. geom_fn maps a 1024-box geometry to the viewport; k_unit
    is viewport units per 1024-box unit."""
    out = []
    for d, a, col in ((34, 0x14, NEON), (20, 0x22, NEON), (9, 0x44, EMERALD)):
        halo = MARK.buffer(d, quad_segs=6).difference(MARK).difference(DARK.buffer(2))
        out.append(f'    <path android:fillColor="{_hex(col, a)}"\n'
                   f'        android:pathData="{path_data(geom_fn(halo), nd)}" />\n')
    return "".join(out)


def mark_fill_path(geom, nd: int, y0: float, y1: float, cx: float) -> str:
    return (f'    <path android:pathData="{path_data(geom, nd)}">\n'
            '        <aapt:attr name="android:fillColor">\n'
            f'            <gradient android:type="linear" android:startX="{_fmt(cx, 2)}" android:startY="{_fmt(y0, 2)}"\n'
            f'                android:endX="{_fmt(cx, 2)}" android:endY="{_fmt(y1, 2)}">\n'
            f'                <item android:offset="0" android:color="{_hex(EMERALD_LIGHT)}" />\n'
            f'                <item android:offset="0.45" android:color="{_hex(EMERALD)}" />\n'
            f'                <item android:offset="1" android:color="{_hex(EMERALD_DARK)}" />\n'
            '            </gradient>\n'
            '        </aapt:attr>\n'
            '    </path>\n')


def adaptive_foreground() -> str:
    # The launcher's safe zone is the middle 66 dp circle of 108 dp; the mark's
    # bounding circle is 60 dp so the glow's core stays inside it too.
    fn = lambda g: fit(g, 60, 108)[0]  # noqa: E731
    g = fn(MARK)
    minx, miny, maxx, maxy = g.bounds
    return (HEADER + "<!-- The adaptive icon's foreground: the emerald A with the keyhole in its\n"
            "     crossbar and a soft neon glow, inside the 66 dp safe zone.\n"
            "     Made by tool/arshia_icons.py (assets/branding/arshiavpn-mark.svg). -->\n"
            + VEC.format(w=108, h=108, vw=108, vh=108)
            + glow_paths(fn, 0, 2)
            + mark_fill_path(g, 2, miny, maxy, 54)
            + "</vector>\n")


def adaptive_background() -> str:
    return (HEADER + "<!-- The adaptive icon's background: polished black/graphite glass with a\n"
            "     neon green underglow. Made by tool/arshia_icons.py. -->\n"
            + VEC.format(w=108, h=108, vw=108, vh=108)
            + '    <path android:pathData="M0,0h108v108h-108z">\n'
            '        <aapt:attr name="android:fillColor">\n'
            '            <gradient android:type="linear" android:startX="54" android:startY="0" android:endX="54" android:endY="108">\n'
            f'                <item android:offset="0" android:color="{_hex(GRAPHITE)}" />\n'
            '                <item android:offset="0.55" android:color="#FF0B0C0D" />\n'
            f'                <item android:offset="1" android:color="{_hex(INK)}" />\n'
            '            </gradient>\n'
            '        </aapt:attr>\n'
            '    </path>\n'
            '    <path android:pathData="M0,0L103,0L0,67Z">\n'
            '        <aapt:attr name="android:fillColor">\n'
            '            <gradient android:type="linear" android:startX="0" android:startY="0" android:endX="40" android:endY="60"\n'
            '                android:startColor="#14FFFFFF" android:endColor="#00FFFFFF" />\n'
            '        </aapt:attr>\n'
            '    </path>\n'
            '    <path android:pathData="M0,0h108v108h-108z">\n'
            '        <aapt:attr name="android:fillColor">\n'
            '            <gradient android:type="radial" android:centerX="54" android:centerY="112" android:gradientRadius="52">\n'
            f'                <item android:offset="0" android:color="{_hex(NEON, 0x70)}" />\n'
            f'                <item android:offset="0.5" android:color="{_hex(NEON, 0x22)}" />\n'
            f'                <item android:offset="1" android:color="{_hex(NEON, 0)}" />\n'
            '            </gradient>\n'
            '        </aapt:attr>\n'
            '    </path>\n'
            '    <path android:pathData="M0,0h108v108h-108z">\n'
            '        <aapt:attr name="android:fillColor">\n'
            '            <gradient android:type="radial" android:centerX="54" android:centerY="64" android:gradientRadius="34">\n'
            f'                <item android:offset="0" android:color="{_hex(EMERALD, 0x26)}" />\n'
            f'                <item android:offset="1" android:color="{_hex(EMERALD, 0)}" />\n'
            '            </gradient>\n'
            '        </aapt:attr>\n'
            '    </path>\n'
            "</vector>\n")


def white_vector(comment: str, dp: float, view: float, mark_size: float, by_box: bool = False,
                 small: bool = False) -> str:
    m = SMALL_MARK if small else MARK
    g = (fit_box(m, mark_size, view)[0] if by_box else fit(m, mark_size, view)[0])
    return (HEADER + f"<!-- {comment}\n     Made by tool/arshia_icons.py. -->\n"
            + VEC.format(w=_fmt(dp, 2), h=_fmt(dp, 2), vw=_fmt(view, 2), vh=_fmt(view, 2))
            + f'    <path android:fillColor="#FFFFFFFF"\n        android:pathData="{path_data(g, 2)}" />\n'
            + "</vector>\n")


def widget_button(state: str) -> str:
    """The home-screen widget's round button with the mark in the state's
    colour (off: steel, on: emerald with glow, connecting: amber)."""
    halo_c, rim_c, mark_c, note = {
        "off": ("#22000000", "#FF4A515B", "#FF9AA3AD", "off: a graphite metal disc with a\n     steel rim and the A-keyhole mark"),
        "on": ("#4410B981", None, "#FF34E3A2", "connected: a graphite metal disc with a\n     glowing emerald rim and the A-keyhole mark"),
        "connecting": ("#2210B981", None, "#FFF5B83D", "connecting: a graphite metal disc with\n     an amber rim and the A-keyhole mark"),
    }[state]
    src = os.path.join(RES, "drawable", f"widget_button_{state}.xml")
    with open(src, encoding="utf-8") as f:
        old = f.read()
    # Keep the disc (everything before the old mark's group), replace the mark.
    head = old.split("    <group", 1)[0] if "    <group" in old else old.split("    <!-- mark -->", 1)[0]
    head = head.split("<vector", 1)[1]
    g = fit_box(MARK, 46, 96, center=(48, 49))[0]
    glow = ""
    if state == "on":
        halo = fit_box(MARK.buffer(18, quad_segs=6).difference(MARK).difference(DARK.buffer(2)), 46, 96, center=(48, 49))[0]
        # fit_box scales by MARK's bbox, so the buffered halo lines up.
        glow = f'    <path android:fillColor="#3339FF14" android:pathData="{path_data(halo, 2)}" />\n'
    return (HEADER + f"<!-- ArshiaVPN 2 home-screen widget, {note}.\n"
            "     Gradients need API 24 (minSdk 26). Mark by tool/arshia_icons.py. -->\n"
            + "<vector" + head
            + "    <!-- mark -->\n" + glow
            + f'    <path android:fillColor="{mark_c}" android:pathData="{path_data(g, 2)}" />\n'
            + "</vector>\n")


def svg_mark() -> str:
    g = MARK
    minx, miny, maxx, maxy = g.bounds
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">
  <!-- ArshiaVPN's mark: a geometric A of two emerald strokes with a keyhole
       in its crossbar. Vector master; every icon is made from the same
       geometry by app/tool/arshia_icons.py. -->
  <defs>
    <linearGradient id="emerald" x1="0" y1="{_fmt(miny, 1)}" x2="0" y2="{_fmt(maxy, 1)}" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#5CF2BE"/>
      <stop offset="0.45" stop-color="#10B981"/>
      <stop offset="1" stop-color="#0B8A5F"/>
    </linearGradient>
    <filter id="glow" x="-30%" y="-30%" width="160%" height="160%">
      <feGaussianBlur in="SourceAlpha" stdDeviation="34" result="b1"/>
      <feFlood flood-color="#39FF14" flood-opacity="0.55"/>
      <feComposite in2="b1" operator="in" result="g1"/>
      <feGaussianBlur in="SourceAlpha" stdDeviation="9" result="b2"/>
      <feFlood flood-color="#10B981" flood-opacity="0.9"/>
      <feComposite in2="b2" operator="in" result="g2"/>
      <feMerge><feMergeNode in="g1"/><feMergeNode in="g2"/><feMergeNode in="SourceGraphic"/></feMerge>
    </filter>
  </defs>
  <path filter="url(#glow)" fill="url(#emerald)" fill-rule="evenodd"
        d="{path_data(g, 1)}"/>
</svg>
"""


def svg_icon() -> str:
    g = fit(MARK, 1024 * 0.94, 1024, center=(512, 532))[0]
    minx, miny, maxx, maxy = g.bounds
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">
  <!-- The ArshiaVPN app icon: the emerald A-keyhole mark on a black/graphite
       glass tile with a neon green underglow. Vector master of
       arshiavpn-icon-1024.png (app/tool/arshia_icons.py). -->
  <defs>
    <linearGradient id="tile" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#2E3338"/><stop offset="0.55" stop-color="#0B0C0D"/><stop offset="1" stop-color="#050606"/>
    </linearGradient>
    <linearGradient id="sheen" x1="0" y1="0" x2="0.4" y2="0.6">
      <stop offset="0" stop-color="#fff" stop-opacity="0.09"/><stop offset="1" stop-color="#fff" stop-opacity="0"/>
    </linearGradient>
    <radialGradient id="under" cx="512" cy="1060" r="500" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#39FF14" stop-opacity="0.45"/><stop offset="0.5" stop-color="#39FF14" stop-opacity="0.12"/>
      <stop offset="1" stop-color="#39FF14" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="emerald" x1="0" y1="{_fmt(miny, 1)}" x2="0" y2="{_fmt(maxy, 1)}" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#5CF2BE"/><stop offset="0.45" stop-color="#10B981"/><stop offset="1" stop-color="#0B8A5F"/>
    </linearGradient>
    <filter id="glow" x="-30%" y="-30%" width="160%" height="160%">
      <feGaussianBlur in="SourceAlpha" stdDeviation="28" result="b1"/>
      <feFlood flood-color="#39FF14" flood-opacity="0.55"/>
      <feComposite in2="b1" operator="in" result="g1"/>
      <feGaussianBlur in="SourceAlpha" stdDeviation="8" result="b2"/>
      <feFlood flood-color="#10B981" flood-opacity="0.9"/>
      <feComposite in2="b2" operator="in" result="g2"/>
      <feMerge><feMergeNode in="g1"/><feMergeNode in="g2"/><feMergeNode in="SourceGraphic"/></feMerge>
    </filter>
    <clipPath id="r"><rect width="1024" height="1024" rx="205"/></clipPath>
  </defs>
  <g clip-path="url(#r)">
    <rect width="1024" height="1024" fill="url(#tile)"/>
    <path d="M0 0H973L0 635Z" fill="url(#sheen)"/>
    <rect width="1024" height="1024" fill="url(#under)"/>
    <path filter="url(#glow)" fill="url(#emerald)" fill-rule="evenodd" d="{path_data(g, 1)}"/>
  </g>
  <rect x="3" y="3" width="1018" height="1018" rx="203" fill="none" stroke="#5A626A" stroke-opacity="0.7" stroke-width="6"/>
</svg>
"""


def dart_mark() -> str:
    rings = []
    for p in polys(orient_all(MARK)):
        for ring in [p.exterior, *p.interiors]:
            pts = list(ring.coords)[:-1]
            rings.append("    [" + ", ".join(f"{_fmt(x, 1)}, {_fmt(y, 1)}" for x, y in pts) + "],")
    minx, miny, maxx, maxy = MARK.bounds
    return f"""// GENERATED by tool/arshia_icons.py: ArshiaVPN's mark (the A-keyhole).
// Do not edit; change the geometry there and run it again.

part of 'components.dart';

/// The mark's bounds in its 1024-unit box.
const Rect _markBounds = Rect.fromLTRB({_fmt(minx, 1)}, {_fmt(miny, 1)}, {_fmt(maxx, 1)}, {_fmt(maxy, 1)});

/// The mark's outline: rings of x, y pairs (outer rings and holes; fill
/// with [PathFillType.evenOdd]).
// dart format off
const List<List<double>> _markRings = [
{chr(10).join(rings)}
];
// dart format on
"""


def orient_all(g):
    return unary_union([orient(p, sign=-1.0) for p in polys(g)])


# ---------------------------------------------------------------------------

HERE = os.path.dirname(os.path.abspath(__file__))
APP = os.path.dirname(HERE)
RES = os.path.join(APP, "android", "app", "src", "main", "res")
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def write(path: str, text: str):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--previews", help="also write preview PNGs to this directory")
    args = ap.parse_args()

    branding = os.path.join(APP, "assets", "branding")
    os.makedirs(branding, exist_ok=True)
    write(os.path.join(branding, "arshiavpn-mark.svg"), svg_mark())
    write(os.path.join(branding, "arshiavpn-icon.svg"), svg_icon())
    render_tile(1024, "rounded").save(os.path.join(branding, "arshiavpn-icon-1024.png"))
    render_tile(512, "square").save(os.path.join(branding, "play-store-512.png"))
    render_mark(512, 512 * 0.78).save(os.path.join(APP, "assets", "logo.png"))
    write(os.path.join(APP, "lib", "ui", "brand_mark.dart"), dart_mark())

    draw = os.path.join(RES, "drawable")
    write(os.path.join(draw, "ic_launcher_foreground.xml"), adaptive_foreground())
    write(os.path.join(draw, "ic_launcher_background.xml"), adaptive_background())
    write(os.path.join(draw, "ic_launcher_monochrome.xml"), white_vector(
        "The launcher icon's monochrome layer (Android 13+ themed icons): the\n"
        "     A-keyhole mark, as large as the foreground's and centred in the 66 dp\n"
        "     safe zone. The launcher tints it.", 108, 108, 60))
    write(os.path.join(draw, "ic_stat_logo.xml"), white_vector(
        "The notification's small icon: the A-keyhole mark, a white silhouette\n"
        "     on transparent (Android tints it); the small variant, its keyhole\n"
        "     larger so it reads at 24 dp.", 24, 24, 22, by_box=True, small=True))
    write(os.path.join(draw, "ic_qs_tile.xml"), white_vector(
        "The Quick Settings tile's icon: the A-keyhole mark, white on\n"
        "     transparent (the system tints it for on and off); the small variant.",
        24, 24, 20, by_box=True, small=True))
    for state in ("off", "on", "connecting"):
        write(os.path.join(draw, f"widget_button_{state}.xml"), widget_button(state))
    for name, f in DENSITIES.items():
        folder = os.path.join(RES, f"mipmap-{name}")
        os.makedirs(folder, exist_ok=True)
        render_tile(int(48 * f), "rounded").save(os.path.join(folder, "ic_launcher.png"))
        render_tile(int(48 * f), "circle", mark_scale=0.84).save(os.path.join(folder, "ic_launcher_round.png"))
        for old in ("ic_launcher_foreground.png", "ic_launcher_background.png"):
            if os.path.exists(os.path.join(folder, old)):
                os.remove(os.path.join(folder, old))

    banner = render_tile(320, "square").crop((0, 70, 320, 250)).copy()
    banner = Image.new("RGBA", (320, 180), INK + (255,))
    bg = vgradient((320, 180), [(0, GRAPHITE), (0.6, (11, 12, 13)), (1, INK)])
    banner.alpha_composite(bg)
    banner.alpha_composite(render_mark(150, 120), (6, 14))
    font_path = os.path.join(APP, "assets", "fonts", "Inter", "Inter-Bold.ttf")
    try:
        font = ImageFont.truetype(font_path, 34)
    except OSError:
        font = ImageFont.load_default()
    ImageDraw.Draw(banner).text((150, 70), "ArshiaVPN", font=font, fill=(255, 255, 255, 255))
    banner.save(os.path.join(RES, "drawable-xhdpi", "banner.png"))

    docs = os.path.join(os.path.dirname(APP), "docs", "images")
    os.makedirs(docs, exist_ok=True)
    render_tile(512, "rounded").save(os.path.join(docs, "logo.png"))

    if args.previews:
        previews(args.previews)


def previews(out: str):
    os.makedirs(out, exist_ok=True)
    render_tile(512, "rounded").save(os.path.join(out, "icon-512.png"))
    for px in (48, 192):
        render_tile(px, "rounded").save(os.path.join(out, f"icon-{px}.png"))
        render_tile(px, "circle", mark_scale=0.84).save(os.path.join(out, f"icon-round-{px}.png"))
    # Small sizes blown up (nearest) to judge legibility.
    sheet = Image.new("RGBA", (4 * 200 + 50, 230), (235, 235, 235, 255))
    for i, px in enumerate((24, 32, 48, 72)):
        t = render_tile(px, "rounded").resize((192, 192), Image.NEAREST)
        sheet.alpha_composite(t, (10 + i * 210, 10))
    sheet.save(os.path.join(out, "small-sizes-zoomed.png"))
    # White silhouettes (notification / QS / monochrome) at real sizes, zoomed.
    sil = Image.new("RGBA", (3 * 210 + 10, 210), (40, 44, 52, 255))
    for i, (px, w) in enumerate(((24, 22), (36, 33), (48, 44))):
        g = fit_box(SMALL_MARK, w, px)[0]
        m = mask_of(g, px)
        t = colored(m, (255, 255, 255)).resize((192, 192), Image.NEAREST)
        sil.alpha_composite(t, (10 + i * 210, 9))
    sil.save(os.path.join(out, "silhouette-24-36-48-zoomed.png"))
    mockup(os.path.join(out, "launcher-mockup.png"))


def mockup(path: str):
    """A phone home screen: the icon among neutral placeholder icons, as an
    adaptive icon in three launcher shapes, plus the themed (monochrome) one."""
    W, H = 1080, 1500
    img = vgradient((W, H), [(0, (36, 52, 84)), (0.5, (54, 42, 82)), (1, (20, 24, 36))])
    d = ImageDraw.Draw(img)
    try:
        font = ImageFont.truetype(os.path.join(APP, "assets", "fonts", "Inter", "Inter-Medium.ttf"), 30)
        big = ImageFont.truetype(os.path.join(APP, "assets", "fonts", "Inter", "Inter-SemiBold.ttf"), 34)
    except OSError:
        font = big = ImageFont.load_default()
    d.text((60, 50), "12:30", font=big, fill=(255, 255, 255))
    icon = 168
    others = [((230, 81, 0), "Mail"), ((25, 118, 210), "Maps"), ((67, 160, 71), "Phone"), ((142, 36, 170), "Music"),
              ((0, 137, 123), "Files"), ((244, 81, 30), "Photos"), ((84, 110, 122), "Settings"), ((216, 27, 96), "Store")]
    cells = [(90 + c * 240, 170 + r * 280) for r in range(3) for c in range(4)]
    labels = []
    for i, (x, y) in enumerate(cells):
        if i == 5:
            t = render_tile(icon, "circle", mark_scale=0.84)
            img.alpha_composite(t, (x, y))
            labels.append((x, y, "ArshiaVPN"))
        elif i == 9:
            t = render_tile(icon, "rounded")
            img.alpha_composite(t, (x, y))
            labels.append((x, y, "ArshiaVPN"))
        elif i == 10:
            # Themed icon (Android 13+): monochrome layer tinted on a pastel disc.
            disc = Image.new("RGBA", (icon, icon), (0, 0, 0, 0))
            ImageDraw.Draw(disc).ellipse([0, 0, icon - 1, icon - 1], fill=(214, 232, 222, 255))
            g = fit(MARK, icon * 60 / 108 * 1.0, icon)[0]
            disc.alpha_composite(colored(mask_of(g, icon), (16, 74, 52)))
            img.alpha_composite(disc, (x, y))
            labels.append((x, y, "Themed"))
        else:
            col, name = others[i % len(others)]
            d.ellipse([x, y, x + icon, y + icon], fill=col + (255,))
            d.ellipse([x + 58, y + 58, x + icon - 58, y + icon - 58], fill=(255, 255, 255, 200))
            labels.append((x, y, name))
    for x, y, name in labels:
        tw = d.textlength(name, font=font)
        d.text((x + icon / 2 - tw / 2, y + icon + 16), name, font=font, fill=(255, 255, 255))
    # Dock with the squircle version.
    d.rounded_rectangle([50, 1180, W - 50, 1420], radius=60, fill=(255, 255, 255, 40))
    for i in range(4):
        x = 110 + i * 240
        if i == 1:
            sq = render_tile(icon, "rounded")
            m = Image.new("L", (icon * 4, icon * 4), 0)
            ImageDraw.Draw(m).rounded_rectangle([0, 0, icon * 4 - 1, icon * 4 - 1], radius=icon * 4 * 0.36, fill=255)
            m = m.resize((icon, icon), Image.LANCZOS)
            out = Image.new("RGBA", (icon, icon), (0, 0, 0, 0))
            out.paste(sq, (0, 0), m)
            img.alpha_composite(out, (x, 1216))
        else:
            col, _ = others[(i + 3) % len(others)]
            d.ellipse([x, 1216, x + icon, 1216 + icon], fill=col + (255,))
    img.convert("RGB").save(path)


if __name__ == "__main__":
    main()
