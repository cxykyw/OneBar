import Cocoa

// MARK: - NSButton + representedObject (via associated object)

private var representedObjectKey: UInt8 = 0

extension NSButton {
    var representedObject: Any? {
        get { return objc_getAssociatedObject(self, &representedObjectKey) }
        set { objc_setAssociatedObject(self, &representedObjectKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }
}

// MARK: - Screenshot History Manager

final class ScreenshotHistory {

    private let storageURL: URL
    private var entries: [ScreenshotEntry] = []
    private let maxEntries = 50

    init() {
        let supportDir = FileManager.default.urls(for: .applicationSupportDirectory,
                                                  in: .userDomainMask).first!
        storageURL = supportDir.appendingPathComponent("OneBar/Screenshots")
        try? FileManager.default.createDirectory(at: storageURL,
                                                  withIntermediateDirectories: true)
        loadIndex()
    }

    var allEntries: [ScreenshotEntry] {
        entries.sorted { $0.timestamp > $1.timestamp }
    }

    // MARK: - Save

    func saveEntry(_ entry: ScreenshotEntry, image: NSImage, thumbnail: NSImage) {
        // Save full image as PNG
        if let pngData = pngRepresentation(of: image) {
            try? pngData.write(to: storageURL.appendingPathComponent(entry.imageFilename))
        }

        // Save thumbnail as JPEG (smaller)
        if let jpgData = jpegRepresentation(of: thumbnail, compression: 0.7) {
            try? jpgData.write(to: storageURL.appendingPathComponent(entry.thumbnailFilename))
        }

        entries.append(entry)
        if entries.count > maxEntries {
            let sorted = entries.sorted { $0.timestamp < $1.timestamp }
            let toRemove = sorted[0..<(entries.count - maxEntries)]
            for old in toRemove {
                deleteFile(old.imageFilename)
                deleteFile(old.thumbnailFilename)
            }
            entries = Array(sorted.suffix(maxEntries))
        }
        saveIndex()
    }

    // MARK: - Load

    func loadImage(for entry: ScreenshotEntry) -> NSImage? {
        let url = storageURL.appendingPathComponent(entry.imageFilename)
        return NSImage(contentsOf: url)
    }

    func loadThumbnail(for entry: ScreenshotEntry) -> NSImage? {
        let url = storageURL.appendingPathComponent(entry.thumbnailFilename)
        return NSImage(contentsOf: url)
    }

    // MARK: - Delete

    func deleteEntry(with id: String) {
        if let idx = entries.firstIndex(where: { $0.id == id }) {
            let entry = entries[idx]
            deleteFile(entry.imageFilename)
            deleteFile(entry.thumbnailFilename)
            entries.remove(at: idx)
            saveIndex()
        }
    }

    // MARK: - Persistence

    private func saveIndex() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        if let data = try? encoder.encode(entries) {
            try? data.write(to: storageURL.appendingPathComponent("index.json"))
        }
    }

    private func loadIndex() {
        let url = storageURL.appendingPathComponent("index.json")
        guard let data = try? Data(contentsOf: url) else { return }
        entries = (try? JSONDecoder().decode([ScreenshotEntry].self, from: data)) ?? []
    }

    private func deleteFile(_ filename: String) {
        try? FileManager.default.removeItem(at: storageURL.appendingPathComponent(filename))
    }

    // MARK: - Shared Image Encoding

    private func pngRepresentation(of image: NSImage) -> Data? {
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }

    private func jpegRepresentation(of image: NSImage, compression: Double) -> Data? {
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData) else { return nil }
        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: compression])
    }
}

// MARK: - History Browser Window

final class ScreenshotHistoryBrowser: NSObject {

    private let window: NSWindow
    private let scrollView: NSScrollView
    private let contentView: NSView
    private let history: ScreenshotHistory

    var onReopenEditor: ((NSImage, ScreenshotEntry) -> Void)?

