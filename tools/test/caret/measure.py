"""Lays out text in headless Chrome; prints each text node's frame and the true caret position at its end (JSON)."""
import json
from playwright.sync_api import sync_playwright
EN = "Hello, thank you for the quick answer. Could you please tell me how long it takes to deliver the parts to California, and what the shipping would cost for two boxes? We would like to order this week if possible."
RU = "Добрый день, спасибо за быстрый ответ. Подскажите, пожалуйста, сколько времени займёт доставка и сколько будет стоить отправка двух коробок? Мы хотели бы сделать заказ на этой неделе, если получится."
JS = """([t,f,s,lh,w,pad,sample])=>{const d=document.createElement('div');d.contentEditable=true;
d.style.cssText=`position:absolute;left:40px;top:40px;width:${w}px;padding:${pad}px;font:${s}px ${f};line-height:${lh};white-space:normal;outline:0`;
d.textContent=sample;document.body.replaceChildren(d);const z=document.createRange();z.selectNodeContents(d.firstChild);const sb=z.getBoundingClientRect();d.textContent=t;const n=d.firstChild,r=document.createRange();r.selectNodeContents(n);
const b=r.getBoundingClientRect(),q=[...r.getClientRects()],c=document.createRange();c.setStart(n,t.length-1);c.setEnd(n,t.length);
const e=[...c.getClientRects()].pop();
return {x:b.x,y:b.y,w:b.width,h:b.height,sw:sb.width,sh:sb.height,cx:e.right,cy:e.y,ch:e.height,lines:new Set(q.map(a=>Math.round(a.y))).size}}"""
out = []
with sync_playwright() as p:
    b = p.chromium.launch(channel="chrome"); page = b.new_page(viewport={"width": 1600, "height": 900}); page.set_content("<body></body>")
    for lang, T in (("en", EN), ("ru", RU)):
        for f in ("Arial, Helvetica, sans-serif", "system-ui", "Georgia"):
            for s in (13, 14, 16, 19.2):
                for lh in ("normal", "1.5"):
                    for w in (420, 760, 1200):
                        for pad in (0, 12):
                            for n, k in ((9, 12), (60, 12), (110, 25), (150, 12), (150, 40), (len(T), 12), (len(T), 40)):
                                t = T[:n].rstrip() + " " * (n % 2)
                                out.append(dict(name=f"{lang} {f[:9]} {s}px lh={lh} w={w} pad={pad} n={n} sample={k}", text=t, sample=T[:k], **page.evaluate(JS, [t, f, s, lh, w, pad, T[:k]])))
    b.close()
print(json.dumps(out))
