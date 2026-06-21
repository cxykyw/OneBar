#!/bin/bash
# OneBar 开机自启卸载脚本

PLIST_NAME="com.kyw.onebar.plist"
PLIST_PATH="$HOME/Library/LaunchAgents/$PLIST_NAME"

if [ -f "$PLIST_PATH" ]; then
    launchctl bootout gui/$(id -u) "$PLIST_PATH" 2>/dev/null
    rm "$PLIST_PATH"
    echo "✅ 已移除开机自启"
else
    echo "❌ 未安装"
fi