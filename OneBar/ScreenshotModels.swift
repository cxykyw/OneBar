import Cocoa

// MARK: - Annotation Tool Enum

enum AnnotationTool: Int, CaseIterable {
    case select
    case rectangle
    case ellipse
    case arrow
    case line
    case freehand
    case text
    case highlight
    case mosaic
    case number

    var displayLabel: String {
        switch self {
        case .select:    return "↖"
        case .rectangle: return "◻"
        case .ellipse:   return "◯"
        case .arrow:     return "→"
        case .line:      return "╱"
        case .freehand:  return "✏️"
        case .text:      return "T"
        case .highlight: return "🖍"
        case .mosaic:    return "▣"
        case .number:    return "①"
        }
    }

    var displayName: String {
        switch self {
        case .select:    return "选择"
        case .rectangle: return "矩形"
        case .ellipse:   return "椭圆"
        case .arrow:     return "箭头"
        case .line:      return "直线"
        case .freehand:  return "自由笔"
        case .text:      return "文字"
        case .highlight: return "高亮"
        case .mosaic:    return "马赛克"
        case .number:    return "步骤"
        }
    }
}

// MARK: - Annotation Element Protocol

protocol AnnotationElement: AnyObject {
    var id: UUID { get }
    var isInProgress: Bool { get set }
    func draw(in ctx: CGContext, scale: CGFloat)
    func hitTest(_ point: NSPoint, canvasSize: NSSize, imageSize: NSSize) -> Bool
    func translateBy(dx: CGFloat, dy: CGFloat)
    /// 返回独立副本，供撤销快照使用
    func clone() -> AnnotationElement
}

// MARK: - Base: Rect-based annotations (Rect, Ellipse, Highlight, Mosaic)

class RectBasedAnnotation: AnnotationElement {
    let id = UUID()
    var rect: NSRect
    var isInProgress: Bool = false

    init(rect: NSRect) {
        self.rect = rect
    }

    /// Subclasses overrides draw(in:scale:), clone() retains type
    func draw(in ctx: CGContext, scale: CGFloat) {}

    func hitTest(_ point: NSPoint, canvasSize: NSSize, imageSize: NSSize) -> Bool {
        return AnnotationHelper.normalizedRect(rect).insetBy(dx: -10, dy: -10).contains(point)
    }

    func translateBy(dx: CGFloat, dy: CGFloat) {
        rect = rect.offsetBy(dx: dx, dy: dy)
    }

    /// Must be overridden by each subclass to preserve concrete type
    func clone() -> AnnotationElement {
        fatalError("subclass must override clone()")
    }
}

// MARK: - Base: Line-based annotations (Line, Arrow)

class LineBasedAnnotation: AnnotationElement {
    let id = UUID()
    var start: NSPoint
    var end: NSPoint
    var isInProgress: Bool = false
    let hitTestTolerance: CGFloat

    init(start: NSPoint, end: NSPoint, tolerance: CGFloat = 10) {
        self.start = start
        self.end = end
        self.hitTestTolerance = tolerance
    }

    func draw(in ctx: CGContext, scale: CGFloat) {}

    func hitTest(_ point: NSPoint, canvasSize: NSSize, imageSize: NSSize) -> Bool {
        let tol = hitTestTolerance
        let dx = end.x - start.x
        let dy = end.y - start.y
        let len = sqrt(dx*dx + dy*dy)
        guard len > 0 else { return abs(point.x - start.x) < tol && abs(point.y - start.y) < tol }
        let t = ((point.x - start.x) * dx + (point.y - start.y) * dy) / (len * len)
        guard t >= 0, t <= 1 else { return false }
        let px = start.x + t * dx
        let py = start.y + t * dy
        return abs(point.x - px) < tol && abs(point.y - py) < tol
    }

    func translateBy(dx: CGFloat, dy: CGFloat) {
        start = NSPoint(x: start.x + dx, y: start.y + dy)
        end = NSPoint(x: end.x + dx, y: end.y + dy)
    }

    func clone() -> AnnotationElement {
        fatalError("subclass must override clone()")
    }
}

// MARK: - Rect Element

final class RectElement: RectBasedAnnotation {
    var strokeColor: CGColor
    var fillColor: CGColor
    var strokeWidth: CGFloat

