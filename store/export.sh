#!/usr/bin/env bash
# Makes the Play Store screenshots and feature graphic in store/out/:
#   1. draws the app screens (store/screens_test.dart -> store/screens/),
#   2. saves each frame of store/frames.html at full size with Chrome,
#   3. turns them into 24-bit PNGs (no transparency, as Play requires) and
#      checks their sizes.
#
# Needs Flutter, Google Chrome and Python 3 with Pillow. Set CHROME or
# PYTHON if they aren't at the default places. Run from anywhere:
#   bash store/export.sh
set -euo pipefail
cd "$(dirname "$0")/.."

CHROME="${CHROME:-C:/Program Files/Google/Chrome/Application/chrome.exe}"
PYTHON="${PYTHON:-python}"

flutter test store/screens_test.dart --update-goldens

mkdir -p store/out
# Chrome on Windows wants a drive path (C:/…); elsewhere pwd is already right.
store="$(cd store && (pwd -W 2>/dev/null || pwd))"
page="file:///${store#/}/frames.html"

shoot() { # file name, frame, width, height
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
    --allow-file-access-from-files --virtual-time-budget=5000 \
    --window-size="$3,$4" --screenshot="$store/out/$1.png" "$page?f=$2" >/dev/null 2>&1
}
shoot 1-number 1 1080 1920
shoot 2-home 2 1080 1920
shoot 3-countries 3 1080 1920
shoot 4-numbers 4 1080 1920
shoot 5-wallet 5 1080 1920
shoot 6-support 6 1080 1920
shoot feature-graphic feature 1024 500

"$PYTHON" -I - "$store/out" <<'EOF'
import os, sys
from PIL import Image

out = sys.argv[1]
want = {f'{n}': (1080, 1920) for n in
        ['1-number', '2-home', '3-countries', '4-numbers', '5-wallet', '6-support']}
want['feature-graphic'] = (1024, 500)
for name, size in want.items():
    path = os.path.join(out, name + '.png')
    image = Image.open(path)
    if image.size != size:
        sys.exit(f'{name}.png is {image.size[0]} x {image.size[1]}, not {size[0]} x {size[1]}')
    image.convert('RGB').save(path, optimize=True)
    kb = os.path.getsize(path) / 1024
    if kb > 8 * 1024:
        sys.exit(f'{name}.png is {kb:.0f} KB; Play allows 8 MB')
    print(f'{name}.png  {size[0]} x {size[1]}  RGB  {kb:.0f} KB')
EOF
