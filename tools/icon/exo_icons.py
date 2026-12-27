"""One icon for all Exo apps: the same tile, frame and dot, only the sign and its colour differ.
tools/.venv/bin/python tools/icon/exo_icons.py OUT_FOLDER [margin]
Writes <app>-ios-1024.png (full square, no transparency: iOS cuts the corners), <app>-mac-1024.png (Apple's Mac grid:
824 pt tile, 100 pt margin) and the .svg of both. `margin`: dark edge between the tile and the white frame, share of the tile."""
import math, pathlib, sys
from playwright.sync_api import sync_playwright

TILE, FRAME = "#161A22", "#F2F4F8"
# sign (drawn around 60,60 on a 120 grid), its scale: every sign fills about the same part of the frame
APPS = {
    "exokey": ("#3DD68C", 1.54, '<path d="M40 49 H78 M69 40 L78 49 L69 58 M80 71 H42 M51 62 L42 71 L51 80" fill="none" stroke="C" stroke-width="7.6" stroke-linecap="round" stroke-linejoin="round"/>'),
    "exoiptools": ("#FFC93D", 1.6, '<path d="M60 46 L44 74 M60 46 L76 74 M44 74 H76" fill="none" stroke="C" stroke-width="5" stroke-linecap="round"/><circle cx="60" cy="46" r="7" fill="C"/><circle cx="44" cy="74" r="7" fill="C"/><circle cx="76" cy="74" r="7" fill="C"/>'),
    "exoscreenshot": ("#A77BFF", 1.12, '<path d="M75 43 C72 37 66.5 34.5 60 34.5 C51.5 34.5 45.5 39.5 45.5 47 C45.5 55 53 57.5 60 59.8 C68 62.4 75 65 75 73 C75 80.8 68.8 85.5 60 85.5 C53 85.5 47.5 82.8 44.5 77" fill="none" stroke="C" stroke-width="11.5" stroke-linecap="round" stroke-linejoin="round"/>'),
    "exocalc": ("#FF8A3D", 1.6, '<path d="M42 50 H78 M42 70 H78" fill="none" stroke="C" stroke-width="10" stroke-linecap="round"/>'),
    "exocommander": ("#4C8DFF", 1.5, '<path d="M43 40 H52 A5 5 0 0 1 57 45 V75 A5 5 0 0 1 52 80 H43 A5 5 0 0 1 38 75 V45 A5 5 0 0 1 43 40 Z M68 40 H77 A5 5 0 0 1 82 45 V75 A5 5 0 0 1 77 80 H68 A5 5 0 0 1 63 75 V45 A5 5 0 0 1 68 40 Z" fill="C"/>'),
    "exogenerator": ("#FF5CA8", 1.68, '<path d="M60 38 C62 52 68 58 82 60 C68 62 62 68 60 82 C58 68 52 62 38 60 C52 58 58 52 60 38 Z" fill="C"/>'),
}

def tile(x, size, r):
    """Apple's icon shape (corners of continuous curvature) as points, clockwise from the middle of the top side."""
    a, b, c, d, e, f = (k * r for k in (1.52866498, 1.08849296, 0.86840694, 0.63149379, 0.37282383, 0.16905956))
    g = 0.07491139 * r
    corner = [((-a, 0), (-b, 0), (-c, 0), (-d, g)), ((-d, g), (-e, f), (-f, e), (-g, d)), ((-g, d), (0, c), (0, b), (0, a))]
    side = [(size / 2 + (size / 2 - a) * t / 200, 0) for t in range(200)]
    for p0, p1, p2, p3 in corner:
        for n in range(200):
            t = n / 200; u = 1 - t
            side.append(tuple((size if q == 0 else 0) + u**3 * p0[q] + 3 * u * u * t * p1[q] + 3 * u * t * t * p2[q] + t**3 * p3[q] for q in (0, 1)))
    side += [(size, a + (size / 2 - a) * t / 200) for t in range(200)]
    pts = []
    for _ in range(4):
        pts += side
        side = [(size - y, x_) for x_, y in side]              # the next side: a quarter turn
    return [(x + px, x + py) for px, py in pts]

def inset(pts, d):
    """The same outline moved inwards by d everywhere."""
    out, n = [], len(pts)
    for i in range(n):
        (ax, ay), (bx, by) = pts[i - 1], pts[(i + 1) % n]
        l = math.hypot(bx - ax, by - ay)
        out.append((pts[i][0] - (by - ay) / l * d, pts[i][1] + (bx - ax) / l * d))
    return out

def path(pts, close=False): return "M" + " L".join(f"{x:.1f} {y:.1f}" for x, y in pts) + (" Z" if close else "")

def svg(app, mac, margin):
    """The white frame repeats the outline of the tile: the dark edge is the same all the way round, at the dot too."""
    color, k, sign = APPS[app]
    x, size, r = (100, 824, 217.3) if mac else (0, 1024, 270)      # iOS and macOS 26+ cut rounder corners than before (measured)
    shape = tile(x, size, r)
    s = size * (1 - 2 * margin) / 112                           # a unit: the frame is 112 wide, its line 12, the dot 16
    edge, c = size * margin, x + size / 2
    line = inset(shape, edge + 6 * s)
    corner = min(range(len(shape)), key=lambda i: (x + size - shape[i][0]) + (shape[i][1] - x) + (0 if shape[i][0] > c > shape[i][1] else 1e6)
                 + abs((x + size - shape[i][0]) - (shape[i][1] - x)))
    dot = inset(shape, edge + 8 * s)[corner]
    far = [math.dist(p, dot) > 17.5 * s for p in line]           # the gap round the dot
    a = next(i for i in range(corner, len(line)) if far[i]); b = next(i for i in range(corner, -1, -1) if far[i])
    frame = line[a:] + line[:b + 1]
    back = f'<path d="{path(shape, True)}" fill="{TILE}"/>' if mac else f'<rect width="1024" height="1024" fill="{TILE}"/>'
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">{back}'
            f'<path d="{path(frame)}" fill="none" stroke="{FRAME}" stroke-width="{12 * s:.2f}" stroke-linecap="round" stroke-linejoin="round"/>'
            f'<circle cx="{dot[0]:.1f}" cy="{dot[1]:.1f}" r="{8 * s:.2f}" fill="{color}"/>'
            f'<g transform="translate({c} {c}) scale({s * k:.4f}) translate(-60 -60)">{sign.replace(chr(34) + "C" + chr(34), chr(34) + color + chr(34))}</g></svg>')

if __name__ == "__main__":
    out = pathlib.Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
    margin = float(sys.argv[2]) if len(sys.argv) > 2 else 0.035
    with sync_playwright() as p:
        b = p.chromium.launch(channel="chrome"); page = b.new_page(viewport={"width": 1024, "height": 1024})
        for app in APPS:
            for mac in (False, True):
                name = f"{app}-{'mac' if mac else 'ios'}-1024"
                s = svg(app, mac, margin)
                (out / f"{name}.svg").write_text(s)
                page.set_content(f"<style>body{{margin:0;background:transparent}}svg{{display:block}}</style>{s}")
                page.screenshot(path=str(out / f"{name}.png"), omit_background=mac)
        b.close()