    init(rect: NSRect, strokeColor: CGColor, fillColor: CGColor, strokeWidth: CGFloat) {
        self.strokeColor = strokeColor
        self.fillColor = fillColor
        self.strokeWidth = strokeWidth
        super.init(rect: rect)
    }

    override func draw(in ctx: CGContext, scale: CGFloat) {
        let r = CGRect(x: rect.origin.x * scale, y: rect.origin.y * scale,
                       width: rect.width * scale, height: rect.height * scale)
        ctx.setStrokeColor(strokeColor)
        ctx.setLineWidth(strokeWidth * scale)
        ctx.setFillColor(fillColor)
        if fillColor.alpha > 0 { ctx.fill(r) }
        ctx.stroke(r)
    }

    override func clone() -> AnnotationElement {
        let c = RectElement(rect: rect, strokeColor: strokeColor, fillColor: fillColor, strokeWidth: strokeWidth)
        c.isInProgress = isInProgress
        return c
    }
}

// MARK: - Ellipse Element

final class EllipseElement: RectBasedAnnotation {
    var strokeColor: CGColor
    var fillColor: CGColor
    var strokeWidth: CGFloat

    init(rect: NSRect, strokeColor: CGColor, fillColor: CGColor, strokeWidth: CGFloat) {
        self.strokeColor = strokeColor
        self.fillColor = fillColor
        self.strokeWidth = strokeWidth
        super.init(rect: rect)
    }

    override func draw(in ctx: CGContext, scale: CGFloat) {
        let r = CGRect(x: rect.origin.x * scale, y: rect.origin.y * scale,
                       width: rect.width * scale, height: rect.height * scale)
        ctx.setStrokeColor(strokeColor)
        ctx.setLineWidth(strokeWidth * scale)
        ctx.setFillColor(fillColor)
        if fillColor.alpha > 0 { ctx.fillEllipse(in: r) }
        ctx.strokeEllipse(in: r)
    }

    override func clone() -> AnnotationElement {
        let c = EllipseElement(rect: rect, strokeColor: strokeColor, fillColor: fillColor, strokeWidth: strokeWidth)
        c.isInProgress = isInProgress
        return c
    }
}

// MARK: - Line Element

final class LineElement: LineBasedAnnotation {
    var strokeColor: CGColor
    var strokeWidth: CGFloat

    init(start: NSPoint, end: NSPoint, strokeColor: CGColor, strokeWidth: CGFloat) {
        self.strokeColor = strokeColor
        self.strokeWidth = strokeWidth
        super.init(start: start, end: end, tolerance: 10)
    }

    override func draw(in ctx: CGContext, scale: CGFloat) {
        ctx.setStrokeColor(strokeColor)
        ctx.setLineWidth(strokeWidth * scale)
        ctx.move(to: CGPoint(x: start.x * scale, y: start.y * scale))
        ctx.addLine(to: CGPoint(x: end.x * scale, y: end.y * scale))
        ctx.strokePath()
    }

    override func clone() -> AnnotationElement {
        let c = LineElement(start: start, end: end, strokeColor: strokeColor, strokeWidth: strokeWidth)
        c.isInProgress = isInProgress
        return c
    }
}

// MARK: - Arrow Element

final class ArrowElement: LineBasedAnnotation {
    var strokeColor: CGColor
    var strokeWidth: CGFloat

    init(start: NSPoint, end: NSPoint, strokeColor: CGColor, strokeWidth: CGFloat) {
        self.strokeColor = strokeColor
        self.strokeWidth = strokeWidth
        super.init(start: start, end: end, tolerance: 12)
    }

    override func draw(in ctx: CGContext, scale: CGFloat) {
        let s = CGPoint(x: start.x * scale, y: start.y * scale)
        let e = CGPoint(x: end.x * scale, y: end.y * scale)
        let angle = atan2(e.y - s.y, e.x - s.x)
        let arrowLen: CGFloat = 12 * scale

        ctx.setStrokeColor(strokeColor)
        ctx.setFillColor(strokeColor)
        ctx.setLineWidth(strokeWidth * scale)

        ctx.move(to: s)
        ctx.addLine(to: e)
        ctx.strokePath()

        for sign: CGFloat in [-1, 1] {
            let a = angle + sign * (.pi / 6)
            ctx.move(to: e)
            ctx.addLine(to: CGPoint(x: e.x - arrowLen * cos(a), y: e.y - arrowLen * sin(a)))
        }
        ctx.strokePath()

        ctx.addEllipse(in: CGRect(x: e.x - 2, y: e.y - 2, width: 4, height: 4))
        ctx.fillPath()
    }

