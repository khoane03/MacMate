import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ScreenshotInk: String, CaseIterable {
    case red = "Đỏ"
    case yellow = "Vàng"
    case blue = "Xanh"
    case white = "Trắng"
    case black = "Đen"

    var cgColor: CGColor {
        switch self {
        case .red: return CGColor(red: 1, green: 0.22, blue: 0.27, alpha: 1)
        case .yellow: return CGColor(red: 1, green: 0.78, blue: 0.12, alpha: 1)
        case .blue: return CGColor(red: 0.14, green: 0.56, blue: 1, alpha: 1)
        case .white: return CGColor(gray: 1, alpha: 1)
        case .black: return CGColor(gray: 0, alpha: 1)
        }
    }
}

struct ScreenshotMark {
    enum Shape {
        case stroke([CGPoint])
        case rectangle(CGRect)
        case arrow(CGPoint, CGPoint)
        case text(String, at: CGPoint, size: CGFloat)
    }

    var shape: Shape
    let ink: ScreenshotInk
    let lineWidth: CGFloat

    // Both the preview and export use top-left image coordinates.
    func draw(in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        context.setFillColor(ink.cgColor)
        context.setStrokeColor(ink.cgColor)
        context.setLineWidth(lineWidth)
        context.setLineJoin(.round)
        context.setLineCap(.round)

        switch shape {
        case .stroke(let points):
            if points.count == 1, let point = points.first {
                let dot = CGRect(x: point.x - lineWidth / 2, y: point.y - lineWidth / 2, width: lineWidth, height: lineWidth)
                context.fillEllipse(in: dot)
            } else {
                context.addLines(between: points)
                context.strokePath()
            }
        case .rectangle(let rect):
            context.stroke(rect)
        case .arrow(let start, let end):
            let delta = CGVector(dx: end.x - start.x, dy: end.y - start.y)
            let length = hypot(delta.dx, delta.dy)
            guard length > 0 else { return }

            let headLength = min(length * 0.36, lineWidth * 4.5)
            let unit = CGVector(dx: delta.dx / length, dy: delta.dy / length)
            let base = CGPoint(x: end.x - unit.dx * headLength, y: end.y - unit.dy * headLength)
            let sideways = CGVector(dx: -unit.dy * headLength * 0.55, dy: unit.dx * headLength * 0.55)
            context.addLines(between: [start, end])
            context.addLines(between: [
                CGPoint(x: base.x + sideways.dx, y: base.y + sideways.dy),
                end,
                CGPoint(x: base.x - sideways.dx, y: base.y - sideways.dy)
            ])
            context.strokePath()
        case .text(let text, let position, let size):
            let font = CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
            let attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink.cgColor
            ]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
            context.translateBy(x: position.x, y: position.y + CTFontGetAscent(font))
            context.scaleBy(x: 1, y: -1)
            context.textMatrix = .identity
            context.textPosition = .zero
            CTLineDraw(line, context)
        }
    }
}

struct ScreenshotEdits {
    var crop: CGRect
    var marks: [ScreenshotMark] = []
}

enum ScreenshotPNG {
    static func data(original: CGImage, edits: ScreenshotEdits) throws -> Data {
        let image = try render(original: original, edits: edits)
        let buffer = NSMutableData()
        let destination = CGImageDestinationCreateWithData(buffer, UTType.png.identifier as CFString, 1, nil)
        try encode(image, to: destination)
        return buffer as Data
    }

    static func write(original: CGImage, edits: ScreenshotEdits, to url: URL, replaceExisting: Bool) throws {
        let image = try render(original: original, edits: edits)
        let directory = url.deletingLastPathComponent()
        let temporaryURL = directory.appendingPathComponent(".MacMate-\(UUID().uuidString).png")
        let files = FileManager.default
        defer { try? files.removeItem(at: temporaryURL) }

        let destination = CGImageDestinationCreateWithURL(temporaryURL as CFURL, UTType.png.identifier as CFString, 1, nil)
        try encode(image, to: destination)

        if replaceExisting, files.fileExists(atPath: url.path) {
            _ = try files.replaceItemAt(url, withItemAt: temporaryURL)
        } else {
            try files.moveItem(at: temporaryURL, to: url)
        }
    }

    private static func encode(_ image: CGImage, to destination: CGImageDestination?) throws {
        guard let destination else { throw ScreenshotError.exportFailed }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw ScreenshotError.exportFailed }
    }

    private static func render(original: CGImage, edits: ScreenshotEdits) throws -> CGImage {
        let bounds = CGRect(x: 0, y: 0, width: original.width, height: original.height)
        let crop = edits.crop.integral.intersection(bounds)
        guard !crop.isEmpty, let background = crop == bounds ? original : original.cropping(to: crop) else {
            throw ScreenshotError.imageProcessing
        }
        guard !edits.marks.isEmpty else { return background }

        let colorSpace = original.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil, width: background.width, height: background.height, bitsPerComponent: 8,
            bytesPerRow: 0, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw ScreenshotError.imageProcessing }

        context.draw(background, in: CGRect(origin: .zero, size: crop.size))
        context.translateBy(x: 0, y: crop.height)
        context.scaleBy(x: 1, y: -1)
        context.translateBy(x: -crop.minX, y: -crop.minY)
        for mark in edits.marks { mark.draw(in: context) }
        guard let image = context.makeImage() else { throw ScreenshotError.imageProcessing }
        return image
    }
}
