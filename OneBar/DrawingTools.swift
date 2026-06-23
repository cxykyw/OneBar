import Cocoa

// MARK: - Tool Delegate (canvas → editor controller)

protocol CanvasToolDelegate: AnyObject {
    var activeTool: AnnotationTool { get }
    var currentColor: CGColor { get }
    var currentStrokeWidth: CGFloat { get }
    var fillColor: CGColor { get }
    var stepCounter: Int { get set }
    var textFontSize: CGFloat { get }

    /// Called before an operation that changes canvas content, to record an undo snapshot
    func pushUndoSnapshot()
    func canvasNeedsDisplay()
}

// MARK: - Drawing Tool Handler Base

class DrawingToolHandler: NSObject {
    unowned var toolDelegate: CanvasToolDelegate?
    var startPoint: NSPoint = .zero
    var currentElement: AnnotationElement?

    class func create(for tool: AnnotationTool, delegate: CanvasToolDelegate?) -> DrawingToolHandler {
        switch tool {
        case .select:    return SelectToolHandler()
        case .rectangle: return DragShapeToolHandler(makeElement: { rect, d in
            RectElement(rect: rect, strokeColor: d.currentColor, fillColor: d.fillColor,
                        strokeWidth: d.currentStrokeWidth)
        })
        case .ellipse:   return DragShapeToolHandler(makeElement: { rect, d in
            EllipseElement(rect: rect, strokeColor: d.currentColor, fillColor: d.fillColor,
                           strokeWidth: d.currentStrokeWidth)
        })
        case .highlight: return DragShapeToolHandler(makeElement: { rect, _ in
            HighlightElement(rect: rect, color: CGColor(srgbRed: 1, green: 0.8, blue: 0, alpha: 0.35))
        })
        case .mosaic:    return DragShapeToolHandler(makeElement: { rect, _ in
            MosaicElement(rect: rect)
        }, minimumSize: 5)
        case .arrow:     return ArrowToolHandler()
        case .line:      return LineToolHandler()
        case .freehand:  return FreehandToolHandler()
        case .text:      return TextToolHandler()
        case .number:    return NumberToolHandler()
        }
    }

    func handleMouseDown(at point: NSPoint, canvas: AnnotationCanvasView) {}
    func handleMouseDragged(to point: NSPoint, canvas: AnnotationCanvasView) {}
    func handleMouseUp(at point: NSPoint, canvas: AnnotationCanvasView) {}
}

// MARK: - Generic Drag-to-Shape Tool (replaces Rectangle/Ellipse/Highlight/Mosaic)

final class DragShapeToolHandler: DrawingToolHandler {
    typealias ElementFactory = (NSRect, CanvasToolDelegate) -> AnnotationElement
    private let makeElement: ElementFactory
    private let minimumSize: CGFloat

    init(makeElement: @escaping ElementFactory, minimumSize: CGFloat = 0) {
        self.makeElement = makeElement
        self.minimumSize = minimumSize
    }

    override func handleMouseDown(at point: NSPoint, canvas: AnnotationCanvasView) {
        startPoint = point
        let el = makeElement(NSRect(origin: point, size: .zero), toolDelegate!)
        el.isInProgress = true
        currentElement = el
        toolDelegate?.pushUndoSnapshot()
        canvas.elements.append(el)
        toolDelegate?.canvasNeedsDisplay()
    }

    override func handleMouseDragged(to point: NSPoint, canvas: AnnotationCanvasView) {
        guard let rb = currentElement as? RectBasedAnnotation else { return }
        rb.rect = NSRect(
            x: min(startPoint.x, point.x), y: min(startPoint.y, point.y),
            width: abs(point.x - startPoint.x), height: abs(point.y - startPoint.y)
        )
        toolDelegate?.canvasNeedsDisplay()
    }

    override func handleMouseUp(at point: NSPoint, canvas: AnnotationCanvasView) {
        if minimumSize > 0, let rb = currentElement as? RectBasedAnnotation {
            if rb.rect.width < minimumSize || rb.rect.height < minimumSize {
                canvas.elements.removeLast()
            }
        }
        currentElement?.isInProgress = false
        toolDelegate?.canvasNeedsDisplay()
    }
}

// MARK: - Arrow Tool

final class ArrowToolHandler: DrawingToolHandler {
    override func handleMouseDown(at point: NSPoint, canvas: AnnotationCanvasView) {
        startPoint = point
        let el = ArrowElement(
            start: point, end: point,
            strokeColor: toolDelegate?.currentColor ?? CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1),
            strokeWidth: toolDelegate?.currentStrokeWidth ?? 3
        )
        el.isInProgress = true
        currentElement = el
        toolDelegate?.pushUndoSnapshot()
        canvas.elements.append(el)
        toolDelegate?.canvasNeedsDisplay()
    }

    override func handleMouseDragged(to point: NSPoint, canvas: AnnotationCanvasView) {
        (currentElement as? ArrowElement)?.end = point
        toolDelegate?.canvasNeedsDisplay()
    }

    override func handleMouseUp(at point: NSPoint, canvas: AnnotationCanvasView) {
        guard let el = currentElement as? ArrowElement else { return }
        let dx = el.end.x - el.start.x
        let dy = el.end.y - el.start.y
        if sqrt(dx*dx + dy*dy) < 5 {
            canvas.elements.removeLast()
        }
        currentElement?.isInProgress = false
        toolDelegate?.canvasNeedsDisplay()
    }
}

// MARK: - Line Tool

