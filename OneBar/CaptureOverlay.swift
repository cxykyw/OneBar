import Cocoa

// MARK: - Capture Mode

enum CaptureMode {
    case region
    case fullScreen
    case window
    case delayed(seconds: Int)
}

// MARK: - NSScreen Extension

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        return deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    static var unionFrame: NSRect {
        var result = CGRect.null
        for screen in screens {
            result = result.union(screen.frame)
        }
        return result
    }
}

// MARK: - ScreenCaptureHelper (uses /usr/sbin/screencapture)

final class ScreenCaptureHelper: NSObject {
    /// Unified capture method — all variants use this
    private static func capture(arguments: [String], completion: @escaping (CGImage?) -> Void) {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("onebar_screenshot_\(UUID().uuidString).png")
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = arguments + [tempURL.path]
        task.terminationHandler = { _ in
            let image = loadImage(from: tempURL)
            try? FileManager.default.removeItem(at: tempURL)
            completion(image)
        }
        try? task.run()
    }

    static func captureRegion(completion: @escaping (CGImage?) -> Void) {
        capture(arguments: ["-i", "-r", "-x"], completion: completion)
    }

    static func captureFullScreen(completion: @escaping (CGImage?) -> Void) {
        capture(arguments: ["-x", "-r"], completion: completion)
    }

    static func captureWindow(completion: @escaping (CGImage?) -> Void) {
        capture(arguments: ["-i", "-W", "-r", "-x"], completion: completion)
    }

    static func captureDelayed(seconds: Int, completion: @escaping (CGImage?) -> Void) {
        capture(arguments: ["-T", "\(seconds)", "-i", "-r", "-x"], completion: completion)
    }

    private static func loadImage(from url: URL) -> CGImage? {
        guard let data = try? Data(contentsOf: url),
              let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}

// MARK: - Capture Overlay Controller

final class CaptureOverlayController: NSObject {

    var onCapture: ((CGImage) -> Void)?
    var onCancel: (() -> Void)?

    func beginCapture(mode: CaptureMode = .region) {
        switch mode {
        case .region:
            NSApp.activate(ignoringOtherApps: true)
            ScreenCaptureHelper.captureRegion { [weak self] cgImage in
                guard let self = self, let cgImage = cgImage else {
                    self?.onCancel?()
                    return
                }
                self.onCapture?(cgImage)
            }

        case .fullScreen:
            ScreenCaptureHelper.captureFullScreen { [weak self] cgImage in
                guard let self = self, let cgImage = cgImage else { return }
                self.onCapture?(cgImage)
            }

        case .window:
            NSApp.activate(ignoringOtherApps: true)
            ScreenCaptureHelper.captureWindow { [weak self] cgImage in
                guard let self = self, let cgImage = cgImage else {
                    self?.onCancel?()
                    return
                }
                self.onCapture?(cgImage)
            }

        case .delayed(let seconds):
            NSApp.activate(ignoringOtherApps: true)
            showCountdown(seconds: seconds) { [weak self] in
                ScreenCaptureHelper.captureDelayed(seconds: 0) { cgImage in
                    guard let self = self, let cgImage = cgImage else {
                        self?.onCancel?()
                        return
                    }
                    self.onCapture?(cgImage)
                }
            }
        }
    }

    private func showCountdown(seconds: Int, completion: @escaping () -> Void) {
        let totalFrame = NSScreen.unionFrame
        let win = NSWindow(
            contentRect: totalFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.isOpaque = false
        win.backgroundColor = .clear
        win.hasShadow = false
        win.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        win.isReleasedWhenClosed = false
        win.ignoresMouseEvents = true

        let view = CountdownOverlayView(frame: totalFrame)
        win.contentView = view
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)

        view.startCountdown(from: seconds) {
            win.close()
            completion()
        }
    }
}

// MARK: - Countdown Overlay View

final class CountdownOverlayView: NSView {
    private var countdownValue: Int = 0
    private var timer: Timer?
    private var completion: (() -> Void)?

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }

    func startCountdown(from seconds: Int, completion: @escaping () -> Void) {
        self.countdownValue = seconds
        self.completion = completion
        needsDisplay = true

        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] t in
            guard let self = self else { t.invalidate(); return }
            self.countdownValue -= 1
            if self.countdownValue <= 0 {
                t.invalidate()
                self.completion?()
                self.completion = nil
            }
            self.needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        ctx.setFillColor(red: 0, green: 0, blue: 0, alpha: 0.25)
        ctx.fill(bounds)

        if countdownValue > 0 {
            let text = "\(countdownValue)"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 96, weight: .thin),
                .foregroundColor: NSColor.white
            ]
            let size = (text as NSString).size(withAttributes: attrs)
            (text as NSString).draw(
                at: CGPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2),
                withAttributes: attrs
            )
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape
            timer?.invalidate()
            timer = nil
            window?.close()
        }
    }
}