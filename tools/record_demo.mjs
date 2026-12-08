#!/usr/bin/env node
// Records docs/demo/index.html (one full cycle of scenes) into:
//   docs/media/demo-<lang>.gif          — the whole demo (README, hero of the site)
//   docs/media/demo-<lang>.mp4          — the same without the scene buttons, as a video (hero of the site)
//   docs/media/how/<lang>-<n>.mp4       — one clip per scene (the "How it works" section of the site)
//   docs/media/how/<lang>-<n>.jpg       — the last frame of each scene (poster / screenshot)
// Usage: node tools/record_demo.mjs uk|en   (needs Playwright with Chromium, and ffmpeg)
import { createRequire } from "node:module";
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const { chromium } = createRequire(import.meta.url)("playwright"); // global install works too (NODE_PATH)
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const lang = process.argv[2] || "en";
const MEDIA = path.join(ROOT, "docs", "media");
const HOW = path.join(MEDIA, "how");
fs.mkdirSync(HOW, { recursive: true });
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "exokey-rec-"));
const DSF = 2, FPS = 12;

const ff = (...a) => execFileSync("ffmpeg", ["-hide_banner", "-loglevel", "error", "-y", ...a], { stdio: "inherit" });

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 900, height: 1000 }, deviceScaleFactor: DSF });
await page.addInitScript(`try{localStorage.setItem('exokey-demo-lang','${lang}')}catch(e){}`);
await page.goto(pathToFileURL(path.join(ROOT, "docs", "demo", "index.html")).href);
await page.addStyleTag({ content: ".controls{visibility:hidden} body{padding-block:16px 16px}" });
await page.waitForFunction("document.fonts.status==='loaded'");
await page.evaluate("document.getElementById('nav0').click()");
const wrap = await page.locator(".wrap").boundingBox();
const stage = await page.locator(".stage").boundingBox();
const caption = await page.locator(".caption").boundingBox();
const clip = { x: wrap.x - 8, y: wrap.y - 8, width: wrap.width + 16, height: wrap.height + 16 };

const frames = []; // {file, t, scene}
const last = await page.evaluate("document.querySelectorAll('#nav button').length - 1");
let seenLast = false;
const t0 = Date.now();
while (Date.now() - t0 < 300_000) {
  const ts = Date.now();
  // scene index + whether ExoKey's own UI (hint, gray text, translation line, clipboard list, label) is on screen
  const [cur, ui] = await page.evaluate(`[[...document.querySelectorAll('#nav button')].findIndex(b => b.getAttribute('aria-current') === 'true'),
    !!document.querySelector('.cplaque, .subline, .clip, .doc .ghost:not(:empty), .cbadge')]`);
  if (cur === last) seenLast = true;
  if (seenLast && cur === 0) break; // one full cycle
  const file = path.join(tmp, `f${String(frames.length).padStart(5, "0")}.jpg`);
  await page.screenshot({ clip, path: file, type: "jpeg", quality: 92 });
  frames.push({ file, t: ts, scene: cur, ui });
  const wait = 1000 / FPS - (Date.now() - ts);
  if (wait > 0) await page.waitForTimeout(wait);
}
await browser.close();
frames.push({ ...frames[frames.length - 1], t: frames[frames.length - 1].t + 800 });

function concatList(list, name) { // ffmpeg concat file with real frame durations
  const f = path.join(tmp, name);
  let s = "";
  for (let i = 0; i < list.length - 1; i++) s += `file '${list[i].file}'\nduration ${Math.max(0.04, (list[i + 1].t - list[i].t) / 1000).toFixed(3)}\n`;
  s += `file '${list[list.length - 1].file}'\n`;
  fs.writeFileSync(f, s);
  return f;
}

const all = concatList(frames, "all.txt");
// whole demo: GIF (760 px wide, few grays) and MP4
const gif = path.join(MEDIA, `demo-${lang}.gif`);
ff("-f", "concat", "-safe", "0", "-i", all, "-vf",
  "fps=10,scale=760:-1:flags=lanczos,format=gray,format=rgb24,split[a][b];[a]palettegen=max_colors=48:stats_mode=full[p];[b][p]paletteuse=dither=none", gif);
// the video on the site: the Mac screen and the caption, without the scene buttons (the site has its own)
const vh = Math.round((caption.y + caption.height + 12 - clip.y) * DSF) & ~1;
ff("-f", "concat", "-safe", "0", "-i", all, "-vf", `crop=iw:${vh}:0:0,fps=30,scale=1280:-2:flags=lanczos,format=yuv420p`,
  "-c:v", "libx264", "-crf", "28", "-preset", "slow", "-movflags", "+faststart", path.join(MEDIA, `demo-${lang}.mp4`));

// one clip per scene: only the stage (the Mac screen), no captions
const cx = Math.round((stage.x - clip.x) * DSF), cy = Math.round((stage.y - clip.y) * DSF);
const cw = Math.round(stage.width * DSF) & ~1, ch = Math.round(stage.height * DSF) & ~1;
const crop = `crop=${cw}:${ch}:${cx}:${cy}`;
for (let s = 0; s <= last; s++) {
  const part = frames.filter(f => f.scene === s);
  if (part.length < 2) continue;
  const list = concatList(part, `s${s}.txt`);
  ff("-f", "concat", "-safe", "0", "-i", list, "-vf", `${crop},fps=30,scale=960:-2:flags=lanczos,format=yuv420p`,
    "-c:v", "libx264", "-crf", "30", "-preset", "slow", "-an", "-movflags", "+faststart", path.join(HOW, `${lang}-${s + 1}.mp4`));
  // poster / screenshot: the last frame that shows ExoKey's UI, else one shortly before the scene ends
  const withUi = part.filter(f => f.ui);
  const poster = withUi.length ? withUi[withUi.length - 1] : part[Math.max(0, part.length - 1 - Math.round(FPS * 0.4))];
  ff("-i", poster.file, "-vf", `${crop},scale=960:-2:flags=lanczos`, "-q:v", "4", path.join(HOW, `${lang}-${s + 1}.jpg`));
}
fs.rmSync(tmp, { recursive: true, force: true });
console.log(lang, frames.length, "frames,", (fs.statSync(gif).size / 1e6).toFixed(2), "MB gif");
