"""Pictures for social networks, 1200×630, one per page and language → docs/media/og-*.png. Run: tools/.venv/bin/python tools/site/og.py"""
import pathlib, html
from playwright.sync_api import sync_playwright
OUT = pathlib.Path(__file__).resolve().parents[2] / "docs/media"
T = {
 "home": {"uk": ("ghbdsn", "привіт", "Перемикач розкладки для Mac, який сам виправляє текст", "Безкоштовно · відкритий код · без хмари"),
          "en": ("руддщ", "hello", "The keyboard layout switcher for Mac that fixes your text", "Free · open source · no cloud"),
          "ru": ("ghbdtn", "привет", "Переключатель раскладки для Mac, который сам исправляет текст", "Бесплатно · открытый код · без облака")},
 "converter": {"uk": ("ghbdsn", "привіт", "Набрали текст не в тій розкладці? Виправте онлайн", "Працює у браузері, текст нікуди не надсилається"),
          "en": ("руддщ", "hello", "Typed in the wrong keyboard layout? Fix it online", "Runs in your browser, sends nothing"),
          "ru": ("ghbdtn", "привет", "Набрали текст не в той раскладке? Исправьте онлайн", "Работает в браузере, текст никуда не отправляется")},
 "compare": {"uk": ("ExoKey", "Boomkey · Lang Switcher", "Який перемикач розкладки для Mac обрати", "Порівняння з посиланнями на джерела"),
          "en": ("ExoKey", "Boomkey · Lang Switcher", "Which keyboard layout switcher for Mac to choose", "A comparison with sources"),
          "ru": ("ExoKey", "Boomkey · Lang Switcher", "Какой переключатель раскладки для Mac выбрать", "Сравнение со ссылками на источники")},
}
PAGE = """<!doctype html><meta charset=utf-8><link rel=stylesheet href="https://fonts.googleapis.com/css2?family=Unbounded:wght@700&family=IBM+Plex+Sans:wght@500&family=JetBrains+Mono:wght@500&display=block">
<style>body{{margin:0;width:1200px;height:630px;box-sizing:border-box;padding:64px 72px;background:#0e1013;color:#eef0f3;display:flex;flex-direction:column;justify-content:space-between}}
.t{{font:700 58px/1.18 Unbounded}}.m{{font:500 44px 'JetBrains Mono';color:#98a0ae}}.m s{{text-decoration-color:#ffb547}}.m i{{font-style:normal;color:#ffb547;padding:0 18px}}.m b{{color:#eef0f3;font-weight:500}}
.f{{display:flex;justify-content:space-between;font:500 27px 'IBM Plex Sans';color:#98a0ae}}.f b{{color:#ffb547}}</style>
<div class=m>{pair}</div><div class=t>{t}</div><div class=f><span>{s}</span><b>exokey.top</b></div>"""
with sync_playwright() as p:
    b = p.chromium.launch(channel="chrome"); g = b.new_page(viewport={"width": 1200, "height": 630})
    for name, langs in T.items():
        for l, (a, c, t, s) in langs.items():
            pair = f"<b>{a}</b><i>/</i>{c}" if name == "compare" else f"<s>{a}</s><i>→</i><b>{c}</b>"
            g.set_content(PAGE.format(pair=pair, t=html.escape(t), s=s), wait_until="networkidle"); g.evaluate("document.fonts.ready")
            g.screenshot(path=str(OUT / f"og-{name}-{l}.png"))
    b.close()
