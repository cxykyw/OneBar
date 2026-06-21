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
- ⏱ **自动刷新** — 每秒更新

## 文件结构

```
macos-wifi/
├── OneBar/
│   ├── main.swift        # 源代码
│   ├── onebar            # 编译好的二进制
│   └── build.sh          # 编译脚本
├── OneBar.app/           # .app 应用包
│   └── Contents/
│       ├── Info.plist    # Bundle ID: com.kyw.onebar
│       └── MacOS/
│           └── onebar
├── assets/
│   └── onebar-logo.svg   # 应用图标
├── install_launchagent.sh    # 安装开机自启
├── uninstall_launchagent.sh  # 移除开机自启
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