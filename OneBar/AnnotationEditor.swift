import Cocoa

// MARK: - Annotation Canvas View

final class AnnotationCanvasView: NSView {

    var elements: [AnnotationElement] = []
    var activeTool: AnnotationTool = .rectangle
    weak var toolDelegate: CanvasToolDelegate?
    var imageSize: NSSize = .zero
    var backgroundCGImage: CGImage? {
        didSet {
            if let cgImage = backgroundCGImage {
                imageSize = NSSize(width: CGFloat(cgImage.width), height: CGFloat(cgImage.height))
            }
        }
    }

    /// Cached display geometry — computed once during draw(), reused by export
    private(set) var cachedDisplayScale: CGFloat = 1
    private(set) var cachedOffsetX: CGFloat = 0
    private(set) var cachedOffsetY: CGFloat = 0
    private(set) var cachedImgWidth: CGFloat = 0
    private(set) var cachedImgHeight: CGFloat = 0

    private var currentHandler: DrawingToolHandler?
    /// Strong reference for text tool handler across mouseUp
    var activeTextHandler: DrawingToolHandler?

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }

    // MARK: - Mouse Events

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        currentHandler = DrawingToolHandler.create(for: activeTool, delegate: toolDelegate)
        currentHandler?.handleMouseDown(at: pt, canvas: self)
    }

    override func mouseDragged(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        currentHandler?.handleMouseDragged(to: pt, canvas: self)
    }

    override func mouseUp(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        currentHandler?.handleMouseUp(at: pt, canvas: self)
        currentHandler = nil
    }

    // MARK: - Keyboard

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 51 || event.keyCode == 117 {
            if !elements.isEmpty {
                toolDelegate?.pushUndoSnapshot()
                elements.removeLast()
                needsDisplay = true
            }
        } else if event.keyCode == 53 {
            if let handler = currentHandler, let el = handler.currentElement {
                elements.removeAll { $0.id == el.id }
                currentHandler = nil
                needsDisplay = true
            }
        }
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        let scaleX = bounds.width / max(imageSize.width, 1)
        let scaleY = bounds.height / max(imageSize.height, 1)
        let displayScale = min(scaleX, scaleY)

        // Cache for export reuse
        cachedDisplayScale = displayScale

        if let cgImage = backgroundCGImage {
            let imgW = CGFloat(cgImage.width) * displayScale
            let imgH = CGFloat(cgImage.height) * displayScale
            let imgX = (bounds.width - imgW) / 2
            let imgY = (bounds.height - imgH) / 2
            let imageRect = CGRect(x: imgX, y: imgY, width: imgW, height: imgH)

            cachedOffsetX = imgX
            cachedOffsetY = imgY
            cachedImgWidth = imgW
            cachedImgHeight = imgH

            ctx.saveGState()
            ctx.clip(to: imageRect)
            ctx.draw(cgImage, in: imageRect)

            // Draw mosaic via CIPixellate
            for element in elements {
                if let mosaic = element as? MosaicElement {
                    let mRect = mosaicDisplayRect(mosaic, displayScale: displayScale, imgRect: imageRect)
                    if let mosaicImage = applyMosaic(to: cgImage, in: mRect, pixelSize: mosaic.pixelSize,
                                                     displayScale: displayScale, imgRect: imageRect) {
                        ctx.draw(mosaicImage, in: mRect)
                    }
                }
            }

            // Draw other annotations
            ctx.saveGState()
            ctx.translateBy(x: imgX, y: imgY)
            for element in elements {
                if element is MosaicElement { continue }
                ctx.saveGState()
                element.draw(in: ctx, scale: displayScale)
                ctx.restoreGState()
            }
            ctx.restoreGState()
            ctx.restoreGState()
        } else {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 16),
                .foregroundColor: NSColor.secondaryLabelColor
            ]
            ("无截图" as NSString).draw(at: CGPoint(x: bounds.midX - 30, y: bounds.midY - 10),
                                         withAttributes: attrs)
        }
    }

    private func mosaicDisplayRect(_ mosaic: MosaicElement, displayScale: CGFloat, imgRect: CGRect) -> CGRect {
        let s = displayScale
        return CGRect(
            x: mosaic.rect.origin.x * s + imgRect.origin.x,
            y: mosaic.rect.origin.y * s + imgRect.origin.y,
            width: mosaic.rect.width * s,
            height: mosaic.rect.height * s
        )
    }

    private func applyMosaic(to cgImage: CGImage, in rect: CGRect, pixelSize: CGFloat,
                             displayScale: CGFloat, imgRect: CGRect) -> CGImage? {
        let pixelScale = CGFloat(cgImage.width) / imgRect.width
        let cropRect = CGRect(
            x: (rect.origin.x - imgRect.origin.x) * pixelScale,
            y: (rect.origin.y - imgRect.origin.y) * pixelScale,
            width: rect.width * pixelScale,
            height: rect.height * pixelScale
        ).integral
        guard cropRect.width >= 1, cropRect.height >= 1,
              let filter = CIFilter(name: "CIPixellate") else { return nil }

        let ciImage = CIImage(cgImage: cgImage).cropped(to: cropRect)
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(max(pixelSize, 4), forKey: kCIInputScaleKey)
        guard let output = filter.outputImage else { return nil }

        return AnnotationHelper.sharedCIContext.createCGImage(output, from: cropRect)
    }

    func invalidateCanvas() {
        needsDisplay = true
    }
}

