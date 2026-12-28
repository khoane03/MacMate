import AppKit

final class ScreenshotSelectionPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    init(screen: NSScreen, complete: @escaping (CGRect?) -> Void) {
        super.init(
            contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        setFrame(screen.frame, display: false)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        animationBehavior = .none
        isReleasedWhenClosed = false

        let selectionView = ScreenshotSelectionView(frame: CGRect(origin: .zero, size: screen.frame.size))
        selectionView.complete = complete
        contentView = selectionView
        initialFirstResponder = selectionView
    }
}

private final class ScreenshotSelectionView: NSView {
    var complete: ((CGRect?) -> Void)?
    private var start: CGPoint?
    private var selection: CGRect?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseDown(with event: NSEvent) {
        start = point(for: event)
        selection = nil
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        selection = rectangle(from: start, to: point(for: event))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let start else { return }
        let region = rectangle(from: start, to: point(for: event)).intersection(bounds)
        if region.width >= 2 && region.height >= 2 {
            complete?(region)
        } else {
            self.start = nil
            selection = nil
            needsDisplay = true
        }
    }

    override func cancelOperation(_ sender: Any?) { complete?(nil) }
    override func rightMouseDown(with event: NSEvent) { complete?(nil) }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            cancelOperation(nil)
        } else {
            super.keyDown(with: event)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.current?.cgContext.clear(dirtyRect)
        let shaded = NSBezierPath(rect: bounds)
        if let selection { shaded.appendRect(selection) }
        shaded.windingRule = .evenOdd
        NSColor.black.withAlphaComponent(0.36).setFill()
        shaded.fill()

        if let selection {
            NSColor.white.setStroke()
            NSBezierPath(rect: selection).stroke()
        }

        let instructions = NSAttributedString(
            string: selection.map { "\(Int($0.width)) × \(Int($0.height)) pt  ·  Thả để chụp  ·  Esc để hủy" }
                ?? "Kéo để chọn vùng chụp  ·  Esc để hủy",
            attributes: [.font: NSFont.systemFont(ofSize: 14, weight: .medium), .foregroundColor: NSColor.white]
        )
        let size = instructions.size()
        let location = CGPoint(x: bounds.midX - size.width / 2, y: selection.map { $0.minY > 64 ? $0.minY - 42 : min(bounds.maxY - 44, $0.maxY + 14) } ?? 36)
        NSColor.black.withAlphaComponent(0.74).setFill()
        let label = CGRect(origin: location, size: size).insetBy(dx: -12, dy: -8)
        NSBezierPath(roundedRect: label, xRadius: 8, yRadius: 8).fill()
        instructions.draw(at: location)
    }

    private func point(for event: NSEvent) -> CGPoint {
        let point = convert(event.locationInWindow, from: nil)
        return CGPoint(x: min(max(point.x, bounds.minX), bounds.maxX), y: min(max(point.y, bounds.minY), bounds.maxY))
    }

    private func rectangle(from start: CGPoint, to end: CGPoint) -> CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
    }
}
