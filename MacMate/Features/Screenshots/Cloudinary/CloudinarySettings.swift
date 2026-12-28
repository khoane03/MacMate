import Combine
import Foundation
import Security

@MainActor
final class CloudinarySettings: ObservableObject {
    static let shared = CloudinarySettings()

    @Published private(set) var configuration: CloudinaryConfiguration?
    @Published private(set) var errorMessage: String?

    private let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "com.app.MacMate") + ".cloudinary",
        kSecAttrAccount as String: "upload-preset"
    ]

    private init() {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        guard status != errSecItemNotFound else { return }
        if status == errSecSuccess, let data = result as? Data,
           let saved = try? JSONDecoder().decode(CloudinaryConfiguration.self, from: data) {
            configuration = CloudinaryConfiguration(cloudName: saved.cloudName, uploadPreset: saved.uploadPreset)
        } else {
            errorMessage = CloudinaryError.keychain.localizedDescription
        }
    }

    @discardableResult
    func save(_ configuration: CloudinaryConfiguration) -> Bool {
        do {
            let data = try JSONEncoder().encode(configuration)
            let values = [kSecValueData as String: data]
            var status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
            if status == errSecItemNotFound {
                status = SecItemAdd(query.merging(values) { _, new in new } as CFDictionary, nil)
            }
            guard status == errSecSuccess else { throw CloudinaryError.keychain }
            self.configuration = configuration
            errorMessage = nil
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func removeConfiguration() {
        let status = SecItemDelete(query as CFDictionary)
        if status == errSecSuccess || status == errSecItemNotFound {
            configuration = nil
            errorMessage = nil
        } else {
            errorMessage = CloudinaryError.keychain.localizedDescription
        }
    }
}
