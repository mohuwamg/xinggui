#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
[[ -x dist/星轨.app/Contents/MacOS/XingGui ]] || ./build.command
for target in dist/星轨.app dist/星轨.saver dist/星轨.app/Contents/Resources/星轨.saver; do
    plutil -lint "$target/Contents/Info.plist"
    codesign --verify --deep --strict "$target"
done
xcrun swiftc -swift-version 5 Sources/Core/*.swift Tests/ClockTests.swift -o build/ClockTests
TZ=Asia/Shanghai build/ClockTests
xcrun clang -fobjc-arc -framework AppKit -framework ScreenSaver -framework QuartzCore Tests/LoadSaver.m -o build/LoadSaver
build/LoadSaver "$PWD/dist/星轨.saver"
build/LoadSaver "$PWD/dist/星轨.app/Contents/Resources/星轨.saver"
xcrun swiftc -swift-version 5 Sources/Core/*.swift Tests/Visual.swift -o build/Visual
TZ=Asia/Shanghai build/Visual dist/星轨.saver/Contents/Resources

xcrun swiftc -swift-version 5 Sources/Core/*.swift Tests/Displays.swift -o build/Displays
build/Displays
