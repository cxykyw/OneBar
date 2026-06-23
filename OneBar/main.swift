import Cocoa
import Darwin

// 排除的虚拟接口
private let virtualPrefixes: Set<String> = [
    "lo", "gif", "stf", "anpi", "ap", "bridge",
    "awdl", "llw", "utun", "vnic", "p2p", "fa0",
]

private func isVirtual(_ name: String) -> Bool {
    for prefix in virtualPrefixes {
        if name.hasPrefix(prefix) { return true }
    }
    return false
}

private func formatSpeed(_ bps: Double) -> String {
    if bps >= 1_000_000 {
        return String(format: "%.1f MB/s", bps / 1_000_000)
    } else if bps >= 1_000 {
        return String(format: "%.1f KB/s", bps / 1_000)
    } else if bps >= 1 {
        return String(format: "%.0f B/s", bps)
    }
    return "0 B/s"
}

private func formatBytes(_ bytes: UInt64) -> String {
    if bytes >= 1_073_741_824 {
        return String(format: "%.2f GB", Double(bytes) / 1_073_741_824)
    } else if bytes >= 1_048_576 {
        return String(format: "%.1f MB", Double(bytes) / 1_048_576)
    } else if bytes >= 1_024 {
        return String(format: "%.1f KB", Double(bytes) / 1_024)
    }
    return "\(bytes) B"
}

/// 截取单行显示文本
private func truncateForMenu(_ text: String, maxLen: Int = 55) -> String {
    let line = text.components(separatedBy: .newlines).first ?? text
    if line.count > maxLen {
        return String(line.prefix(maxLen - 1)) + "…"
    }
    return line
}

/// 内存压力条（10 格）
private func memoryBar(_ percent: Double) -> String {
    let filled = Int((percent / 100) * 10).clamped(to: 0...10)
    let empty = 10 - filled
    return String(repeating: "█", count: filled) + String(repeating: "░", count: empty)
}

private extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int {
        return Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}

// MARK: - 快捷键定义

private struct Shortcut {
    let name: String
    let key: String
    let code: Int?
    let modifiers: [String]

    init(name: String, key: String, modifiers: [String]) {
        self.name = name
        self.key = key
        self.code = nil
        self.modifiers = modifiers
    }

    init(name: String, code: Int, modifiers: [String]) {
        self.name = name
        self.key = ""
        self.code = code
        self.modifiers = modifiers
    }

    var badge: String {
        var s = ""
        for m in modifiers {
            switch m {
            case "command down": s += "⌘"
            case "shift down":   s += "⇧"
            case "option down":  s += "⌥"
            case "control down": s += "⌃"
            default: break
            }
        }
        if let c = code {
            switch c {
            case 49: s += "Space"
            case 53: s += "Esc"
            case 48: s += "Tab"
            case 117: s += "⌦"
            case 123: s += "←"
            case 124: s += "→"
            case 126: s += "↑"
            case 125: s += "↓"
            default: break
            }
        } else {
            s += key.uppercased()
        }
        return s
    }

    var appleScript: String {
        if let c = code {
            if modifiers.isEmpty {
                return "tell application \"System Events\" to key code \(c)"
            }
            return "tell application \"System Events\" to key code \(c) using {\(modifiers.joined(separator: ", "))}"
        }
        if modifiers.isEmpty {
            return "tell application \"System Events\" to keystroke \"\(key)\""
        }
        return "tell application \"System Events\" to keystroke \"\(key)\" using {\(modifiers.joined(separator: ", "))}"
    }
}