final class LineToolHandler: DrawingToolHandler {
    override func handleMouseDown(at point: NSPoint, canvas: AnnotationCanvasView) {
        startPoint = point
        let el = LineElement(
            start: point, end: point,
            strokeColor: toolDelegate?.currentColor ?? CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1),
            strokeWidth: toolDelegate?.currentStrokeWidth ?? 3
        )
        el.isInProgress = true
        currentElement = el
        toolDelegate?.pushUndoSnapshot()
        canvas.elements.append(el)
        toolDelegate?.canvasNeedsDisplay()
    }

    override func handleMouseDragged(to point: NSPoint, canvas: AnnotationCanvasView) {
        (currentElement as? LineElement)?.end = point
        toolDelegate?.canvasNeedsDisplay()
    }

    override func handleMouseUp(at point: NSPoint, canvas: AnnotationCanvasView) {
        currentElement?.isInProgress = false
        toolDelegate?.canvasNeedsDisplay()
    }
}

// MARK: - Freehand Tool

final class FreehandToolHandler: DrawingToolHandler {
    override func handleMouseDown(at point: NSPoint, canvas: AnnotationCanvasView) {
        let el = FreehandElement(
            points: [point],
            strokeColor: toolDelegate?.currentColor ?? CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1),
            strokeWidth: toolDelegate?.currentStrokeWidth ?? 3
        )
        el.isInProgress = true
        currentElement = el
        toolDelegate?.pushUndoSnapshot()
        canvas.elements.append(el)
        toolDelegate?.canvasNeedsDisplay()
    }

    override func handleMouseDragged(to point: NSPoint, canvas: AnnotationCanvasView) {
        (currentElement as? FreehandElement)?.points.append(point)
        toolDelegate?.canvasNeedsDisplay()
    }

    override func handleMouseUp(at point: NSPoint, canvas: AnnotationCanvasView) {
        currentElement?.isInProgress = false
        toolDelegate?.canvasNeedsDisplay()
    }
}

// MARK: - Text Tool

final class TextToolHandler: DrawingToolHandler, NSTextFieldDelegate {
    private var textField: NSTextField?

    override func handleMouseDown(at point: NSPoint, canvas: AnnotationCanvasView) {
        startPoint = point

        let color = toolDelegate?.currentColor ?? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        let fontSize = toolDelegate?.textFontSize ?? 16

        let tf = NSTextField(frame: NSRect(x: point.x - 50, y: point.y - fontSize/2, width: 120, height: fontSize + 8))
        tf.isBordered = true
        tf.bezelStyle = .roundedBezel
        tf.font = NSFont.systemFont(ofSize: fontSize)
        tf.textColor = NSColor(cgColor: color)
        tf.drawsBackground = true
        tf.backgroundColor = NSColor.black.withAlphaComponent(0.6)
        tf.delegate = self
        tf.tag = 1001
        tf.stringValue = ""
        tf.placeholderString = "输入文字..."

        canvas.addSubview(tf)
        canvas.activeTextHandler = self
        textField = tf
        canvas.window?.makeFirstResponder(tf)
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        defer {
            (textField?.superview as? AnnotationCanvasView)?.activeTextHandler = nil
            textField?.removeFromSuperview()
            textField = nil
        }
        guard let tf = textField, !tf.stringValue.isEmpty,
              let canvas = tf.superview as? AnnotationCanvasView else { return }

        let color = toolDelegate?.currentColor ?? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        let fontSize = toolDelegate?.textFontSize ?? 16

        let el = TextElement(origin: startPoint, text: tf.stringValue, color: color, fontSize: fontSize)
        el.isInProgress = false

        canvas.toolDelegate?.pushUndoSnapshot()
        canvas.elements.append(el)
        canvas.toolDelegate?.canvasNeedsDisplay()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            control.resignFirstResponder()
            return true
        }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            (textField?.superview as? AnnotationCanvasView)?.activeTextHandler = nil
            textField?.removeFromSuperview()
            textField = nil
            return true
        }
        return false
    }
}

// MARK: - Number Tool

final class NumberToolHandler: DrawingToolHandler {
    override func handleMouseDown(at point: NSPoint, canvas: AnnotationCanvasView) {
        let index = toolDelegate?.stepCounter ?? 1
        toolDelegate?.stepCounter = index + 1
        let el = NumberElement(
            center: point, index: index,
            color: toolDelegate?.currentColor ?? CGColor(srgbRed: 0.2, green: 0.5, blue: 1, alpha: 1)
        )
        el.isInProgress = false
        currentElement = el
        toolDelegate?.pushUndoSnapshot()
        canvas.elements.append(el)
        toolDelegate?.canvasNeedsDisplay()
    }
}

// MARK: - Select Tool

final class SelectToolHandler: DrawingToolHandler {
    private var selectedElement: AnnotationElement?
    private var didSnapshot = false

    override func handleMouseDown(at point: NSPoint, canvas: AnnotationCanvasView) {
        didSnapshot = false
        for el in canvas.elements.reversed() {
            if el.hitTest(point, canvasSize: canvas.bounds.size, imageSize: canvas.imageSize) {
                currentElement = el
                selectedElement = el
                startPoint = point
                return
            }
        }
        currentElement = nil
        selectedElement = nil
    }

    override func handleMouseDragged(to point: NSPoint, canvas: AnnotationCanvasView) {
        guard let el = currentElement else { return }
        if !didSnapshot {
            toolDelegate?.pushUndoSnapshot()
            didSnapshot = true
        }
        let dx = point.x - startPoint.x
        let dy = point.y - startPoint.y
        el.translateBy(dx: dx, dy: dy)
        startPoint = point
        toolDelegate?.canvasNeedsDisplay()
    }

    override func handleMouseUp(at point: NSPoint, canvas: AnnotationCanvasView) {
        currentElement = nil
    }
}