    init(history: ScreenshotHistory) {
        self.history = history

        let winRect = NSRect(x: 0, y: 0, width: 700, height: 500)
        window = NSWindow(
            contentRect: winRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "截图历史"
        window.minSize = NSSize(width: 400, height: 300)
        window.isReleasedWhenClosed = false

        scrollView = NSScrollView(frame: window.contentView!.bounds)
        scrollView.autoresizingMask = [.width, .height]
        scrollView.hasVerticalScroller = true

        contentView = NSView(frame: NSRect(x: 0, y: 0, width: scrollView.bounds.width - 20, height: 100))
        contentView.autoresizingMask = [.width]

        scrollView.documentView = contentView

        let content = window.contentView!
        content.addSubview(scrollView)

        super.init()
        window.delegate = self
    }

    func show() {
        rebuildContent()
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func rebuildContent() {
        for subview in contentView.subviews {
            subview.removeFromSuperview()
        }

        let entries = history.allEntries
        guard !entries.isEmpty else {
            contentView.frame.size.height = 100
            let label = NSTextField(labelWithString: "暂无截图历史")
            label.frame = NSRect(x: contentView.bounds.midX - 80, y: 40, width: 160, height: 20)
            label.alignment = .center
            label.textColor = .secondaryLabelColor
            label.font = NSFont.systemFont(ofSize: 14)
            label.autoresizingMask = [.minXMargin, .maxXMargin]
            contentView.addSubview(label)
            return
        }

        let itemH: CGFloat = 120
        var y = contentView.bounds.height - itemH

        for entry in entries {
            let frame = NSRect(x: 10, y: y, width: contentView.bounds.width - 20, height: itemH - 8)
            let itemView = historyItemView(for: entry, frame: frame)
            itemView.autoresizingMask = [.width]
            contentView.addSubview(itemView)
            y -= itemH
        }

        let totalHeight = max(-y + itemH, 100)
        contentView.frame.size.height = totalHeight
        scrollView.documentView?.frame.size.height = totalHeight
    }

    private func historyItemView(for entry: ScreenshotEntry, frame: NSRect) -> NSView {
        let container = NSView(frame: frame)
        container.wantsLayer = true
        container.layer?.backgroundColor = CGColor(srgbRed: 0.15, green: 0.15, blue: 0.16, alpha: 1)
        container.layer?.cornerRadius = 8

        // Thumbnail
        let thumbView = NSImageView(frame: NSRect(x: 8, y: 8, width: 100, height: frame.height - 16))
        thumbView.imageScaling = .scaleProportionallyUpOrDown
        thumbView.image = history.loadThumbnail(for: entry)
        container.addSubview(thumbView)

        // Date (uses cached formatter from AnnotationHelper)
        let dateLabel = NSTextField(labelWithString: AnnotationHelper.displayDateFormatter.string(from: entry.timestamp))
        dateLabel.frame = NSRect(x: 116, y: frame.height - 28, width: 300, height: 18)
        dateLabel.font = NSFont.systemFont(ofSize: 12)
        dateLabel.textColor = .secondaryLabelColor
        container.addSubview(dateLabel)

        // Reopen button — use entry ID via representedObject instead of fragile tag index
        let reopenBtn = NSButton(frame: NSRect(x: frame.width - 110, y: frame.height - 36, width: 90, height: 28))
        reopenBtn.bezelStyle = .rounded
        reopenBtn.title = "✏️ 编辑"
        reopenBtn.target = self
        reopenBtn.action = #selector(reopenEntry(_:))
        reopenBtn.representedObject = entry.id
        reopenBtn.autoresizingMask = [.minXMargin]
        container.addSubview(reopenBtn)

        // Delete button
        let delBtn = NSButton(frame: NSRect(x: frame.width - 110, y: 8, width: 90, height: 28))
        delBtn.bezelStyle = .rounded
        delBtn.title = "🗑 删除"
        delBtn.target = self
        delBtn.action = #selector(deleteEntry(_:))
        delBtn.representedObject = entry.id
        delBtn.autoresizingMask = [.minXMargin]
        container.addSubview(delBtn)

        return container
    }

    @objc private func reopenEntry(_ sender: NSButton) {
        guard let entryId = sender.representedObject as? String else { return }
        guard let entry = history.allEntries.first(where: { $0.id == entryId }) else { return }
        guard let image = history.loadImage(for: entry) else { return }

        window.close()
        onReopenEditor?(image, entry)
    }

    @objc private func deleteEntry(_ sender: NSButton) {
        guard let entryId = sender.representedObject as? String else { return }
        history.deleteEntry(with: entryId)
        rebuildContent()
    }
}

extension ScreenshotHistoryBrowser: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        // No cleanup needed
    }
}