    override func clone() -> AnnotationElement {
        let c = ArrowElement(start: start, end: end, strokeColor: strokeColor, strokeWidth: strokeWidth)
        c.isInProgress = isInProgress
        return c
    }
}

// MARK: - Freehand Element

final class FreehandElement: AnnotationElement {
    let id = UUID()
    var points: [NSPoint]
    var strokeColor: CGColor
    var strokeWidth: CGFloat
    var isInProgress: Bool = false

    init(points: [NSPoint], strokeColor: CGColor, strokeWidth: CGFloat) {
        self.points = points
        self.strokeColor = strokeColor
        self.strokeWidth = strokeWidth
    }

    func draw(in ctx: CGContext, scale: CGFloat) {
        guard points.count > 1 else { return }
        ctx.setStrokeColor(strokeColor)
        ctx.setLineWidth(strokeWidth * scale)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.move(to: CGPoint(x: points[0].x * scale, y: points[0].y * scale))
        for i in 1..<points.count {
            ctx.addLine(to: CGPoint(x: points[i].x * scale, y: points[i].y * scale))
        }
        ctx.strokePath()
    }

    func hitTest(_ point: NSPoint, canvasSize: NSSize, imageSize: NSSize) -> Bool {
        for p in points {
            if abs(point.x - p.x) < 15 && abs(point.y - p.y) < 15 { return true }
        }
        return false
    }

    func translateBy(dx: CGFloat, dy: CGFloat) {
        points = points.map { NSPoint(x: $0.x + dx, y: $0.y + dy) }
    }

    func clone() -> AnnotationElement {
        let c = FreehandElement(points: points, strokeColor: strokeColor, strokeWidth: strokeWidth)
        c.isInProgress = isInProgress
        return c
    }
}

// MARK: - Highlight Element

final class HighlightElement: RectBasedAnnotation {
    var color: CGColor

    init(rect: NSRect, color: CGColor) {
        self.color = color
        super.init(rect: rect)
    }

    override func draw(in ctx: CGContext, scale: CGFloat) {
        let r = CGRect(x: rect.origin.x * scale, y: rect.origin.y * scale,
                       width: rect.width * scale, height: rect.height * scale)
        ctx.setFillColor(color)
        ctx.setBlendMode(.multiply)
        ctx.fill(r)
        ctx.setBlendMode(.normal)
    }

    override func clone() -> AnnotationElement {
        let c = HighlightElement(rect: rect, color: color)
        c.isInProgress = isInProgress
        return c
    }
}

// MARK: - Mosaic Element

final class MosaicElement: RectBasedAnnotation {
    var pixelSize: CGFloat

    static let defaultPixelSize: CGFloat = 12

    init(rect: NSRect, pixelSize: CGFloat = MosaicElement.defaultPixelSize) {
        self.pixelSize = pixelSize
        super.init(rect: rect)
    }

    override func draw(in ctx: CGContext, scale: CGFloat) {
        let r = CGRect(x: rect.origin.x * scale, y: rect.origin.y * scale,
                       width: rect.width * scale, height: rect.height * scale)
        ctx.setStrokeColor(AnnotationHelper.mosaicBorderColor)
        ctx.setLineWidth(2 * scale)
        ctx.stroke(r)
        ctx.setFillColor(AnnotationHelper.mosaicFillColor)
        ctx.fill(r)
    }

    override func clone() -> AnnotationElement {
        let c = MosaicElement(rect: rect, pixelSize: pixelSize)
        c.isInProgress = isInProgress
        return c
    }
}

// MARK: - Number Element (step marker)

final class NumberElement: AnnotationElement {
    let id = UUID()
    var center: NSPoint
    var index: Int
    var color: CGColor
    var radius: CGFloat = 14
    var isInProgress: Bool = false

    init(center: NSPoint, index: Int, color: CGColor) {
        self.center = center
        self.index = index
        self.color = color
    }