// MARK: - Toolbar View

final class ToolbarView: NSView {

    var onToolSelected: ((AnnotationTool) -> Void)?
    var onColorChanged: ((CGColor) -> Void)?
    var onFillColorChanged: ((CGColor) -> Void)?
    var onWidthChanged: ((CGFloat) -> Void)?
    var onSave: (() -> Void)?
    var onCopy: (() -> Void)?
    var onUndo: (() -> Void)?
    var onClose: (() -> Void)?

    private var toolButtons: [String: NSButton] = [:]
    private(set) var colorWell: NSColorWell?
    private(set) var widthSlider: NSSlider?

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 44))
        setupViews()
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setupViews()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupViews()
    }

    private func setupViews() {
        wantsLayer = true
        layer?.backgroundColor = CGColor(srgbRed: 0.12, green: 0.12, blue: 0.13, alpha: 0.95)

        var x: CGFloat = 10

        // Tool buttons
        for tool in AnnotationTool.allCases {
            let btn = NSButton(frame: NSRect(x: x, y: 6, width: 32, height: 32))
            btn.bezelStyle = .regularSquare
            btn.title = tool.displayLabel
            btn.action = #selector(toolClicked(_:))
            btn.target = self
            btn.tag = tool.rawValue
            btn.setButtonType(.pushOnPushOff)
            btn.toolTip = tool.displayName
            btn.wantsLayer = true
            btn.layer?.cornerRadius = 6
            btn.layer?.borderWidth = 0
            btn.font = NSFont.systemFont(ofSize: 14)
            addSubview(btn)
            toolButtons[tool.displayLabel] = btn
            x += 36
        }

        x += 8

        // Separator
        let sep1 = separatorLine(at: x)
        addSubview(sep1)
        x += 16

        // Color well
        let colorWell = NSColorWell(frame: NSRect(x: x, y: 8, width: 28, height: 28))
        colorWell.color = NSColor.red
        colorWell.action = #selector(colorChanged(_:))
        colorWell.target = self
        colorWell.toolTip = "描边颜色"
        addSubview(colorWell)
        self.colorWell = colorWell
        x += 40

        // Fill color well
        let fillLabel = NSTextField(labelWithString: "填充:")
        fillLabel.frame = NSRect(x: x, y: 12, width: 30, height: 20)
        fillLabel.font = NSFont.systemFont(ofSize: 11)
        fillLabel.textColor = NSColor.lightGray
        addSubview(fillLabel)
        x += 30

        let fillWell = NSColorWell(frame: NSRect(x: x, y: 8, width: 28, height: 28))
        fillWell.color = NSColor.clear
        fillWell.action = #selector(fillColorChanged(_:))
        fillWell.target = self
        fillWell.toolTip = "填充颜色（透明 = 不填充）"
        addSubview(fillWell)
        x += 44

        // Separator
        let sep2 = separatorLine(at: x)
        addSubview(sep2)
        x += 16

        // Width label
        let widthLabel = NSTextField(labelWithString: "粗细:")
        widthLabel.frame = NSRect(x: x, y: 12, width: 30, height: 20)
        widthLabel.font = NSFont.systemFont(ofSize: 11)
        widthLabel.textColor = NSColor.lightGray
        addSubview(widthLabel)
        x += 32

        let slider = NSSlider(frame: NSRect(x: x, y: 10, width: 80, height: 24))
        slider.minValue = 1
        slider.maxValue = 12
        slider.numberOfTickMarks = 12
        slider.allowsTickMarkValuesOnly = true
        slider.doubleValue = 3
        slider.action = #selector(widthChanged(_:))
        slider.target = self
        slider.toolTip = "线条粗细"
        addSubview(slider)
        self.widthSlider = slider
        x += 90

        // Width value label
        let widthVal = NSTextField(labelWithString: "3")
        widthVal.frame = NSRect(x: x, y: 12, width: 20, height: 20)
        widthVal.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        widthVal.textColor = NSColor.lightGray
        widthVal.tag = 2001
        addSubview(widthVal)
        x += 30

        // Right side buttons
        let rightX = frame.width - 10

        let closeBtn = NSButton(frame: NSRect(x: rightX - 100, y: 6, width: 80, height: 32))
        closeBtn.bezelStyle = .rounded
        closeBtn.title = "关闭 ✕"
        closeBtn.action = #selector(closeClicked(_:))
        closeBtn.target = self
        closeBtn.setButtonType(.momentaryPushIn)
        addSubview(closeBtn)

        let copyBtn = NSButton(frame: NSRect(x: rightX - 190, y: 6, width: 80, height: 32))
        copyBtn.bezelStyle = .rounded
        copyBtn.title = "📋 复制"
        copyBtn.action = #selector(copyClicked(_:))
        copyBtn.target = self
        copyBtn.setButtonType(.momentaryPushIn)
        addSubview(copyBtn)

        let saveBtn = NSButton(frame: NSRect(x: rightX - 280, y: 6, width: 80, height: 32))
        saveBtn.bezelStyle = .rounded
        saveBtn.title = "💾 保存"
        saveBtn.action = #selector(saveClicked(_:))
        saveBtn.target = self
        saveBtn.setButtonType(.momentaryPushIn)
        addSubview(saveBtn)

        let undoBtn = NSButton(frame: NSRect(x: rightX - 330, y: 6, width: 40, height: 32))
        undoBtn.bezelStyle = .rounded
        undoBtn.title = "↩"
        undoBtn.action = #selector(undoClicked(_:))
        undoBtn.target = self
        undoBtn.toolTip = "撤销 (Cmd+Z)"
        undoBtn.setButtonType(.momentaryPushIn)
        addSubview(undoBtn)
    }

    private func separatorLine(at x: CGFloat) -> NSView {
        let view = NSView(frame: NSRect(x: x, y: 8, width: 1, height: 28))
        view.wantsLayer = true
        view.layer?.backgroundColor = CGColor(srgbRed: 0.4, green: 0.4, blue: 0.4, alpha: 0.5)
        return view
    }

    @objc private func toolClicked(_ sender: NSButton) {
        guard let tool = AnnotationTool(rawValue: sender.tag) else { return }
        for (_, btn) in toolButtons {
            btn.state = .off
            btn.layer?.backgroundColor = nil
        }
        sender.state = .on
        sender.layer?.backgroundColor = CGColor(srgbRed: 0.3, green: 0.5, blue: 1, alpha: 0.3)
        onToolSelected?(tool)
    }

    @objc private func colorChanged(_ sender: NSColorWell) {
        onColorChanged?(sender.color.cgColor)
    }

    @objc private func fillColorChanged(_ sender: NSColorWell) {
        onFillColorChanged?(sender.color.cgColor)
    }

    @objc private func widthChanged(_ sender: NSSlider) {
        let val = sender.doubleValue
        onWidthChanged?(CGFloat(val))
        if let label = viewWithTag(2001) as? NSTextField {
            label.stringValue = "\(Int(val))"
        }
    }

    @objc private func saveClicked(_ sender: NSButton) { onSave?() }
    @objc private func copyClicked(_ sender: NSButton) { onCopy?() }
    @objc private func undoClicked(_ sender: NSButton) { onUndo?() }
    @objc private func closeClicked(_ sender: NSButton) { onClose?() }

    func selectTool(_ tool: AnnotationTool) {
        for (label, btn) in toolButtons {
            if tool.displayLabel == label {
                btn.state = .on
                btn.layer?.backgroundColor = CGColor(srgbRed: 0.3, green: 0.5, blue: 1, alpha: 0.3)
            } else {
                btn.state = .off
                btn.layer?.backgroundColor = nil
            }
        }
    }
}

