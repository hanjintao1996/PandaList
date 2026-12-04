#!/bin/bash
# 熊猫清单 PandaList 构建脚本
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="熊猫清单"
EXEC_NAME="PandaList"
APP="$ROOT/dist/$APP_NAME.app"
SDK="$(xcrun --show-sdk-path)"

echo "==> 清理"
rm -rf "$ROOT/build"
rm -rf "$APP"
mkdir -p "$ROOT/build" "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "==> 生成图标"
ICONSET="$ROOT/build/AppIcon.iconset"
swiftc -O -o "$ROOT/build/make_icon" "$ROOT/tools/make_icon.swift" -framework AppKit
"$ROOT/build/make_icon" "$ROOT/Assets/AppIcon-source.jpg" "$ICONSET" >/dev/null
iconutil -c icns "$ICONSET" -o "$ROOT/build/AppIcon.icns"
cp "$ROOT/build/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

echo "==> 编译 Swift 源码"
swiftc \
    -parse-as-library \
    -O \
    -sdk "$SDK" \
    -target arm64-apple-macos13.0 \
    -framework SwiftUI \
    -framework AppKit \
    -framework Charts \
    -o "$APP/Contents/MacOS/$EXEC_NAME" \
    "$ROOT/Sources/"*.swift

echo "==> 写入 Info.plist"
cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"
PB=/usr/libexec/PlistBuddy
$PB -c "Set :CFBundleExecutable $EXEC_NAME" "$APP/Contents/Info.plist" >/dev/null
$PB -c "Set :CFBundleName $APP_NAME" "$APP/Contents/Info.plist" >/dev/null
$PB -c "Set :CFBundleDisplayName $APP_NAME" "$APP/Contents/Info.plist" >/dev/null
# 把构建对应的提交号写进版本字段，设置面板里能看到，方便确认装的是哪一版
BUILD_ID="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo dev)"
$PB -c "Set :CFBundleVersion $BUILD_ID" "$APP/Contents/Info.plist" >/dev/null
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> 代码签名（ad-hoc）"
codesign --force --deep --sign - "$APP" 2>/dev/null || true
codesign --verify --deep "$APP" 2>/dev/null || true

echo "==> 完成：$APP"
