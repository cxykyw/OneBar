#!/bin/bash
# 编译 OneBar
cd "$(dirname "$0")"

echo "📦 编译中..."
swiftc -O -o onebar \
    main.swift \
    ScreenshotModels.swift \
    CaptureOverlay.swift \
    DrawingTools.swift \
    AnnotationEditor.swift \
    ScreenshotHistory.swift \
    2>&1
if [ $? -eq 0 ]; then
    echo "✅ 编译成功: $(pwd)/onebar"
    ls -lh onebar
    # 同步到 .app 包
    TARGET="$(dirname "$PWD")/OneBar.app/Contents/MacOS/onebar"
    if [ -d "$(dirname "$TARGET")" ]; then
        cp onebar "$TARGET"
        echo "✅ 已同步到 .app 包: $TARGET"
    fi
else
    echo "❌ 编译失败"
    exit 1
fi

# 从 SVG 生成 .icns 图标（如未生成或 SVG 有更新）
ICON_DST="$(dirname "$PWD")/OneBar.app/Contents/Resources/OneBar.icns"
SVG_SRC="$(dirname "$PWD")/assets/onebar-logo.svg"
if [ -f "$SVG_SRC" ] && [ ! -f "$ICON_DST" ]; then
    echo "🎨 生成图标..."
    ICONSET="/tmp/OneBar.iconset"
    mkdir -p "$ICONSET" "$(dirname "$ICON_DST")"
    for pair in "16:icon_16x16.png" "32:icon_16x16@2x.png" "32:icon_32x32.png" "64:icon_32x32@2x.png" "128:icon_128x128.png" "256:icon_128x128@2x.png" "256:icon_256x256.png" "512:icon_256x256@2x.png" "512:icon_512x512.png" "1024:icon_512x512@2x.png"; do
        sz="${pair%%:*}"
        nm="${pair##*:}"
        sips -Z "$sz" -s format png "$SVG_SRC" --out "$ICONSET/$nm" &>/dev/null
    done
    iconutil -c icns "$ICONSET" -o "$ICON_DST" 2>/dev/null
    rm -rf "$ICONSET"
    echo "✅ 图标已生成: $ICON_DST"
fi