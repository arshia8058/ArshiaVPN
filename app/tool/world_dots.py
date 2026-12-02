"""Regenerates lib/servers/world_dots.dart from Natural Earth 1:110m land.

    curl -sSLO https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_110m_land.geojson
    python3 tool/world_dots.py ne_110m_land.geojson > lib/servers/world_dots.dart

Natural Earth data is in the public domain.
"""
import json
import sys

COLS, ROWS = 120, 48
NORTH, SOUTH = 84, -60


def main(path):
    data = json.load(open(path))
    polys = []
    for f in data['features']:
        g = f['geometry']
        polys += [g['coordinates']] if g['type'] == 'Polygon' else g['coordinates']

    def inside(x, y, ring):
        c, j = False, len(ring) - 1
        for i in range(len(ring)):
            xi, yi = ring[i][:2]
            xj, yj = ring[j][:2]
            if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
                c = not c
            j = i
        return c

    def land(x, y):
        return any(inside(x, y, p[0]) and not any(inside(x, y, h) for h in p[1:]) for p in polys)

    rows = []
    for r in range(ROWS):
        lat = NORTH - (r + 0.5) * (NORTH - SOUTH) / ROWS
        rows.append(''.join('#' if land(-180 + (c + 0.5) * 360 / COLS, lat) else '.' for c in range(COLS)))
    print("// Generated from Natural Earth 1:110m land (public domain) by\n"
          "// tool/world_dots.py: one cell per 3 degrees, longitude -180..180,\n"
          "// latitude 84..-60 (equirectangular). '#' is land.\n")
    print(f"const worldDotsCols = {COLS};\nconst worldDotsRows = {ROWS};\n"
          f"const worldDotsNorth = {NORTH}.0;\nconst worldDotsSouth = {SOUTH}.0;\n")
    print("const worldDots = [")
    for r in rows:
        print(f"  '{r}',")
    print("];")


if __name__ == '__main__':
    main(sys.argv[1])
