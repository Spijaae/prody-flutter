#!/usr/bin/env bash
# Builds the web app and zips it into assets/web_bundle/, so the next Windows or Android
# build serves it to browsers on the same Wi-Fi. Run from the repo root before
# `flutter build apk` / `flutter build windows`.
set -euo pipefail
zip_path="assets/web_bundle/prody_web.zip"
rm -f "$zip_path"   # never bundle an old bundle into the new web build
flutter build web --release --no-web-resources-cdn ${BASE_HREF:+--base-href "$BASE_HREF"}
# The JS build only loads canvaskit (full, and the smaller Chromium variant): leave out the
# wasm-renderer engines (skwasm, wimp), the experimental webparagraph one and debug symbols.
(cd build/web && zip -qr -9 "../../$zip_path" . \
  -x '*.map' -x '*.symbols' -x 'assets/assets/web_bundle/*' \
  -x 'canvaskit/skwasm*' -x 'canvaskit/wimp*' -x 'canvaskit/webparagraph/*')
echo "Bundled $(du -h "$zip_path" | cut -f1) web app into $zip_path"
