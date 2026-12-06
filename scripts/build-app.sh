#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product Cockatoo
bin=$(swift build -c release --show-bin-path)
app="$PWD/.build/Cockatoo.app"
iconset="$PWD/.build/Cockatoo.iconset"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$iconset"
install -m 755 "$bin/Cockatoo" "$app/Contents/MacOS/Cockatoo"
cp Packaging/Info.plist "$app/Contents/Info.plist"
cp Sources/Cockatoo/Resources/cockatoo.png "$app/Contents/Resources/"

# Finder 使用系统图标格式。所有尺寸均从同一张原创图标导出。
for points in 16 32 128 256 512; do
    sips -z "$points" "$points" Packaging/icon.png --out "$iconset/icon_${points}x${points}.png" >/dev/null
    pixels=$((points * 2))
    sips -z "$pixels" "$pixels" Packaging/icon.png --out "$iconset/icon_${points}x${points}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/Cockatoo.icns"
codesign --force --sign - --timestamp=none "$app"
printf '%s\n' "$app"
