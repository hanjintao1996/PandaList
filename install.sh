#!/bin/bash
# 安装「熊猫清单」到 /Applications 并设置登录时自动打开
# 用法：
#   ./install.sh                  构建 + 安装 + 开启开机启动
#   ./install.sh --no-autostart   只安装，不设置开机启动

set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="熊猫清单"
EXEC_NAME="PandaList"
SOURCE_APP="$ROOT/dist/$APP_NAME.app"
TARGET_APP="/Applications/$APP_NAME.app"
AGENT_LABEL="com.pandalist.desktop.autostart"
AGENT_PLIST="$HOME/Library/LaunchAgents/$AGENT_LABEL.plist"
# 旧版本（轻清单 / TickLite）遗留物
LEGACY_APP="/Applications/轻清单.app"
LEGACY_LABEL="com.ticklite.desktop.autostart"
LEGACY_PLIST="$HOME/Library/LaunchAgents/$LEGACY_LABEL.plist"
AUTOSTART=1

for arg in "$@"; do
    case "$arg" in
        --no-autostart) AUTOSTART=0 ;;
        *) echo "未知参数：$arg"; exit 1 ;;
    esac
done

echo "==> 构建"
"$ROOT/build.sh"

if [ ! -d "$SOURCE_APP" ]; then
    echo "构建产物不存在：$SOURCE_APP"
    exit 1
fi

echo "==> 退出正在运行的实例"
pkill -x "$EXEC_NAME" 2>/dev/null || true
pkill -x TickLite 2>/dev/null || true
sleep 1

echo "==> 安装到 /Applications"
rm -rf "$TARGET_APP"
ditto "$SOURCE_APP" "$TARGET_APP"
xattr -dr com.apple.quarantine "$TARGET_APP" 2>/dev/null || true
codesign --force --deep --sign - "$TARGET_APP" >/dev/null 2>&1 || true

echo "==> 清理旧版本"
if [ -d "$LEGACY_APP" ]; then
    rm -rf "$LEGACY_APP"
    echo "    已移除 $LEGACY_APP"
fi
if [ -f "$LEGACY_PLIST" ]; then
    launchctl bootout "gui/$(id -u)/$LEGACY_LABEL" 2>/dev/null || true
    rm -f "$LEGACY_PLIST"
    echo "    已移除旧开机启动项 $LEGACY_LABEL"
fi

if [ "$AUTOSTART" -eq 1 ]; then
    echo "==> 设置登录时自动打开"
    mkdir -p "$HOME/Library/LaunchAgents"
    cat > "$AGENT_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$AGENT_LABEL</string>
	<key>ProgramArguments</key>
	<array>
		<string>/usr/bin/open</string>
		<string>-a</string>
		<string>$TARGET_APP</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>LimitLoadToSessionType</key>
	<string>Aqua</string>
	<key>ProcessType</key>
	<string>Interactive</string>
</dict>
</plist>
PLIST
    plutil -lint "$AGENT_PLIST" >/dev/null
    # 立即在当前会话注册；launchd 域受限时忽略，下次登录仍会由系统加载
    launchctl bootout "gui/$(id -u)/$AGENT_LABEL" 2>/dev/null || true
    launchctl bootstrap "gui/$(id -u)" "$AGENT_PLIST" 2>/dev/null || \
        echo "    （当前会话无法注册，下次登录时由系统自动加载）"
fi

echo "==> 启动"
open -a "$TARGET_APP"
sleep 2
if pgrep -x "$EXEC_NAME" >/dev/null; then
    echo "==> 完成：$TARGET_APP 已安装并运行"
else
    echo "==> 安装完成，但启动失败，请手动双击 $TARGET_APP"
    exit 1
fi

echo
echo "数据目录：~/Library/Application Support/PandaList/"
if [ "$AUTOSTART" -eq 1 ]; then
    echo "开机启动：已开启 —— ${AGENT_PLIST}"
    echo "可随时在应用菜单「熊猫清单 › 登录时自动打开」或 ⌘⇧L 关闭"
else
    echo "开机启动：未设置（如需开启，去掉 --no-autostart 重新运行）"
fi
