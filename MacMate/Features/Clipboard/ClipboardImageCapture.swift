import AppKit
import ImageIO
import UniformTypeIdentifiers

extension NSPasteboard.PasteboardType {
    static let macMateScreenshot = Self("com.app.MacMate.screenshot-png")
}

struct ClipboardImageCapture {
    struct Thumbnail {
        let width: Int
        let height: Int
        let jpeg: Data
    }

    static let imageTypes: [NSPasteboard.PasteboardType] = [.png, .tiff]
        + NSImage.imageTypes.map { NSPasteboard.PasteboardType($0) }

    static func makeThumbnail(from data: Data) -> Thumbnail? {
        let maxDimension = 400
        let loadOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        if let source = CGImageSourceCreateWithData(data as CFData, loadOptions),
           let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let width = properties[kCGImagePropertyPixelWidth] as? Int,
           let height = properties[kCGImagePropertyPixelHeight] as? Int {
            guard width > 2, height > 2 else { return nil }
            let options = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxDimension
            ] as CFDictionary
            if let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options),
               let jpeg = encodeJPEG(thumbnail) {
                let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
                return (5...8).contains(orientation)
                    ? Thumbnail(width: height, height: width, jpeg: jpeg)
                    : Thumbnail(width: width, height: height, jpeg: jpeg)
            }
        }

        // AppKit also accepts formats such as PDF that ImageIO may not thumbnail.
        guard let image = NSImage(data: data), image.size.width > 2, image.size.height > 2 else { return nil }
        let scale = min(1, CGFloat(maxDimension) / max(image.size.width, image.size.height))
        let width = max(1, Int(image.size.width * scale))
        let height = max(1, Int(image.size.height * scale))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let graphics = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        image.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        guard let thumbnail = context.makeImage(), let jpeg = encodeJPEG(thumbnail) else { return nil }
        return Thumbnail(width: Int(image.size.width), height: Int(image.size.height), jpeg: jpeg)
    }

    private static func encodeJPEG(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.65] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