private let shortcutCategories: [(name: String, items: [Shortcut])] = [
    ("系统 & 桌面", [
        Shortcut(name: "全屏截图",      key: "3",   modifiers: ["command down", "shift down"]),
        Shortcut(name: "选区截图",      key: "4",   modifiers: ["command down", "shift down"]),
        Shortcut(name: "录屏/截图控制",  key: "5",   modifiers: ["command down", "shift down"]),
        Shortcut(name: "切换 App",      code: 48,   modifiers: ["command down"]),
        Shortcut(name: "快速锁屏",      key: "q",   modifiers: ["command down", "control down"]),
        Shortcut(name: "强制退出",      code: 53,   modifiers: ["command down", "option down"]),
    ]),
    ("访达", [
        Shortcut(name: "新建文件夹",    key: "n",   modifiers: ["command down", "shift down"]),
        Shortcut(name: "移到废纸篓",    code: 117,  modifiers: ["command down"]),
        Shortcut(name: "快速预览",      code: 49,   modifiers: []),
    ]),
    ("浏览器", [
        Shortcut(name: "新建标签",      key: "t",   modifiers: ["command down"]),
        Shortcut(name: "关闭标签",      key: "w",   modifiers: ["command down"]),
        Shortcut(name: "恢复关闭标签",   key: "t",   modifiers: ["command down", "shift down"]),
        Shortcut(name: "选中地址栏",    key: "l",   modifiers: ["command down"]),
        Shortcut(name: "刷新",          key: "r",   modifiers: ["command down"]),
        Shortcut(name: "放大",          key: "=",   modifiers: ["command down"]),
        Shortcut(name: "缩小",          key: "-",   modifiers: ["command down"]),
    ]),
    ("文本编辑", [
        Shortcut(name: "加粗",          key: "b",   modifiers: ["command down"]),
        Shortcut(name: "斜体",          key: "i",   modifiers: ["command down"]),
        Shortcut(name: "下划线",        key: "u",   modifiers: ["command down"]),
        Shortcut(name: "向前删除",      code: 117,  modifiers: []),
    ]),
    ("终端 / 开发", [
        Shortcut(name: "终止命令",      key: "c",   modifiers: ["control down"]),
        Shortcut(name: "清屏",          key: "l",   modifiers: ["control down"]),
        Shortcut(name: "注释开关",      key: "/",   modifiers: ["command down"]),
        Shortcut(name: "复制行",        key: "d",   modifiers: ["command down"]),
        Shortcut(name: "删除行",        code: 117,  modifiers: ["command down"]),
    ]),
]

// MARK: - Network Monitor

final class NetMonitor {
    private var prevBytes: [String: (sent: UInt64, recv: UInt64)] = [:]
    private var prevTime: UInt64 = 0
    private(set) var sessionSent: UInt64 = 0
    private(set) var sessionRecv: UInt64 = 0

    func resetSession() {
        sessionSent = 0
        sessionRecv = 0
    }

    func sample() -> [String: (up: Double, down: Double)] {
        let nowMap = readBytes()
        let now = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)
        let elapsed = Double(now - prevTime) / 1_000_000_000
        guard elapsed > 0 else {
            prevBytes = nowMap; prevTime = now
            return [:]
        }

        var result: [String: (Double, Double)] = [:]
        for (name, (sent, recv)) in nowMap {
            guard !isVirtual(name) else { continue }
            if let (prevSent, prevRecv) = prevBytes[name] {
                let upDelta = (sent &- prevSent) & 0xFFFF_FFFF
                let downDelta = (recv &- prevRecv) & 0xFFFF_FFFF
                result[name] = (max(0, Double(upDelta)) / elapsed, max(0, Double(downDelta)) / elapsed)
                sessionSent += upDelta; sessionRecv += downDelta
            }
        }
        prevBytes = nowMap; prevTime = now
        return result
    }

    private func readBytes() -> [String: (sent: UInt64, recv: UInt64)] {
        var ptr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ptr) == 0, let head = ptr else { return [:] }
        defer { freeifaddrs(head) }

        var result: [String: (UInt64, UInt64)] = [:]
        var current = head
        while true {
            let entry = current.pointee
            if let addr = entry.ifa_addr, addr.pointee.sa_family == AF_LINK, let data = entry.ifa_data {
                let name = String(cString: entry.ifa_name)
                guard result[name] == nil else {
                    if let n = entry.ifa_next { current = n; continue } else { break }
                }
                let raw = UnsafeRawPointer(data)
                let ib = UInt64(raw.load(fromByteOffset: MemoryLayout<if_data>.offset(of: \.ifi_ibytes)!, as: UInt32.self))
                let ob = UInt64(raw.load(fromByteOffset: MemoryLayout<if_data>.offset(of: \.ifi_obytes)!, as: UInt32.self))
                result[name] = (ob, ib)
            }
            guard let next = entry.ifa_next else { break }
            current = next
        }
        return result
    }
}