    func draw(in ctx: CGContext, scale: CGFloat) {
        let r = radius * scale
        let circleRect = CGRect(x: center.x * scale - r, y: center.y * scale - r,
                                width: r * 2, height: r * 2)
        ctx.setFillColor(color)
        ctx.fillEllipse(in: circleRect)

        let text = "\(index)" as NSString
        let font = NSFont.boldSystemFont(ofSize: 13 * scale)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
        let textSize = text.size(withAttributes: attrs)
        let textPoint = CGPoint(x: center.x * scale - textSize.width / 2,
                                y: center.y * scale - textSize.height / 2)
        text.draw(at: textPoint, withAttributes: attrs)
    }

    func hitTest(_ point: NSPoint, canvasSize: NSSize, imageSize: NSSize) -> Bool {
        let dx = point.x - center.x
        let dy = point.y - center.y
        return sqrt(dx*dx + dy*dy) < radius + 10
    }

    func translateBy(dx: CGFloat, dy: CGFloat) {
        center = NSPoint(x: center.x + dx, y: center.y + dy)
    }

    func clone() -> AnnotationElement {
        let c = NumberElement(center: center, index: index, color: color)
        c.radius = radius
        c.isInProgress = isInProgress
        return c
    }
}

// MARK: - Text Element

final class TextElement: AnnotationElement {
    let id = UUID()
    var origin: NSPoint
    var text: String
    var color: CGColor
    var fontSize: CGFloat
    var isInProgress: Bool = false

    init(origin: NSPoint, text: String, color: CGColor, fontSize: CGFloat = 16) {
        self.origin = origin
        self.text = text
        self.color = color
        self.fontSize = fontSize
    }

    func draw(in ctx: CGContext, scale: CGFloat) {
        let font = NSFont.systemFont(ofSize: fontSize * scale)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(cgColor: color) ?? NSColor.white
        ]
        let nsText = text as NSString
        nsText.draw(at: CGPoint(x: origin.x * scale, y: origin.y * scale), withAttributes: attrs)
    }

    func hitTest(_ point: NSPoint, canvasSize: NSSize, imageSize: NSSize) -> Bool {
        let font = NSFont.systemFont(ofSize: fontSize)
        let size = (text as NSString).size(withAttributes: [.font: font])
        let r = NSRect(origin: origin, size: size).insetBy(dx: -5, dy: -5)
        return r.contains(point)
    }

    func translateBy(dx: CGFloat, dy: CGFloat) {
        origin = NSPoint(x: origin.x + dx, y: origin.y + dy)
    }

    func clone() -> AnnotationElement {
        let c = TextElement(origin: origin, text: text, color: color, fontSize: fontSize)
        c.isInProgress = isInProgress
        return c
    }
}

// MARK: - Helper

enum AnnotationHelper {
    static func normalizedRect(_ r: NSRect) -> NSRect {
        return NSRect(x: min(r.minX, r.maxX), y: min(r.minY, r.maxY),
                      width: abs(r.width), height: abs(r.height))
    }

    static func cgColor(hex: UInt32, alpha: CGFloat = 1.0) -> CGColor {
        return CGColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    static let mosaicBorderColor: CGColor = cgColor(hex: 0x666666)
    static let mosaicFillColor: CGColor = cgColor(hex: 0x999999, alpha: 0.3)

    /// Shared CIContext — expensive to create, reused across canvas and export
    static let sharedCIContext = CIContext(options: [.workingColorSpace: NSNull()])

    /// Shared DateFormatter for screenshot filenames
    static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd_HHmmss"
        return df
    }()

    static let displayDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .medium
        return df
    }()
}

// MARK: - Screenshot Entry (for persistence)

struct ScreenshotEntry: Codable {
    let id: String
    let timestamp: Date
    let imageFilename: String
    let thumbnailFilename: String
    let annotationsData: Data?

    init(id: String = UUID().uuidString, timestamp: Date = Date(),
         imageFilename: String, thumbnailFilename: String,
         annotationsData: Data? = nil) {
        self.id = id
        self.timestamp = timestamp
        self.imageFilename = imageFilename
        self.thumbnailFilename = thumbnailFilename
        self.annotationsData = annotationsData
    }
}