// MARK: - Annotation Editor Controller

final class AnnotationEditorController: NSObject, CanvasToolDelegate {

    private let window: NSWindow
    private let canvasView: AnnotationCanvasView
    private let toolbarView: ToolbarView
    private let originalImage: NSImage
    private let originalCGImage: CGImage

    /// Undo stack: deep copies of elements before each mutation
    private var undoStack: [[AnnotationElement]] = []
    private let maxUndoSteps = 30

    // Tool state
    var activeTool: AnnotationTool = .rectangle
    private(set) var currentColor: CGColor = CGColor(srgbRed: 1, green: 0.2, blue: 0.2, alpha: 1)
    private(set) var currentFillColor: CGColor = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0)
    private(set) var currentStrokeWidth: CGFloat = 3
    private(set) var textFontSize: CGFloat = 18
    var stepCounter: Int = 1

    // Callbacks
    var onSaveScreenshot: ((ScreenshotEntry, NSImage, NSImage) -> Void)?
    var onClose: (() -> Void)?

    var fillColor: CGColor { currentFillColor }

    init(image: NSImage, existingElements: [AnnotationElement]? = nil) {
        self.originalImage = image
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            fatalError("Cannot get CGImage from NSImage")
        }
        self.originalCGImage = cgImage

        let imgSize = image.size
        let maxW: CGFloat = NSScreen.main?.visibleFrame.width ?? 1200
        let maxH: CGFloat = (NSScreen.main?.visibleFrame.height ?? 800) - 60
        let scale = min(maxW / max(imgSize.width, 1), maxH / max(imgSize.height, 1), 1.0)
        let displayW = imgSize.width * scale
        let displayH = imgSize.height * scale

        let windowW = max(displayW + 40, 600)
        let windowH = displayH + 44 + 60

        let windowRect = NSRect(x: 0, y: 0, width: windowW, height: windowH)

        window = NSWindow(
            contentRect: windowRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "浮光截图 - 标注"
        window.minSize = NSSize(width: 400, height: 300)
        window.isReleasedWhenClosed = false

        toolbarView = ToolbarView()
        toolbarView.frame = NSRect(x: 0, y: windowH - 44, width: windowW, height: 44)
        toolbarView.autoresizingMask = [.width, .minYMargin]

        let canvasFrame = NSRect(x: 0, y: 0, width: windowW, height: windowH - 44)
        canvasView = AnnotationCanvasView(frame: canvasFrame)
        canvasView.autoresizingMask = [.width, .height, .maxYMargin]
        canvasView.activeTool = .rectangle
        canvasView.backgroundCGImage = originalCGImage

        let contentView = NSView(frame: window.contentView!.bounds)
        contentView.addSubview(canvasView)
        contentView.addSubview(toolbarView)
        window.contentView = contentView

        super.init()

        canvasView.toolDelegate = self
        toolbarView.onToolSelected = { [weak self] tool in
            self?.activeTool = tool
            self?.canvasView.activeTool = tool
        }
        toolbarView.onColorChanged = { [weak self] color in self?.currentColor = color }
        toolbarView.onFillColorChanged = { [weak self] color in self?.currentFillColor = color }
        toolbarView.onWidthChanged = { [weak self] width in self?.currentStrokeWidth = width }
        toolbarView.onSave = { [weak self] in self?.saveScreenshot() }
        toolbarView.onCopy = { [weak self] in self?.copyToClipboard() }
        toolbarView.onUndo = { [weak self] in self?.undo() }
        toolbarView.onClose = { [weak self] in self?.close() }

        window.delegate = self

        if let elements = existingElements {
            canvasView.elements = elements
            canvasView.invalidateCanvas()
        }

        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - CanvasToolDelegate

    func pushUndoSnapshot() {
        undoStack.append(canvasView.elements.map { $0.clone() })
        if undoStack.count > maxUndoSteps { undoStack.removeFirst() }
    }

    func canvasNeedsDisplay() {
        canvasView.invalidateCanvas()
    }

    // MARK: - Undo

    @objc private func undo() {
        guard let previous = undoStack.popLast() else { return }
        canvasView.elements = previous
        canvasView.invalidateCanvas()
    }

    // MARK: - Export (uses cached display geometry from canvas draw)

    private func exportCompositeImage() -> CGImage? {
        let width = originalCGImage.width
        let height = originalCGImage.height

        guard let ctx = CGContext(
            data: nil,
            width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        // Draw original image
        ctx.draw(originalCGImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        // Use cached display geometry; if canvas hasn't drawn yet, compute inline
        var displayScale = canvasView.cachedDisplayScale
        var offsetX = canvasView.cachedOffsetX
        var offsetY = canvasView.cachedOffsetY
        var displayedWidth = canvasView.cachedImgWidth
        var displayedHeight = canvasView.cachedImgHeight

        if displayScale <= 0 {
            let scaleX = canvasView.bounds.width / CGFloat(width)
            let scaleY = canvasView.bounds.height / CGFloat(height)
            displayScale = min(scaleX, scaleY)
            displayedWidth = CGFloat(width) * displayScale
            displayedHeight = CGFloat(height) * displayScale
            offsetX = (canvasView.bounds.width - displayedWidth) / 2
            offsetY = (canvasView.bounds.height - displayedHeight) / 2
        }

        let exportScale = CGFloat(width) / displayedWidth

        // Draw mosaic elements
        for element in canvasView.elements {
            if let mosaic = element as? MosaicElement {
                let mRect = CGRect(
                    x: (mosaic.rect.origin.x - offsetX) * exportScale,
                    y: (mosaic.rect.origin.y - offsetY) * exportScale,
                    width: mosaic.rect.width * exportScale,
                    height: mosaic.rect.height * exportScale
                ).integral
                guard mRect.width >= 1, mRect.height >= 1,
                      let filter = CIFilter(name: "CIPixellate") else { continue }
                let ciImage = CIImage(cgImage: originalCGImage).cropped(to: mRect)
                filter.setValue(ciImage, forKey: kCIInputImageKey)
                filter.setValue(max(mosaic.pixelSize * 3, 4), forKey: kCIInputScaleKey)
                if let output = filter.outputImage,
                   let mosaicCG = AnnotationHelper.sharedCIContext.createCGImage(output, from: mRect) {
                    ctx.draw(mosaicCG, in: mRect)
                }
            }
        }

        // Draw other annotations
        for element in canvasView.elements {
            if element is MosaicElement { continue }
            ctx.saveGState()
            ctx.translateBy(x: offsetX * exportScale, y: offsetY * exportScale)
            element.draw(in: ctx, scale: exportScale)
            ctx.restoreGState()
        }

        return ctx.makeImage()
    }

    @objc private func saveScreenshot() {
        guard let cgImage = exportCompositeImage() else { return }

        let panel = NSSavePanel()
        panel.title = "保存截图"
        let dateStr = AnnotationHelper.dateFormatter.string(from: Date())
        panel.nameFieldStringValue = "截图_\(dateStr)"
        panel.allowedContentTypes = [.png]

        guard panel.runModal() == .OK, let url = panel.url else {
            let desktop = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
            let filename = "截图_\(dateStr).png"
            let fallbackURL = desktop.appendingPathComponent(filename)
            saveImage(cgImage, to: fallbackURL)
            showToast("已保存到桌面")
            return
        }

        saveImage(cgImage, to: url)
        showToast("已保存")
    }

    @objc private func copyToClipboard() {
        guard let cgImage = exportCompositeImage() else { return }
        let nsImage = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([nsImage])
        showToast("已复制到剪贴板")
    }

    private func saveImage(_ cgImage: CGImage, to url: URL) {
        let bitmap = NSBitmapImageRep(cgImage: cgImage)
        guard let data = bitmap.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: url)
    }

    private func showToast(_ message: String) {
        let orig = window.title
        window.title = "✅ \(message)"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.window.title = orig
        }
    }

    func close() {
        window.close()
        onClose?()
    }
}

// MARK: - NSWindowDelegate

extension AnnotationEditorController: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        onClose?()
    }
}