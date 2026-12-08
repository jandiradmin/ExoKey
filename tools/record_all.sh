#!/bin/bash
# Records the demo (docs/demo/index.html) into docs/media/demo-{uk,en}.{gif,mp4} and docs/media/how/<lang>-<n>.{mp4,jpg},
# and renders the iPhone/Windows illustrations into docs/media/shots/. Needs Node with Playwright (Chromium) and ffmpeg.
cd "$(dirname "$0")/.."
node tools/record_demo.mjs uk && node tools/record_demo.mjs en && node tools/mockups/render.mjs
