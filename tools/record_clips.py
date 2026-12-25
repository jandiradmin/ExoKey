#!/usr/bin/env python3
"""Short silent clips of every feature for the site and README, from docs/demo/index.html:
  docs/media/clips/<id>-<lang>.{mp4,webp}      one feature (cards on the landing page); English ones also as .gif (README)
  docs/media/exokey-demo-<lang>.{mp4,webp}     the main demo at the top of the landing page: HERO scenes with captions; demo-<lang>.gif (README)
Usage: tools/.venv/bin/python tools/record_clips.py [ids, comma separated | hero | all] [langs]
The page runs on a virtual clock, so every frame is exact and nothing depends on the speed of the Mac."""
import io, json, pathlib, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from PIL import Image
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
MEDIA = ROOT / "docs/media"
HERO = ["layout", "typos", "ai", "translate", "snippets", "calc"]
FPS, W = 20, 560
CSS = """body{padding:0!important;margin:0}.wrap{gap:0;max-width:none}.top,.nav{display:none!important}.stage{border:0;border-radius:0;height:420px}
.screen{min-height:386px;padding:18px 18px 66px}.doc{min-height:240px;font-size:22px;padding:18px 20px}.keys{right:18px;bottom:16px}.toast{left:18px;bottom:16px;max-width:70%}
*,*::before,*::after{animation:none!important;transition:none!important}.menuitems{display:none}
.cplaque{top:29px}.cbadge{top:28px}.clip{top:118px}.form.tl{top:150px}.screen:has(.subline,.apps) .doc{min-height:168px}
.caption{padding:18px 20px 0;height:170px;min-height:0;box-sizing:border-box}.caption h2{font-size:21px;line-height:1.25}.caption p{font-size:15px;line-height:1.45}"""
BUSY = "4*!!document.querySelector('.form,.clip,.cplaque,.subline')+3*!!document.querySelector('.ghost')+2*!!document.querySelector('.hl')+document.querySelector('.screen').textContent.length/1000"

def gif(mp4, width, fps):
    out = mp4.with_suffix(".gif") if mp4.parent.name == "clips" else MEDIA / mp4.name.replace("exokey-demo", "demo").replace(".mp4", ".gif")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(mp4), "-vf",
                    f"fps={fps},scale={width}:-2:flags=lanczos,split[a][b];[a]palettegen=max_colors=64:stats_mode=diff[p];[b][p]paletteuse=dither=none:diff_mode=rectangle", str(out)], check=True)
    return out

def record(job):
    name, lang, hero = job
    H = 590 if hero else 420
    base = MEDIA / f"exokey-demo-{lang}" if hero else MEDIA / "clips" / f"{name}-{lang}"
    out, pic = base.parent / (base.name + ".mp4"), base.parent / (base.name + ".webp")
    with sync_playwright() as p:
        b = p.chromium.launch(channel="chrome")
        page = b.new_page(viewport={"width": W, "height": H}, device_scale_factor=2)
        page.route("**dredgers.com.ua/**", lambda r: r.abort())
        page.add_init_script(f"localStorage.setItem('exokey-demo-lang','{lang}');let r=7;Math.random=()=>(r=(r*16807)%2147483647)/2147483647")
        page.clock.install()
        page.goto((ROOT / "docs/demo/index.html").as_uri() + "#clip")
        page.add_style_tag(content=CSS + ("" if hero else ".caption{display:none}"))
        page.evaluate("document.fonts.ready"); page.clock.run_for(300)
        ff = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "image2pipe", "-framerate", str(FPS), "-c:v", "png", "-i", "-", "-an", "-c:v", "libx264", "-preset", "slow",
                               "-crf", "27", "-pix_fmt", "yuv420p", "-vf", "scale=840:-2:flags=lanczos", "-movflags", "+faststart", str(out)], stdin=subprocess.PIPE)
        n, best, most = 0, None, -1
        for i, sid in enumerate(HERO if hero else [name]):
            page.evaluate("id => { window.clip(id) }", sid)
            last = png = None
            for _ in range(FPS * 40):
                html = page.evaluate("document.querySelector('.wrap').innerHTML")
                if html != last: png = page.screenshot(); last = html
                ff.stdin.write(png); n += 1
                # the still picture: the busiest moment (a hint or a window on screen); for the main demo from its first scene
                busy = page.evaluate(BUSY)
                if i == 0 and busy >= most: most, best = busy, png
                if page.evaluate("window.clipDone"): break
                page.clock.run_for(1000 // FPS)
            else: raise SystemExit(f"{name}-{lang}: {sid} did not finish")
        ff.stdin.close(); ff.wait(); b.close()
    img = Image.open(io.BytesIO(best)).convert("RGB")
    img.resize((840, round(img.height * 840 / img.width)), Image.LANCZOS).save(pic, quality=82, method=6)
    g = gif(out, 640, 10) if hero else gif(out, 420, 10) if not hero and lang == "en" else None
    return f"{base.name}: {n / FPS:.1f} s, {out.stat().st_size // 1000} KB" + (f", gif {g.stat().st_size // 1000} KB" if g else "")

if __name__ == "__main__":
    if sys.argv[1:2] == ["--one"]:
        print(record((sys.argv[2], sys.argv[3], sys.argv[2] == "hero"))); sys.exit()
    js = (ROOT / "docs/demo/texts.js").read_text()
    ids = json.loads(js[js.index("const IDS = ") + 12:].split(";\n", 1)[0])
    what = sys.argv[1] if len(sys.argv) > 1 else "all"
    langs = sys.argv[2].split(",") if len(sys.argv) > 2 else ["uk", "en", "ru"]
    jobs = [("hero", l, True) for l in langs] if what in ("all", "hero") else []
    if what != "hero": jobs += [(i, l, False) for i in (ids if what == "all" else what.split(",")) for l in langs]
    (MEDIA / "clips").mkdir(parents=True, exist_ok=True)
    def run(job):       # a process of its own for every clip: a stuck browser is stopped and the clip is recorded again
        for _ in range(3):
            try:
                r = subprocess.run([sys.executable, __file__, "--one", job[0], job[1]], capture_output=True, text=True, timeout=60)
                if r.returncode == 0: return r.stdout.strip()
                err = r.stderr[-400:]
            except subprocess.TimeoutExpired: err = "timeout"
        return f"FAILED {job[0]}-{job[1]}: {err}"
    with ThreadPoolExecutor(5) as ex: res = [(print(r, flush=True), r)[1] for r in ex.map(run, jobs)]
    sys.exit(any(r.startswith("FAILED") for r in res))
