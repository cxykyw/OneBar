# OneBar

一个轻量的 macOS 菜单栏工具，从网速监控起步，逐步集成更多实用功能。

- **内存占用**: ~15 MB
- **零依赖**: 编译过的独立二进制
- **自动隐藏 Dock 图标**

<div align="center">
  <img src="assets/onebar-logo.svg" width="256" alt="OneBar Logo">
</div>

## 功能

- 📊 **实时网速** — 菜单栏显示上传/下载速度，点击查看各接口详情
- 📦 **流量统计** — 记录本次启动的累计上传/下载数据量
- ⌨️ **快捷键大全** — 分类展示常用 macOS 快捷键，点选即可执行
- 📸 **浮光截图** — 完整的截图 + 标注工具
  - **截图方式**: 区域截图 / 全屏截图 / 窗口截图 / 延时截图 (3/5/10秒)
  - **标注工具**: 矩形、椭圆、箭头、直线、自由笔、文字、高亮、马赛克、步骤编号
  - **编辑**: 撤销 / 修改颜色 / 调整粗细 / 拖动已添加的标注
  - **输出**: 保存为 PNG / 复制到剪贴板
  - **历史**: 截图自动存档，支持重新编辑
- ⏱ **自动刷新** — 每秒更新

## 文件结构

```
macos-wifi/
├── OneBar/
│   ├── main.swift              # 主入口 + 菜单 + 网络/系统/剪贴板
│   ├── ScreenshotModels.swift  # 截图数据结构 (工具枚举、标注元素、历史记录)
│   ├── CaptureOverlay.swift    # 截图捕获 (区域/全屏/窗口/延时)
│   ├── DrawingTools.swift      # 标注工具状态机 (矩形/箭头/马赛克等)
│   ├── AnnotationEditor.swift  # 标注编辑器 (画布 + 工具栏 + 导出)
│   ├── ScreenshotHistory.swift # 截图历史管理 + 浏览窗口
│   ├── onebar                  # 编译好的二进制
│   └── build.sh                # 编译脚本
├── OneBar.app/                 # .app 应用包
│   └── Contents/
│       ├── Info.plist          # Bundle ID: com.kyw.onebar
│       └── MacOS/
│           └── onebar
├── assets/
│   └── onebar-logo.svg         # 应用图标
├── install_launchagent.sh      # 安装开机自启
├── uninstall_launchagent.sh    # 移除开机自启
└── README.md
```

## 使用方法

### 快速启动

```bash
./OneBar/onebar
```

### 开机自启（推荐）

```bash
bash install_launchagent.sh
```

运行后会在右上角菜单栏显示：`↓ 2.3 MB/s  ↑ 0.5 MB/s`

### 修改后重新编译

```bash
bash OneBar/build.sh
# 然后重新安装开机自启:
bash uninstall_launchagent.sh
bash install_launchagent.sh
```

## 管理命令

```bash
# 查看状态
launchctl print gui/$(id -u)/com.kyw.onebar

# 手动重启
launchctl kickstart gui/$(id -u)/com.kyw.onebar

# 停止（临时）
launchctl bootout gui/$(id -u)/com.kyw.onebar.plist

# 查看日志
tail -f /tmp/onebar.log

# 取消开机自启
bash uninstall_launchagent.sh
```

## 系统要求

- macOS 11.0+
- 如需重新编译，需要 Xcode Command Line Tools (`xcode-select --install`)