#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build dist
platform="$(uname -m)-apple-macosx13.0"
compiler=(xcrun swiftc -swift-version 5 -target "$platform" -O)
core=(Sources/Core/*.swift)
app="dist/星轨.app"
saver="dist/星轨.saver"
stage="$(mktemp -d "$PWD/build/staging.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
for target in "$stage/星轨.app" "$stage/星轨.saver"; do
    mkdir -p "$target/Contents/"{MacOS,Resources}
    cp Resources/Twilight.png "$target/Contents/Resources/"
done
echo "构建绘图工具与图标…"
mkdir -p "$stage/XingGui.iconset"
"$compiler[@]" Sources/Core/Graphics.swift Tools/Icon.swift -o build/Icon
build/Icon "$stage/XingGui.iconset"
iconutil -c icns "$stage/XingGui.iconset" -o "$stage/星轨.app/Contents/Resources/XingGui.icns"
cp Resources/Twilight.png build/
"$compiler[@]" "$core[@]" Tools/Render.swift -o build/Render
build/Render 640 400 "$stage/星轨.saver/Contents/Resources/thumbnail@2x.png"
build/Render 320 200 "$stage/星轨.saver/Contents/Resources/thumbnail.png"
for style in digital sky; do
    XINGGUI_STYLE="$style" build/Render 640 400 "$stage/星轨.saver/Contents/Resources/$style.png"
done
echo "生成屏保专用图集…"
"$compiler[@]" "$core[@]" Tools/Bake.swift -o build/Bake
build/Bake "$stage/星轨.saver/Contents/Resources"
echo "构建屏幕保护程序…"
cp Resources/Saver.plist "$stage/星轨.saver/Contents/Info.plist"
"$compiler[@]" -whole-module-optimization -module-name XingGuiSaver -parse-as-library -Xlinker -bundle \
    "$core[@]" Sources/Saver/*.swift -o "$stage/星轨.saver/Contents/MacOS/XingGuiSaver"
codesign --force --sign - "$stage/星轨.saver"
echo "构建桌面应用…"
cp Resources/App.plist "$stage/星轨.app/Contents/Info.plist"
ditto "$stage/星轨.saver" "$stage/星轨.app/Contents/Resources/星轨.saver"
"$compiler[@]" -module-name XingGui "$core[@]" Sources/App/*.swift -o "$stage/星轨.app/Contents/MacOS/XingGui"
codesign --force --sign - "$stage/星轨.app"
for target in "$app" "$saver"; do
    name="$(basename "$target")"
    codesign --verify --deep --strict "$stage/$name"
    if [[ -e "$target" ]]; then mv "$target" "$stage/previous-$name"; fi
    mv "$stage/$name" "$target"
done
echo "完成：$PWD/dist/星轨.app 与 星轨.saver"
