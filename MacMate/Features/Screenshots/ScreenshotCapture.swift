import AppKit
import ScreenCaptureKit
import CoreGraphics

enum ScreenshotError: LocalizedError {
    case permission
    case displayUnavailable
    case editorLimitReached(Int)
    case imageProcessing
    case exportFailed
    case copyFailed

    var errorDescription: String? {
        switch self {
        case .permission: return "MacMate cần quyền Ghi màn hình để chụp ảnh."
        case .displayUnavailable: return "Không tìm thấy màn hình đã chọn. Hãy thử chụp lại."
        case .editorLimitReached(let limit):
            return "Đang mở \(limit) ảnh. Hãy lưu hoặc đóng một ảnh trước khi chụp tiếp."
        case .imageProcessing: return "Không thể xử lý ảnh chụp."
        case .exportFailed: return "Không thể tạo tệp PNG."
        case .copyFailed: return "Không thể sao chép ảnh vào clipboard."
        }
    }
}

struct ScreenshotImage {
    let original: CGImage
    let preview: CGImage

    var bounds: CGRect {
        CGRect(x: 0, y: 0, width: original.width, height: original.height)
    }
}

enum ScreenshotCapture {
    static func take(
        displayID: CGDirectDisplayID,
        displaySize: CGSize,
        region: CGRect?,
        excluding windowID: CGWindowID?
    ) async throws -> ScreenshotImage {
        guard CGPreflightScreenCaptureAccess() else { throw ScreenshotError.permission }

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw ScreenshotError.displayUnavailable
        }

        let excludedWindows = content.windows.filter { $0.windowID == windowID }
        let filter = SCContentFilter(display: display, excludingWindows: excludedWindows)
        let configuration = SCStreamConfiguration()
        configuration.showsCursor = false
        configuration.captureResolution = .best

        let scale = CGFloat(filter.pointPixelScale)
        guard scale.isFinite, scale > 0 else { throw ScreenshotError.displayUnavailable }
        if let region {
            // The flipped selection view and sourceRect both use display-local points.
            let pixels = region.applying(CGAffineTransform(scaleX: scale, y: scale)).integral
            configuration.sourceRect = pixels.applying(CGAffineTransform(scaleX: 1 / scale, y: 1 / scale))
            configuration.width = Int(pixels.width)
            configuration.height = Int(pixels.height)
        } else {
            configuration.width = Int((displaySize.width * scale).rounded())
            configuration.height = Int((displaySize.height * scale).rounded())
        }

        let original = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        return ScreenshotImage(original: original, preview: makePreview(original))
    }

    private static func makePreview(_ image: CGImage) -> CGImage {
        let maximumDimension = 1600
        let largestDimension = max(image.width, image.height)
        guard largestDimension > maximumDimension else { return image }

        let scale = Double(maximumDimension) / Double(largestDimension)
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage() ?? image
    }
}
