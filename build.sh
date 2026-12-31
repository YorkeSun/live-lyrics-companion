#!/bin/bash
# 构建「直播歌词伴侣」.app（零依赖，只用系统 SDK）
set -euo pipefail
cd "$(dirname "$0")"

APP="build/直播歌词伴侣.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "[1/4] 编译 Swift ..."
swiftc -O -wmo -o "$APP/Contents/MacOS/LyricBridge" \
  Sources/main.swift \
  Sources/AppDelegate.swift \
  Sources/Models.swift \
  Sources/StyleSettings.swift \
  Sources/LyricParser.swift \
  Sources/HTTP.swift \
  Sources/QRC.swift \
  Sources/MediaRemoteMonitor.swift \
  Sources/LyricService.swift \
  Sources/HTTPServer.swift \
  Sources/ControlWindow.swift \
  Sources/Providers/NetEaseProvider.swift \
  Sources/Providers/QQProvider.swift \
  Sources/Providers/SodaProvider.swift \
  -framework AppKit -framework Foundation -framework Network -framework WebKit

echo "[2/4] 拷贝资源 ..."
cp Resources/overlay_v6.html "$APP/Contents/Resources/overlay.html"
cp Resources/panel_v5.html "$APP/Contents/Resources/panel.html"
cp Resources/mediaremote-adapter.pl "$APP/Contents/Resources/"
cp -R Resources/MediaRemoteAdapter.framework "$APP/Contents/Resources/"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Resources/AppIcon-1024.png "$APP/Contents/Resources/AppIcon-1024.png"

echo "[3/4] 临时签名 ..."
codesign --force --deep --sign - "$APP"

echo "[4/4] 完成: $APP"