// MARK: - System Monitor (CPU & Memory)

final class SystemMonitor {
    private var prevTicks: (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)?

    /// CPU 使用率（百分比，0-100）
    func cpuUsage() -> Double {
        var size = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        var info = host_cpu_load_info_data_t()
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &size)
            }
        }
        guard kr == KERN_SUCCESS else { return 0 }

        let u = UInt32(info.cpu_ticks.0), s = UInt32(info.cpu_ticks.1)
        let i = UInt32(info.cpu_ticks.2), n = UInt32(info.cpu_ticks.3)

        guard let p = prevTicks else { prevTicks = (u, s, i, n); return 0 }

        let du = u &- p.user, ds = s &- p.system, di = i &- p.idle, dn = n &- p.nice
        let total = du + ds + di + dn
        prevTicks = (u, s, i, n)
        guard total > 0 else { return 0 }
        return Double(du + ds + dn) / Double(total) * 100
    }

    /// 内存占用（active + wired + compressed ≈ Activity Monitor 的 Memory Used）
    func memoryUsage() -> (used: UInt64, total: UInt64, percent: Double) {
        let total = ProcessInfo.processInfo.physicalMemory

        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        var stats = vm_statistics64_data_t()
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return (0, total, 0) }

        let page = UInt64(vm_kernel_page_size)
        let used = (UInt64(stats.active_count) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
        return (used, total, Double(used) / Double(total) * 100)
    }
}

// MARK: - Clipboard Monitor

final class ClipboardMonitor {
    private var history: [String] = []
    private let maxItems = 20
    private var lastChangeCount = NSPasteboard.general.changeCount

    func check() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChangeCount else { return }
        lastChangeCount = pb.changeCount
        guard let text = pb.string(forType: .string), !text.isEmpty else { return }
        if history.first == text { return }
        history.insert(text, at: 0)
        if history.count > maxItems { history.removeLast() }
    }

    func copyToClipboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        lastChangeCount = pb.changeCount
        if let idx = history.firstIndex(of: text) {
            history.remove(at: idx)
            history.insert(text, at: 0)
        }
    }

    func clear() { history.removeAll() }
    var items: [String] { history }
    var isEmpty: Bool { history.isEmpty }
}

