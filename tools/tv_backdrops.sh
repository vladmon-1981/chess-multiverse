#!/bin/zsh
# Фоны вселенных для Apple TV (только часть: ONLY="magic:magic:game"): снимки tools/tv_backdrops.html в headless Chrome (нужен tv_scene_server.py на 8010).
set -e
cd "$(dirname "$0")/.."
OUT=ios/ChessMultiverse3D/tvOS/Resources/backdrops
mkdir -p "$OUT"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
TMP=$(mktemp -d)
SPECS=(${=ONLY:-menu:classic:menu classic:classic:game cars:cars:game hospital:hospital:game hockey:hockey:game magic:magic:game})
for spec in $SPECS; do
  name=${spec%%:*}; rest=${spec#*:}; theme=${rest%%:*}; screen=${rest#*:}
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 --window-size=1920,1080 \
    --user-data-dir="$TMP/profile" --screenshot="$TMP/$name.png" \
    "http://localhost:8010/tools/tv_backdrops.html?theme=$theme&screen=$screen" >/dev/null 2>&1
  sips -s format jpeg -s formatOptions 88 "$TMP/$name.png" --out "$OUT/bg-$name.jpg" >/dev/null
  echo "bg-$name.jpg"
done
rm -rf "$TMP"
