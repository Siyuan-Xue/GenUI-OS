#!/bin/bash
# 编译并打包。
#   ./build.sh          正式版:dist/GenUI.app
#   ./build.sh --open   打包后打开
#   ./build.sh --debug  调试版:dist/GenUI Debug.app,拍图用(见 tools/screenshots.sh)
#   ./build.sh --test   只跑测试
set -euo pipefail
cd "$(dirname "$0")"
source tools/sdk.sh

configuration=release name=GenUI identifier=com.genui.mac open_after=false
for argument in "$@"; do
  case "$argument" in
    --open) open_after=true ;;
    --debug) configuration=debug name="GenUI Debug" identifier=com.genui.mac.debug ;;
    --test) exec swift test ;;
    *) echo "不认识的参数:$argument" >&2; exit 2 ;;
  esac
done

swift build -c $configuration --product GenUI
products=$(swift build -c $configuration --product GenUI --show-bin-path)
app="dist/$name.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$products/GenUI" "$app/Contents/MacOS/"
cp -RL "$products"/GenUI_*.bundle design/AppIcon.icns tools/zh-Hans.lproj "$app/Contents/Resources/"
rm -rf "$app/Contents/Resources/GenUI_Fixtures.bundle"  # 只有测试用
cp tools/Info.plist "$app/Contents/Info.plist"
plutil -replace CFBundleName -string "$name" "$app/Contents/Info.plist"
plutil -replace CFBundleDisplayName -string "$name" "$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$identifier" "$app/Contents/Info.plist"
codesign --force --sign - "$app"
echo "$PWD/$app"
if $open_after; then open "$app"; fi