// MARK: - App Delegate

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let monitor = NetMonitor()
    private let sysMonitor = SystemMonitor()
    private let clipboard = ClipboardMonitor()
    private var showAllInterfaces = false

    // 截图相关
    private let captureController = CaptureOverlayController()
    private var editorController: AnnotationEditorController?
    private let historyManager = ScreenshotHistory()
    private var historyBrowser: ScreenshotHistoryBrowser?

    // 菜单项引用（前 7 项固定：品牌，分隔线，网速/流量/系统/内存，分隔线）
    private let fixedItemCount = 7
    private var statusMenu: NSMenu!
    private let netSpeedItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let trafficItem  = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let sysItem      = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let memBarItem   = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let toggleItem   = NSMenuItem(title: "", action: #selector(toggleShowAll), keyEquivalent: "a")

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)

        if let button = statusItem.button { button.title = "⏳ 检测中..." }
        setupMenu()
        tick()

        Timer.scheduledTimer(timeInterval: 1.0, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
    }

    /// 菜单结构只构建一次，后续只改 title
    private func setupMenu() {
        statusMenu = NSMenu()

        // 0: 品牌
        let brand = NSMenuItem(title: "OneBar", action: nil, keyEquivalent: "")
        brand.attributedTitle = NSAttributedString(string: "OneBar  🌐⌨️📋📸🖥️",
            attributes: [.font: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize + 1)])
        statusMenu.addItem(brand)

        // 1: 分隔线
        statusMenu.addItem(.separator())

        // 2–5: 动态项（只改 title，不重建）
        statusMenu.addItem(netSpeedItem)
        statusMenu.addItem(trafficItem)
        statusMenu.addItem(sysItem)
        statusMenu.addItem(memBarItem)

        // 6: 分隔线（固定部分末尾）
        statusMenu.addItem(.separator())

        statusItem.menu = statusMenu
    }

    /// 每秒只更新 title + 重建 6 之后的接口/工具部分
    @objc private func tick() {
        clipboard.check()
        let speeds = monitor.sample()
        var totalUp = 0.0, totalDown = 0.0
        for (_, (up, down)) in speeds { totalUp += up; totalDown += down }

        statusItem.button?.title = "↓ \(formatSpeed(totalDown))  ↑ \(formatSpeed(totalUp))"

        // —— 更新固定项 title ——
        netSpeedItem.title = "📊 实时  ↓ \(formatSpeed(totalDown))  ↑ \(formatSpeed(totalUp))"

        let sent = monitor.sessionSent, recv = monitor.sessionRecv
        if sent > 0 || recv > 0 {
            trafficItem.title = "📦 流量  ↓ \(formatBytes(recv))  ↑ \(formatBytes(sent))"
            trafficItem.isHidden = false
        } else {
            trafficItem.isHidden = true
        }

        let cpu = sysMonitor.cpuUsage()
        let mem = sysMonitor.memoryUsage()
        let cpuStr = cpu > 0 ? String(format: "%.1f%%", cpu) : "检测中…"
        sysItem.title = "🖥️ CPU  \(cpuStr)  |  内存  \(formatBytes(mem.used))/\(formatBytes(mem.total))"

        if mem.percent > 0 {
            memBarItem.title = "  \(memoryBar(mem.percent))  \(String(format: "%.0f", mem.percent))% 使用率"
        }

        // —— 重建 7+ 部分：先删除旧的 ——
        while statusMenu.numberOfItems > fixedItemCount {
            statusMenu.removeItem(at: statusMenu.numberOfItems - 1)
        }

        // —— 接口列表 ——
        let activeNames = speeds.keys.sorted().filter { n in
            guard let (up, down) = speeds[n] else { return false }
            return showAllInterfaces || up > 0.5 || down > 0.5
        }
        if speeds.isEmpty {
            statusMenu.addItem(withTitle: "⏳ 检测中...", action: nil, keyEquivalent: "")
        } else if activeNames.isEmpty {
            statusMenu.addItem(withTitle: "所有接口空闲", action: nil, keyEquivalent: "")
        } else {
            for name in activeNames {
                guard let (up, down) = speeds[name] else { continue }
                statusMenu.addItem(withTitle: up < 1 && down < 1
                    ? "  \(name): 空闲"
                    : "  \(name):  ↓ \(formatSpeed(down))  ↑ \(formatSpeed(up))",
                    action: nil, keyEquivalent: "")
            }
        }
        let idleCount = speeds.keys.count - activeNames.count
        if idleCount > 0 {
            toggleItem.title = showAllInterfaces
                ? "  📌 只显示活跃接口"
                : "  📌 显示所有接口 (\(idleCount) 空闲)"
            toggleItem.target = self
            statusMenu.addItem(toggleItem)
        }

        // —— 工具子菜单 ——
        statusMenu.addItem(.separator())

        let clipItem = NSMenuItem(title: "📋 剪贴板", action: nil, keyEquivalent: "")
        clipItem.submenu = buildClipboardMenu()
        statusMenu.addItem(clipItem)

        let shortcutItem = NSMenuItem(title: "⌨️ 快捷键", action: nil, keyEquivalent: "")
        shortcutItem.submenu = buildShortcutMenu()
        statusMenu.addItem(shortcutItem)

        let screenshotItem = NSMenuItem(title: "📸 截图", action: nil, keyEquivalent: "")
        screenshotItem.submenu = buildScreenshotMenu()
        statusMenu.addItem(screenshotItem)

        // —— 重置 + 退出 ——
        statusMenu.addItem(.separator())
        if sent > 0 || recv > 0 {
            statusMenu.addItem(withTitle: "🔄 重置流量统计", action: #selector(resetStats), keyEquivalent: "r")
        }
        statusMenu.addItem(withTitle: "🚪 退出", action: #selector(quitApp), keyEquivalent: "q")
    }

    @objc private func toggleShowAll() { showAllInterfaces.toggle(); tick() }
    @objc private func resetStats() { monitor.resetSession(); tick() }

    // MARK: - 剪贴板

    @objc private func copyClipboardItem(_ sender: NSMenuItem) {
        guard let text = sender.representedObject as? String else { return }
        clipboard.copyToClipboard(text)
        if let btn = statusItem.button {
            let orig = btn.title
            btn.title = "✅ 已复制"
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { btn.title = orig }
        }
    }

    @objc private func clearClipboard() { clipboard.clear(); tick() }

    private func buildClipboardMenu() -> NSMenu {
        let sub = NSMenu()
        if clipboard.isEmpty {
            let item = NSMenuItem(title: "暂无历史", action: nil, keyEquivalent: "")
            item.attributedTitle = NSAttributedString(string: "暂无历史", attributes: [.foregroundColor: NSColor.tertiaryLabelColor])
            sub.addItem(item)
        } else {
            for text in clipboard.items.prefix(10) {
                let item = NSMenuItem(title: truncateForMenu(text), action: #selector(copyClipboardItem), keyEquivalent: "")
                item.target = self; item.representedObject = text
                sub.addItem(item)
            }
            if clipboard.items.count > 10 {
                let more = NSMenuItem(title: "  ··· 还有 \(clipboard.items.count - 10) 条 ···", action: nil, keyEquivalent: "")
                more.attributedTitle = NSAttributedString(string: "  ··· 还有 \(clipboard.items.count - 10) 条 ···", attributes: [.foregroundColor: NSColor.tertiaryLabelColor])
                sub.addItem(more)
            }
            sub.addItem(.separator())
            let clear = NSMenuItem(title: "🗑 清空历史", action: #selector(clearClipboard), keyEquivalent: "")
            clear.target = self; sub.addItem(clear)
        }
        return sub
    }

    // MARK: - 快捷键

    @objc private func runShortcut(_ sender: NSMenuItem) {
        guard let script = sender.representedObject as? String else { return }
        guard AXIsProcessTrusted() else {
            let alert = NSAlert()
            alert.messageText = "需要辅助功能权限"
            alert.informativeText = "请在 系统设置 → 隐私与安全性 → 辅助功能 中添加 OneBar.app 并勾选。"
            alert.addButton(withTitle: "打开设置")
            alert.addButton(withTitle: "取消")
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            }
            return
        }
        let p = Process(); p.launchPath = "/usr/bin/osascript"; p.arguments = ["-e", script]
        try? p.run()
    }

    private func buildShortcutMenu() -> NSMenu {
        let sub = NSMenu()
        if !AXIsProcessTrusted() {
            sub.addItem(withTitle: "⚠️ 需要辅助功能权限", action: nil, keyEquivalent: "")
            sub.addItem(.separator())
        }
        for cat in shortcutCategories {
            let h = NSMenuItem(title: cat.name, action: nil, keyEquivalent: "")
            h.attributedTitle = NSAttributedString(string: cat.name, attributes: [.font: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize), .foregroundColor: NSColor.secondaryLabelColor])
            sub.addItem(h)
            for sc in cat.items {
                let item = NSMenuItem(title: "  \(sc.badge)  \(sc.name)", action: #selector(runShortcut), keyEquivalent: "")
                item.target = self; item.representedObject = sc.appleScript
                sub.addItem(item)
            }
            sub.addItem(.separator())
        }
        if sub.items.last?.isSeparatorItem == true { sub.removeItem(sub.items.last!) }
        return sub
    }

    @objc private func quitApp() { NSApplication.shared.terminate(nil) }

    // MARK: - 截图

    private func buildScreenshotMenu() -> NSMenu {
        let sub = NSMenu()

        let regionItem = NSMenuItem(title: "区域截图", action: #selector(captureRegion), keyEquivalent: "")
        regionItem.target = self
        sub.addItem(regionItem)

        let fullItem = NSMenuItem(title: "全屏截图", action: #selector(captureFullScreen), keyEquivalent: "")
        fullItem.target = self
        sub.addItem(fullItem)

        let windowItem = NSMenuItem(title: "窗口截图", action: #selector(captureWindow), keyEquivalent: "")
        windowItem.target = self
        sub.addItem(windowItem)

        sub.addItem(.separator())

        for delay in [3, 5, 10] {
            let item = NSMenuItem(title: "延时截图 (\(delay)秒)", action: #selector(captureDelayed), keyEquivalent: "")
            item.representedObject = delay
            item.target = self
            sub.addItem(item)
        }

        sub.addItem(.separator())

        let histItem = NSMenuItem(title: "截图历史...", action: #selector(showHistory), keyEquivalent: "")
        histItem.target = self
        sub.addItem(histItem)

        return sub
    }

    @objc private func captureRegion() {
        captureController.onCapture = { [weak self] cgImage in
            DispatchQueue.main.async {
                let nsImage = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
                self?.openEditor(with: nsImage)
            }
        }
        captureController.onCancel = { /* do nothing */ }
        captureController.beginCapture(mode: .region)
    }

    @objc private func captureFullScreen() {
        captureController.onCapture = { [weak self] cgImage in
            DispatchQueue.main.async {
                let nsImage = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
                self?.openEditor(with: nsImage)
            }
        }
        captureController.onCancel = { }
        captureController.beginCapture(mode: .fullScreen)
    }

    @objc private func captureWindow() {
        captureController.onCapture = { [weak self] cgImage in
            DispatchQueue.main.async {
                let nsImage = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
                self?.openEditor(with: nsImage)
            }
        }
        captureController.onCancel = { }
        captureController.beginCapture(mode: .window)
    }

    @objc private func captureDelayed(_ sender: NSMenuItem) {
        let seconds = sender.representedObject as? Int ?? 5
        captureController.onCapture = { [weak self] cgImage in
            DispatchQueue.main.async {
                let nsImage = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
                self?.openEditor(with: nsImage)
            }
        }
        captureController.onCancel = { }
        captureController.beginCapture(mode: .delayed(seconds: seconds))
    }

    @objc private func showHistory() {
        let browser = ScreenshotHistoryBrowser(history: historyManager)
        browser.onReopenEditor = { [weak self] (image: NSImage, _: ScreenshotEntry) in
            self?.openEditor(with: image)
        }
        browser.show()
        historyBrowser = browser
    }

    private func openEditor(with image: NSImage) {
        // Close previous editor if open
        editorController?.close()
        let editor = AnnotationEditorController(image: image)
        editor.onClose = { [weak self] in
            self?.editorController = nil
        }
        editor.onSaveScreenshot = { [weak self] (entry: ScreenshotEntry, img: NSImage, thumb: NSImage) in
            self?.historyManager.saveEntry(entry, image: img, thumbnail: thumb)
        }
        editorController = editor
    }
}

// MARK: - Entry Point

let appDelegate = AppDelegate()
let app = NSApplication.shared
app.delegate = appDelegate
app.setActivationPolicy(.accessory)
app.run()