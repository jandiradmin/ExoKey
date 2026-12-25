#!/bin/bash
# Records docs/media/demo-en.gif and demo-uk.gif from docs/demo/index.html
cd "$(dirname "$0")/.."
tools/.venv/bin/python tools/record_demo.py en && tools/.venv/bin/python tools/record_demo.py uk
# the site shows the same demo as a video (a third of the GIF's size); the GIFs stay for README
for l in en uk; do
  ffmpeg -v error -y -i docs/media/demo-$l.gif -movflags +faststart -pix_fmt yuv420p -c:v libx264 -crf 24 -preset slow docs/media/exokey-demo-$l.mp4
  ffmpeg -v error -y -ss 3 -i docs/media/demo-$l.gif -frames:v 1 -quality 85 docs/media/exokey-demo-$l.webp
done
