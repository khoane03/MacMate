import Foundation

struct CloudinaryConfiguration: Codable {
    let cloudName: String
    let uploadPreset: String

    init?(cloudName: String, uploadPreset: String) {
        let name = cloudName.trimmingCharacters(in: .whitespacesAndNewlines)
        let preset = uploadPreset.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
        guard !name.isEmpty, name.unicodeScalars.allSatisfy({ allowed.contains($0) }),
              !preset.isEmpty, preset.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        self.cloudName = name
        self.uploadPreset = preset
    }
}

enum CloudinaryError: LocalizedError {
    case keychain
    case invalidResponse
    case uploadFailed(Int)

    var errorDescription: String? {
        switch self {
        case .keychain: return "Không thể lưu hoặc đọc cấu hình Cloudinary trong Keychain."
        case .invalidResponse: return "Cloudinary không trả về liên kết ảnh HTTPS hợp lệ."
        case .uploadFailed(400), .uploadFailed(401), .uploadFailed(403):
            return "Cloudinary từ chối ảnh. Kiểm tra cloud name, unsigned preset và định dạng PNG."
        case .uploadFailed(404): return "Cloudinary không tìm thấy môi trường đã cấu hình."
        case .uploadFailed(413): return "Ảnh vượt giới hạn tải lên của Cloudinary."
        case .uploadFailed(429): return "Cloudinary đang giới hạn số lượt tải. Hãy thử lại sau."
        case .uploadFailed(let status): return "Tải ảnh lên Cloudinary thất bại (HTTP \(status))."
        }
    }
}

final class CloudinaryUploadControl: @unchecked Sendable {
    enum Cancellation {
        case beforeSending
        case whileSending
    }

    private enum Phase {
        case preparing, sending, awaitingResponse
        case cancelled
    }

    private let lock = NSLock()
    private var phase = Phase.preparing

    func beginSending() throws {
        try lock.withLock {
            guard phase == .preparing else { throw CancellationError() }
            phase = .sending
        }
    }

    func bodyWasSent() {
        lock.withLock {
            if phase == .sending { phase = .awaitingResponse }
        }
    }

    var isAwaitingResponse: Bool {
        lock.withLock { phase == .awaitingResponse }
    }

    func cancel() -> Cancellation? {
        lock.withLock {
            let result: Cancellation
            switch phase {
            case .preparing: result = .beforeSending
            case .sending: result = .whileSending
            case .awaitingResponse, .cancelled: return nil
            }
            phase = .cancelled
            return result
        }
    }
}

struct CloudinaryUploader {
    static let shared = CloudinaryUploader()

    private struct UploadedImage: Decodable {
        let secureURL: URL

        private enum CodingKeys: String, CodingKey {
            case secureURL = "secure_url"
        }
    }

    private let session: URLSession

    init(session: URLSession = URLSession(configuration: .ephemeral)) {
        self.session = session
    }

    func upload(
        file: URL, configuration: CloudinaryConfiguration,
        control: CloudinaryUploadControl,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        try Task.checkCancellation()

        let boundary = UUID().uuidString
        let body = file.deletingLastPathComponent().appendingPathComponent("upload-\(boundary).multipart")
        defer { try? FileManager.default.removeItem(at: body) }
        try writeMultipart(file: file, to: body, preset: configuration.uploadPreset, boundary: boundary)

        var endpoint = URLComponents()
        endpoint.scheme = "https"
        endpoint.host = "api.cloudinary.com"
        endpoint.path = "/v1_1/\(configuration.cloudName)/image/upload"
        guard let url = endpoint.url else { throw CloudinaryError.invalidResponse }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        guard let byteCount = try body.resourceValues(forKeys: [.fileSizeKey]).fileSize, byteCount > 0 else {
            throw CloudinaryError.invalidResponse
        }

        try control.beginSending()
        let (data, response) = try await session.upload(
            for: request, fromFile: body,
            delegate: ProgressDelegate(control: control, byteCount: Int64(byteCount), report: onProgress)
        )
        guard let response = response as? HTTPURLResponse else { throw CloudinaryError.invalidResponse }
        guard (200..<300).contains(response.statusCode) else { throw CloudinaryError.uploadFailed(response.statusCode) }
        guard let image = try? JSONDecoder().decode(UploadedImage.self, from: data),
              image.secureURL.scheme == "https", let host = image.secureURL.host, !host.isEmpty,
              image.secureURL.user == nil, image.secureURL.password == nil else {
            throw CloudinaryError.invalidResponse
        }
        return image.secureURL
    }

    private func writeMultipart(file: URL, to body: URL, preset: String, boundary: String) throws {
        try Data().write(to: body, options: .withoutOverwriting)
        let output = try FileHandle(forWritingTo: body)
        defer { try? output.close() }
        let input = try FileHandle(forReadingFrom: file)
        defer { try? input.close() }

        let filename = file.lastPathComponent.replacingOccurrences(of: "\\", with: "_")
            .replacingOccurrences(of: "\"", with: "_")
            .replacingOccurrences(of: "\r", with: "_")
            .replacingOccurrences(of: "\n", with: "_")
        let headers = "--\(boundary)\r\nContent-Disposition: form-data; name=\"upload_preset\"\r\n\r\n\(preset)\r\n"
            + "--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\nContent-Type: image/png\r\n\r\n"
        try output.write(contentsOf: Data(headers.utf8))
        while let chunk = try input.read(upToCount: 256 * 1024), !chunk.isEmpty {
            try Task.checkCancellation()
            try output.write(contentsOf: chunk)
        }
        try output.write(contentsOf: Data("\r\n--\(boundary)--\r\n".utf8))
    }

    private final class ProgressDelegate: NSObject, URLSessionTaskDelegate {
        let control: CloudinaryUploadControl
        let byteCount: Int64
        let report: @Sendable (Double) -> Void

        init(control: CloudinaryUploadControl, byteCount: Int64, report: @escaping @Sendable (Double) -> Void) {
            self.control = control
            self.byteCount = byteCount
            self.report = report
        }

        func urlSession(
            _ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
            totalBytesSent: Int64, totalBytesExpectedToSend: Int64
        ) {
            if totalBytesSent >= byteCount { control.bodyWasSent() }
            report(min(1, Double(totalBytesSent) / Double(byteCount)))
        }
    }
}
