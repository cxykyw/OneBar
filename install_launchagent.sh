#!/bin/bash
# OneBar 开机自启安装脚本
# 用法: bash install_launchagent.sh

PLIST_NAME="com.kyw.onebar.plist"
PLIST_PATH="$HOME/Library/LaunchAgents/$PLIST_NAME"
APP_DIR="$(cd "$(dirname "$0")" && pwd)"
BINARY="$APP_DIR/OneBar.app/Contents/MacOS/onebar"

if [ ! -f "$BINARY" ]; then
    echo "❌ 找不到编译好的二进制: $BINARY"
    echo "   请先运行: bash OneBar/build.sh"
    exit 1
fi

cat > "$PLIST_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.kyw.onebar</string>
    <key>ProgramArguments</key>
    <array>
        <string>$BINARY</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>ThrottleInterval</key>
    <integer>5</integer>
    <key>StandardOutPath</key>
    <string>/tmp/onebar.log</string>
    <key>StandardErrorPath</key>
    <string>/tmp/onebar.err</string>
</dict>
</plist>
EOF

# 加载 LaunchAgent
launchctl bootout gui/$(id -u) "$PLIST_PATH" 2>/dev/null || true
launchctl bootstrap gui/$(id -u) "$PLIST_PATH"

echo "✅ 已安装开机自启: $PLIST_NAME"
echo "   项目路径: $APP_DIR"
echo "   日志:     /tmp/onebar.log"
echo ""
echo "📝 管理命令:"
echo "   启动:  launchctl kickstart gui/$(id -u)/com.kyw.onebar"
echo "   停止:  launchctl bootout gui/$(id -u)/$PLIST_NAME"
echo "   状态:  launchctl print gui/$(id -u)/com.kyw.onebar"
echo "   日志:  tail -f /tmp/onebar.log"
