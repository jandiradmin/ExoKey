#!/usr/bin/env node
// Renders tools/mockups/index.html into docs/media/shots/<name>.png (1280×800, black and white illustrations).
// Usage: node tools/mockups/render.mjs
import { createRequire } from "node:module";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const { chromium } = createRequire(import.meta.url)("playwright");
const here = path.dirname(fileURLToPath(import.meta.url));
const out = path.resolve(here, "../../docs/media/shots");
fs.mkdirSync(out, { recursive: true });
const b = await chromium.launch();
const page = await b.newPage({ viewport: { width: 700, height: 460 }, deviceScaleFactor: 2 });
for (const shot of ["iphone-en", "iphone-ru", "windows"]) {
  await page.goto(pathToFileURL(path.join(here, "index.html")).href + "?shot=" + shot);
  await page.waitForFunction("document.fonts.status==='loaded'");
  await page.locator("#" + shot).screenshot({ path: path.join(out, shot + ".png") });
  console.log(shot);
}
await b.close();
