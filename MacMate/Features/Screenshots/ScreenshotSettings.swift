import AppKit
import Combine

@MainActor
final class ScreenshotSettings: ObservableObject {
    static let shared = ScreenshotSettings()

    private static let folderKey = "screenshot_save_folder"
    @Published private(set) var folder: URL
    @Published private(set) var folderError: String?

    var folderPath: String { folder.path }

    private init() {
        if let path = UserDefaults.standard.string(forKey: Self.folderKey) {
            folder = URL(fileURLWithPath: path, isDirectory: true)
        } else {
            folder = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser
        }
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = "Chọn thư mục lưu ảnh chụp"
        panel.prompt = "Chọn thư mục"
        panel.directoryURL = folder
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url, let self else { return }
            guard FileManager.default.isWritableFile(atPath: url.path) else {
                self.folderError = "Không thể ghi vào thư mục này."
                return
            }
            self.folder = url
            self.folderError = nil
            UserDefaults.standard.set(url.path, forKey: Self.folderKey)
        }
    }
}
