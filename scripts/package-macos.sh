#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
app="dist/Multi Task Master.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
mkdir -p .build/clang-cache
export CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache"
compiler_flags=()
if [[ -n "${MTM_SWIFT_VFS_OVERLAY:-}" ]]; then
    compiler_flags=(-vfsoverlay "$MTM_SWIFT_VFS_OVERLAY" -Xcc -ivfsoverlay -Xcc "$MTM_SWIFT_VFS_OVERLAY")
fi
swiftc -swift-version 6 -O -whole-module-optimization "${compiler_flags[@]}" -target "$(uname -m)-apple-macos14.0" \
    Sources/*.swift -o "$contents/MacOS/MultiTaskMaster"
ditto assets "$contents/Resources/assets"
icon_tmp="$(mktemp -d)"
trap 'rm -f "$icon_tmp"/AppIcon.iconset/*.png; rmdir "$icon_tmp/AppIcon.iconset" "$icon_tmp"' EXIT
iconset="$icon_tmp/AppIcon.iconset"
mkdir "$iconset"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" assets/opossum-coffee.png \
        --out "$iconset/icon_${size}x${size}.png" >/dev/null
    retina=$((size * 2))
    sips -z "$retina" "$retina" assets/opossum-coffee.png \
        --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$contents/Resources/AppIcon.icns"
cat > "$contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "https://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>MultiTaskMaster</string>
    <key>CFBundleIdentifier</key><string>com.lora980.MultiTaskMaster</string>
    <key>CFBundleName</key><string>Multi Task Master</string>
    <key>CFBundleDisplayName</key><string>Multi Task Master</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>AppIcon.icns</string>
    <key>CFBundleShortVersionString</key><string>0.1.1</string>
    <key>CFBundleVersion</key><string>2</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
plutil -lint "$contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
"$contents/MacOS/MultiTaskMaster" --self-test
ditto -c -k --sequesterRsrc --keepParent "$app" "dist/Multi-Task-Master-macOS-$(uname -m).zip"
