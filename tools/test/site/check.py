"""Checks the ExoKey pages in Chrome: tools/.venv/bin/python tools/test/site/check.py [folder for screenshots]
Statistics are blocked, so a check is never counted as visits."""
import functools, http.server, json, pathlib, re, sys, threading, urllib.parse
from playwright.sync_api import sync_playwright
ROOT = pathlib.Path(__file__).resolve().parents[3] / "docs"
SHOTS = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else None
SITE = "https://exokey.top"
class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(H, directory=str(ROOT)))
threading.Thread(target=srv.serve_forever, daemon=True).start()
B = f"http://127.0.0.1:{srv.server_port}"
PAGES = ["/", "/en/", "/ru/", "/guide/", "/guide/uk/", "/guide/ru/", "/privacy/", "/en/privacy/", "/ru/privacy/", "/konverter-rozkladky/",
         "/en/wrong-keyboard-layout/", "/ru/konverter-raskladki/", "/porivniannia/", "/en/compare/", "/ru/sravnenie/"]
SERVER_ONLY = ("/download/", "/generator/", "/api/")
bad = []
def ok(c, what):
    if not c: bad.append(what)
alts, table = {}, []
with sync_playwright() as p:
    b = p.chromium.launch(channel="chrome")
    nojs = b.new_context(java_script_enabled=False).new_page()
    ctx = b.new_context(viewport={"width": 360, "height": 740}, device_scale_factor=2, is_mobile=True)
    ctx.route("**://dredgers.com.ua/**", lambda r: r.abort())
    ctx.grant_permissions(["clipboard-read", "clipboard-write"])
    for path in PAGES:
        r = nojs.goto(B + path, wait_until="domcontentloaded"); ok(r.status == 200, f"{path} {r.status}")
        h = r.text(); g = lambda rx: re.findall(rx, h, re.S)
        lang = g(r'<html lang="(\w+)"')[0]; title = g(r"<title>(.*?)</title>")[0]; desc = g(r'<meta name="description" content="([^"]*)"')
        h1 = [re.sub("<[^>]+>", "", x) for x in g(r"<h1[^>]*>(.*?)</h1>")]
        ok(len(h1) == 1 and len(desc) == 1, f"{path} h1/description count"); ok(g(r'rel="canonical" href="([^"]*)"') == [SITE + path], f"{path} canonical")
        ok(g(r'og:url" content="([^"]*)"') == [SITE + path] and len(g('og:locale"')) == 1, f"{path} og")
        for im in g(r'og:image" content="([^"]*)"'): ok((ROOT / im.replace(SITE + "/", "")).exists(), f"{path} no {im}")
        table.append((path, lang, len(title), title, len(desc[0]), desc[0], h1[0]))
        alts[path] = dict(g(r'rel="alternate" hreflang="([\w-]+)" href="([^"]*)"'))
        for j in g(r'application/ld\+json">(.*?)</script>'): json.loads(j)
        ok(len(nojs.inner_text("body")) > 700, f"{path} little text without JavaScript")
        for i in g(r"<img[^>]*>"): ok("alt=" in i and "width=" in i, f"{path} {i[:80]}")
        for u in set(g(r'(?:href|src|poster)="([^"]+)"')):
            u = u.replace(SITE, "") if u.startswith(SITE) else u
            if not u.startswith("/") or u.startswith("//") or u.startswith(SERVER_ONLY): continue
            q = urllib.parse.urlparse(u).path; f = ROOT / q.lstrip("/")
            ok(f.is_file() or (q.endswith("/") and (f / "index.html").is_file()), f"{path} broken link {u}")
        pg = ctx.new_page(); errs = []
        pg.on("pageerror", lambda e: errs.append(str(e)))
        pg.add_init_script("""window.__cls=0;window.__lcp=0;
          new PerformanceObserver(l=>l.getEntries().forEach(e=>{if(!e.hadRecentInput)__cls+=e.value})).observe({type:'layout-shift',buffered:true});
          new PerformanceObserver(l=>l.getEntries().forEach(e=>__lcp=e.startTime)).observe({type:'largest-contentful-paint',buffered:true});""")
        pg.goto(B + path); pg.wait_for_timeout(700)
        sw = pg.evaluate("document.documentElement.scrollWidth"); ok(sw <= 360, f"{path} horizontal scroll {sw}")
        cls, lcp = pg.evaluate("[__cls, __lcp]"); ok(cls < .1, f"{path} CLS {cls:.3f}"); ok(lcp < 2500, f"{path} LCP {lcp:.0f}")
        ok(not errs, f"{path} {errs}"); ok(pg.evaluate("document.cookie") == "", f"{path} sets a cookie")
        if SHOTS: pg.screenshot(path=str(SHOTS / f"m{path.replace('/', '_')}.png"))
        pg.close()
    for path, a in alts.items():
        ok(set(a) == {"uk", "en", "ru", "x-default"} and SITE + path in a.values(), f"{path} hreflang {a}")
        for u in a.values(): ok(alts.get(u.replace(SITE, "")) == a, f"{path} hreflang not mutual: {u}")
    # the converter: typing, direction by itself and by hand, copying; nothing about the text leaves the page
    d = b.new_context(viewport={"width": 1280, "height": 900}); d.route("**://dredgers.com.ua/**", lambda r: r.abort()); d.grant_permissions(["clipboard-read", "clipboard-write"])
    c = d.new_page(); c.goto(B + "/ru/konverter-raskladki/"); c.wait_for_timeout(500); req = []; c.on("request", lambda r: req.append(r.url))
    c.fill("#src", "Ghbdtn? rfr ltkf&"); ok(c.input_value("#out") == "Привет, как дела?", "converter ru")
    c.fill("#src", ""); c.fill("#src", "Цщкдв"); ok(c.input_value("#out") == "World", "converter back")
    c.check("[value=en-uk]"); c.fill("#src", "ghbdsn"); ok(c.input_value("#out") == "привіт", "converter by hand")
    c.click("#copyout"); ok(c.evaluate("navigator.clipboard.readText()") == "привіт", "copy")
    ok(not [u for u in req if not u.startswith(B) and "fonts." not in u], f"requests while converting {req}")
    q = json.dumps(c.evaluate("window._paq"), ensure_ascii=False); ok(q.count("converter_use") == 1 and "ghbd" not in q and "прив" not in q.lower(), f"converter event {q}")
    if SHOTS:
        c.screenshot(path=str(SHOTS / "converter.png"))
    # events, without leaving the page
    c.goto(B + "/en/"); c.wait_for_timeout(300)
    c.evaluate("document.querySelectorAll('a').forEach(a=>a.addEventListener('click',e=>e.preventDefault()))")
    for s in ("[data-dl=hero][href*='releases/download']", "[data-dl=hero][href^='/download/']", ".hero a.btn-ghost", "[data-copy]"): c.click(s)
    acts = [e[2] + " " + e[3] for e in c.evaluate("window._paq") if e[0] == "trackEvent"]; print("events:", acts)
    ok([a.split()[0] for a in acts] == ["download_github", "download_site", "github_open", "brew_copy"], f"events {acts}")
    if SHOTS:
        for n, u in (("home", "/"), ("compare", "/en/compare/"), ("privacy", "/en/privacy/")):
            c.goto(B + u); c.wait_for_timeout(500)
            if n == "home": c.click(".trust summary")
            c.screenshot(path=str(SHOTS / f"{n}.png"))
    b.close()
for t in table:
    note = ("" if 50 <= t[2] <= 60 else " <title length>") + ("" if 140 <= t[4] <= 160 else " <description length>")
    print(f"{t[0]} [{t[1]}] {t[2]} | {t[3]} | {t[4]}{note}")
print("\n".join(["FAIL " + x for x in bad]) or f"all {len(PAGES)} pages passed"); sys.exit(bool(bad))
