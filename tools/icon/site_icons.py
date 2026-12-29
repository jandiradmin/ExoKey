"""The ExoKey icon on the site, from the drawing in exo_icons.py: tools/.venv/bin/python tools/icon/site_icons.py, then node tools/site/build.mjs
Writes docs/favicon.svg, .ico, the .png sizes, and puts the logo (the frame without the tile) into the headers of all pages."""
import io, math, pathlib, re
from PIL import Image
from playwright.sync_api import sync_playwright
from exo_icons import svg

ROOT = pathlib.Path(__file__).resolve().parents[2]
DOCS, MARGIN = ROOT / "docs", 0.035

def simpler(pts, tol):
    """Fewer points, nowhere further than tol from the line (Douglas-Peucker)."""
    if len(pts) < 3: return pts
    (ax, ay), (bx, by) = pts[0], pts[-1]
    l = math.hypot(bx - ax, by - ay) or 1
    d = [abs((bx - ax) * (ay - y) - (ax - x) * (by - ay)) / l for x, y in pts]
    i = max(range(len(pts)), key=d.__getitem__)
    return [pts[0], pts[-1]] if d[i] <= tol else simpler(pts[:i + 1], tol)[:-1] + simpler(pts[i:], tol)

def lighter(s, tol, f=lambda x, y: (x, y), digits=1):
    def one(m):
        if m[1].count(" L") < 100: return m[0]                  # the sign, not an outline
        z = m[1].endswith(" Z")
        pts = [tuple(map(float, p.split())) for p in m[1].removesuffix(" Z")[1:].split(" L")]
        # a closed outline ends where it began: two halves
        h = len(pts) // 2
        pts = simpler(pts[:h + 1], tol)[:-1] + simpler(pts[h:], tol)
        num = lambda v: f"{v:.{digits}f}".rstrip("0").rstrip(".")
        return 'd="M' + " L".join(" ".join(map(num, f(*p))) for p in pts) + (" Z" if z else "") + '"'
    return re.sub(r'd="([^"]*)"', one, s)

full, tile = svg("exokey", False, MARGIN), svg("exokey", True, MARGIN)
tile = lighter(tile, 0.15).replace('viewBox="0 0 1024 1024" width="1024" height="1024"', 'viewBox="100 100 824 824" width="824" height="824"')
(DOCS / "favicon.svg").write_text(tile + "\n")

# the logo in the header: the frame fills 4…116 of a 120 grid, as the old one did
k = 112 / (1024 * (1 - 2 * MARGIN)); off = 4 - 1024 * MARGIN * k
at = lambda x, y: (x * k + off, y * k + off)
body = re.sub(r"<rect[^>]*/>", "", re.sub(r"^<svg[^>]*>|</svg>$", "", lighter(full, 0.4, at, 2)))
body = re.sub(r'stroke-width="([\d.]+)" stroke-linecap="round" stroke-linejoin="round"/><circle cx="([\d.]+)" cy="([\d.]+)" r="([\d.]+)"',
              lambda m: f'stroke-width="{float(m[1]) * k:.2f}" stroke-linecap="round" stroke-linejoin="round"/><circle cx="{at(float(m[2]), 0)[0]:.2f}" cy="{at(0, float(m[3]))[1]:.2f}" r="{float(m[4]) * k:.2f}"', body, count=1)
body = re.sub(r"translate\(512\.0 512\.0\) scale\(([\d.]+)\)", lambda m: f"translate(60 60) scale({float(m[1]) * k:.4f})", body)
logo = f'<svg viewBox="0 0 120 120" aria-hidden="true">{body}</svg>'
old = re.compile(r'<svg viewBox="0 0 120 120" aria-hidden="true">(?:(?!</svg>).)*</svg>')
n = 0
for f in [ROOT / "tools/site/home.html", *DOCS.rglob("*.html")]:
    t = f.read_text(encoding="utf-8"); new, c = old.subn(lambda _: logo, t)
    if new != t: f.write_text(new, encoding="utf-8")
    n += c

with sync_playwright() as p:
    b = p.chromium.launch(channel="chrome")
    def png(s, size):
        page = b.new_page(viewport={"width": size, "height": size})
        page.set_content(f"<style>body{{margin:0;background:transparent}}svg{{display:block;width:{size}px;height:{size}px}}</style>{s}")
        data = page.screenshot(omit_background=True); page.close(); return data
    for name, s, size in [("favicon-16x16", tile, 16), ("favicon-32x32", tile, 32), ("favicon-48x48", tile, 48), ("icon-192", tile, 192), ("icon-512", tile, 512),
                          ("apple-touch-icon", full, 180),
                          # Android cuts a circle out of it: everything inside 80 %
                          ("icon-maskable-512", svg("exokey", False, 0.17), 512)]:
        (DOCS / f"{name}.png").write_bytes(png(s, size))
    b.close()
sizes = [Image.open(DOCS / f"favicon-{s}x{s}.png").convert("RGBA") for s in (48, 32, 16)]
sizes[0].save(DOCS / "favicon.ico", sizes=[(48, 48), (32, 32), (16, 16)], append_images=sizes[1:])
print(f"logo {len(logo)} bytes in {n} headers, favicon.svg {len(tile)} bytes")
