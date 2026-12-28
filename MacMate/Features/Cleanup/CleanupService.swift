import AppKit
import Foundation

enum CleanupMode: String, CaseIterable, Identifiable, Sendable {
    case uninstall = "Gỡ app"
    case aiCaches = "Cache AI"
    case systemJunk = "Rác hệ thống"
    case trash = "Thùng rác"

    var id: Self { self }

    var description: String {
        switch self {
        case .uninstall: return "Tìm ứng dụng đã cài, cache và dữ liệu đi kèm tại các vị trí đã biết."
        case .aiCaches: return "Tìm cache đã biết của ChatGPT, Codex, Claude, Cursor, Windsurf và GitHub Copilot."
        case .systemJunk: return "Quét cache macOS đã biết và báo cáo chẩn đoán cũ hơn 7 ngày trong thư mục người dùng."
        case .trash: return "Xem và xóa vĩnh viễn các mục đã chọn trong ~/.Trash của tài khoản này."
        }
    }
}

enum CleanupTrashAccess: Sendable {
    case available
    case denied
    case unavailable

    var granted: Bool? {
        switch self {
        case .available: return true
        case .denied: return false
        case .unavailable: return nil
        }
    }
}

struct CleanupApp: Identifiable, Sendable {
    let url: URL
    let bundleID: String
    let entry: CleanupEntry
    var id: URL { url }
    var name: String { url.deletingPathExtension().lastPathComponent }
    var needsFinderForPurge: Bool { entry.owner == 0 }
}

struct CleanupItem: Identifiable, Sendable {
    let url: URL
    let label: String
    let entry: CleanupEntry
    let selectedByDefault: Bool
    var id: URL { url }
}

struct CleanupAppList: Sendable {
    let apps: [CleanupApp]
    let notices: [String]
}

struct CleanupPlan: Sendable {
    let mode: CleanupMode
    let app: CleanupApp?
    var items: [CleanupItem]
    var notices: [String] = []
    var trashSnapshots: [URL: CleanupTrashSnapshot] = [:]
    var trashAccessDenied = false
    var needsFinder = false
    var canResetPrivacyPermissions = false
}

enum CleanupPermissionHint: Hashable, Sendable {
    case fullDiskAccess
    case appManagement
}

struct CleanupResult: Sendable {
    var completed = 0
    var failures: [String] = []
    var finderApp: URL?
    var privacyPermissionsReset = false
    var permissionHints: Set<CleanupPermissionHint> = []
}

actor CleanupService {
    private let home: URL
    private let applications: URL
    private let ownBundleID: String?
    private let owner = getuid()

    private static let aiCacheIDs = [
        "com.openai.chat", "com.openai.codex", "com.anthropic.claudefordesktop",
        "com.todesktop.230313mzl4w4u92", "com.exafunction.windsurf", "com.github.githubapp"
    ]

    private static let systemCacheIDs = ["com.apple.helpd", "com.apple.helpviewer", "com.apple.AppStore"]
    private static let diagnosticExtensions: Set<String> = ["ips", "crash", "hang", "spin", "diag", "panic"]

    init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        applications: URL = URL(fileURLWithPath: "/Applications", isDirectory: true),
        ownBundleID: String? = Bundle.main.bundleIdentifier
    ) {
        self.home = home.standardizedFileURL
        self.applications = applications.standardizedFileURL
        self.ownBundleID = ownBundleID?.lowercased()
    }

    private var personalApplications: URL { home.appending(path: "Applications", directoryHint: .isDirectory) }
    private var library: URL { home.appending(path: "Library", directoryHint: .isDirectory) }
    private var trash: URL { home.appending(path: ".Trash", directoryHint: .isDirectory) }

    func installedApps() -> CleanupAppList {
        var apps: [CleanupApp] = []
        var notices: [String] = []
        for root in [applications, personalApplications] {
            do {
                let matches = try withAppDirectory(root) { directory in
                    try CleanupFileSystem.names(in: directory)
                        .filter { ($0 as NSString).pathExtension.lowercased() == "app" }
                        .compactMap { try? inspectApp(named: $0, in: root, at: directory) }
                }
                apps.append(contentsOf: matches)
            } catch let error as CleanupError where error.isMissing && root == personalApplications {
                continue
            } catch {
                notices.append("Không đọc được \(root.path). \(error.localizedDescription)")
            }
        }
        return CleanupAppList(
            apps: apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending },
            notices: notices
        )
    }

    func uninstallPlan(for app: CleanupApp) throws -> CleanupPlan {
        let current = try inspectApp(at: app.url)
        guard current.entry == app.entry, current.bundleID == app.bundleID else { throw CleanupError.changed }

        let installed = installedApps()
        var plan = CleanupPlan(
            mode: .uninstall, app: app,
            items: [CleanupItem(url: app.url, label: "Ứng dụng", entry: app.entry, selectedByDefault: true)],
            notices: installed.notices
        )
        guard installed.notices.isEmpty,
              installed.apps.filter({ $0.bundleID.lowercased() == app.bundleID.lowercased() }).count == 1
        else {
            plan.notices.append("Dữ liệu dùng chung được giữ lại khi có nhiều bản cài hoặc không đọc được danh sách ứng dụng.")
            return plan
        }
        plan.canResetPrivacyPermissions = true

        let associatedPaths: [(String, String, String, Bool)] = [
            ("Caches", app.bundleID, "Cache", true),
            ("Application Support", app.bundleID, "Dữ liệu ứng dụng", false),
            ("Preferences", app.bundleID + ".plist", "Tùy chọn ứng dụng", false),
            ("Logs", app.bundleID, "Nhật ký", false),
            ("Saved Application State", app.bundleID + ".savedState", "Trạng thái đã lưu", false),
            ("HTTPStorages", app.bundleID, "Dữ liệu HTTP", false),
            ("WebKit", app.bundleID, "Dữ liệu WebKit", false),
            ("Containers", app.bundleID, "Vùng chứa ứng dụng", false)
        ]
        for (folder, name, label, selected) in associatedPaths {
            let url = library.appending(path: folder).appending(path: name)
            addPersonalItem(at: url, label: label, selected: selected, to: &plan)
        }
        addPersonalItem(at: sandboxCache(for: app.bundleID), label: "Cache trong vùng chứa",
                        selected: true, to: &plan)
        addKnownAppData(for: app.bundleID, to: &plan)
        return plan
    }

    private func addKnownAppData(for bundleID: String, to plan: inout CleanupPlan) {
        switch bundleID.lowercased() {
        case "com.google.chrome":
            addPersonalItem(at: library.appending(path: "Caches/Google/Chrome"),
                            label: "Cache Chrome", selected: true, to: &plan)
            addPersonalItem(at: library.appending(path: "Application Support/Google/Chrome"),
                            label: "Hồ sơ Chrome", selected: false, to: &plan)
        case "com.microsoft.vscode":
            let code = library.appending(path: "Application Support/Code")
            addPersonalItem(at: code, label: "Dữ liệu VS Code", selected: false, to: &plan)
            for name in ["Cache", "CachedData", "CachedExtensionVSIXs", "Code Cache", "GPUCache"] {
                addPersonalItem(at: code.appending(path: name), label: "Cache VS Code · \(name)",
                                selected: true, to: &plan)
            }
        default:
            break
        }
    }

    private func sandboxCache(for id: String) -> URL {
        library.appending(path: "Containers/\(id)/Data/Library/Caches")
    }

    func aiCachePlan() -> CleanupPlan {
        var plan = CleanupPlan(mode: .aiCaches, app: nil, items: [])
        for id in Self.aiCacheIDs {
            addPersonalItem(at: library.appending(path: "Caches/\(id)"), label: "Cache",
                            selected: false, to: &plan)
            addPersonalItem(at: sandboxCache(for: id), label: "Cache trong vùng chứa",
                            selected: false, to: &plan)
        }
        return plan
    }

    private var diagnostics: URL { library.appending(path: "Logs/DiagnosticReports") }

    private func systemCache(for id: String) -> URL {
        library.appending(path: "Caches/\(id)")
    }

    private func isOldDiagnostic(_ url: URL, entry: CleanupEntry) -> Bool {
        let parent = url.deletingLastPathComponent().path
        let cutoff = Date().timeIntervalSince1970 - 7 * 24 * 60 * 60
        return (parent == diagnostics.path || parent == diagnostics.appending(path: "Retired").path)
            && Self.diagnosticExtensions.contains(url.pathExtension.lowercased())
            && entry.isRegularFile
            && Double(entry.modifiedSeconds) < cutoff
    }

    func systemJunkPlan() -> CleanupPlan {
        var plan = CleanupPlan(mode: .systemJunk, app: nil, items: [])
        for id in Self.systemCacheIDs {
            addPersonalItem(at: systemCache(for: id), label: "Cache macOS", selected: false, to: &plan)
        }

        for root in [diagnostics, diagnostics.appending(path: "Retired")] {
            do {
                try withPersonalDirectory(root) { directory in
                    let names = try CleanupFileSystem.names(in: directory).sorted {
                        $0.localizedStandardCompare($1) == .orderedAscending
                    }
                    for name in names where Self.diagnosticExtensions.contains((name as NSString).pathExtension.lowercased()) {
                        let url = root.appending(path: name)
                        do {
                            let info = try inspectPersonalItem(url, at: directory)
                            guard isOldDiagnostic(url, entry: info) else { continue }
                            plan.items.append(CleanupItem(url: url, label: "Báo cáo chẩn đoán",
                                                          entry: info, selectedByDefault: false))
                        } catch {
                            plan.notices.append("Bỏ qua \(url.path). \(error.localizedDescription)")
                        }
                    }
                }
            } catch let error as CleanupError where error.isMissing {
                continue
            } catch {
                plan.notices.append("Không đọc được \(root.path). \(error.localizedDescription)")
            }
        }
        return plan
    }

    func trashAccess() -> CleanupTrashAccess {
        do {
            try withPersonalDirectory(trash, CleanupFileSystem.checkReadableDirectory)
            return .available
        } catch let error as CleanupError where error.isPermissionDenied {
            return .denied
        } catch {
            return .unavailable
        }
    }

    func trashPlan() -> CleanupPlan {
        var plan = CleanupPlan(mode: .trash, app: nil, items: [])
        do {
            try withPersonalDirectory(trash) { directory in
                let root = try CleanupFileSystem.entry(for: directory)
                let names = try CleanupFileSystem.names(in: directory).sorted {
                    $0.localizedStandardCompare($1) == .orderedAscending
                }
                for name in names where name != ".DS_Store" && name != ".localized" {
                    do {
                        let snapshot = try CleanupFileSystem.snapshotTrashItem(
                            at: directory, named: name, owner: owner, device: root.device
                        )
                        let url = trash.appending(path: name)
                        plan.trashSnapshots[url] = snapshot
                        plan.items.append(CleanupItem(url: url, label: "Trong Thùng rác",
                                                      entry: snapshot.entry, selectedByDefault: true))
                    } catch CleanupError.differentOwner {
                        plan.needsFinder = true
                        plan.notices.append("Bỏ qua \(name). \(CleanupError.differentOwner.localizedDescription)")
                    } catch {
                        plan.notices.append("Bỏ qua \(name). \(error.localizedDescription)")
                    }
                }
            }
        } catch let error as CleanupError where error.isMissing {
            return plan
        } catch let error as CleanupError where error.isPermissionDenied {
            plan.trashAccessDenied = true
        } catch {
            plan.notices.append("Không đọc được Thùng rác. \(error.localizedDescription)")
        }
        return plan
    }

    func apply(_ plan: CleanupPlan, selected: Set<URL>, resetPrivacyPermissions: Bool = false) async -> CleanupResult {
        if plan.mode == .uninstall {
            return await uninstall(plan, selected: selected, resetPrivacyPermissions: resetPrivacyPermissions)
        }
        var result = CleanupResult()
        for item in plan.items where selected.contains(item.id) {
            do {
                switch plan.mode {
                case .uninstall:
                    throw CleanupError.protected
                case .aiCaches:
                    guard let id = Self.aiCacheIDs.first(where: { id in
                        [library.appending(path: "Caches/\(id)"),
                         sandboxCache(for: id)].contains(item.url)
                    }) else { throw CleanupError.protected }
                    guard await !appIsRunning(bundleID: id) else { throw CleanupError.running }
                    try movePersonalItemToTrash(item)
                case .systemJunk:
                    if let id = Self.systemCacheIDs.first(where: { systemCache(for: $0).path == item.url.path }) {
                        guard await !appIsRunning(bundleID: id) else { throw CleanupError.running }
                    } else {
                        guard isOldDiagnostic(item.url, entry: item.entry) else { throw CleanupError.protected }
                    }
                    try movePersonalItemToTrash(item)
                case .trash:
                    guard item.url.deletingLastPathComponent().path == trash.path,
                          let snapshot = plan.trashSnapshots[item.id],
                          snapshot.name == item.url.lastPathComponent
                    else { throw CleanupError.protected }
                    try withPersonalDirectory(trash) { directory in
                        try CleanupFileSystem.purge(at: directory, snapshot: snapshot)
                    }
                }
                result.completed += 1
            } catch {
                var message = error.localizedDescription
                if let error = error as? CleanupError, error.isPermissionDenied {
                    if trashAccess() == .denied {
                        message = "MacMate chưa có quyền truy cập Thùng rác."
                        result.permissionHints.insert(.fullDiskAccess)
                    }
                }
                result.failures.append("\(item.url.path). \(message)")
            }
        }
        return result
    }

    private func uninstall(
        _ plan: CleanupPlan, selected: Set<URL>, resetPrivacyPermissions: Bool
    ) async -> CleanupResult {
        var result = CleanupResult()
        guard let app = plan.app, selected.contains(app.id) else { return result }
        let requested = plan.items.filter { selected.contains($0.id) }
        let items = requested.filter { item in
            !requested.contains { item.url.path.hasPrefix($0.url.path + "/") }
        }

        do {
            guard await !appIsRunning(bundleID: app.bundleID, url: app.url) else { throw CleanupError.running }
            let current = try uninstallPlan(for: app)
            let allowed = Set(current.items.map(\.id))
            guard items.first?.id == app.id, items.allSatisfy({ allowed.contains($0.id) }) else {
                throw CleanupError.changed
            }
            // Finder can ask for administrator authorization for root-owned bundles.
            if app.needsFinderForPurge {
                result.finderApp = app.url
            }
            let snapshots: [CleanupTrashSnapshot] = try app.needsFinderForPurge ? [] : items.map { item in
                try withUninstallParent(for: item, app: app) { directory in
                    let snapshot = try CleanupFileSystem.snapshotTrashItem(
                        at: directory, named: item.url.lastPathComponent, owner: owner, device: item.entry.device
                    )
                    guard snapshot.entry == item.entry else { throw CleanupError.changed }
                    return snapshot
                }
            }
            if resetPrivacyPermissions {
                guard plan.canResetPrivacyPermissions, current.canResetPrivacyPermissions else {
                    throw CleanupError.changed
                }
                try resetAppPrivacyPermissions(app)
                result.privacyPermissionsReset = true
            }

            for (item, snapshot) in zip(items, snapshots) {
                do {
                    try withUninstallParent(for: item, app: app) { directory in
                        try CleanupFileSystem.purge(at: directory, snapshot: snapshot)
                    }
                    result.completed += 1
                } catch {
                    result.failures.append("\(item.url.path). \(error.localizedDescription)")
                    if item.id == app.id {
                        result.finderApp = app.url
                        if let error = error as? CleanupError, error.isPermissionDenied {
                            result.permissionHints.insert(.appManagement)
                        }
                        break
                    }
                }
            }
        } catch {
            if case CleanupError.differentOwner = error { result.finderApp = app.url }
            result.failures.append("\(app.name). \(error.localizedDescription)")
        }
        return result
    }

    private func resetAppPrivacyPermissions(_ app: CleanupApp) throws {
        guard let registered = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID),
              registered.resolvingSymlinksInPath() == app.url.resolvingSymlinksInPath(),
              try inspectApp(at: app.url).entry == app.entry else { throw CleanupError.changed }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        process.arguments = ["reset", "All", app.bundleID]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CleanupError.privacyResetFailed }
    }

    private func addPersonalItem(at url: URL, label: String, selected: Bool, to plan: inout CleanupPlan) {
        do {
            let entry = try withPersonalDirectory(url.deletingLastPathComponent()) { directory in
                try inspectPersonalItem(url, at: directory)
            }
            plan.items.append(CleanupItem(url: url, label: label, entry: entry, selectedByDefault: selected))
        } catch let error as CleanupError where error.isMissing {
            return
        } catch {
            plan.notices.append("Bỏ qua \(url.path). \(error.localizedDescription)")
        }
    }

    private func inspectApp(at url: URL) throws -> CleanupApp {
        let root = url.deletingLastPathComponent()
        return try withAppDirectory(root) { directory in
            try inspectApp(named: url.lastPathComponent, in: root, at: directory)
        }
    }

    private func inspectApp(named name: String, in root: URL, at directory: Int32) throws -> CleanupApp {
        let entry = try CleanupFileSystem.entry(at: directory, named: name)
        let parent = try CleanupFileSystem.entry(for: directory)
        guard (name as NSString).pathExtension.lowercased() == "app", entry.isDirectory,
              entry.device == parent.device, !entry.isProtected,
              entry.owner == owner || (root.path == applications.path && entry.owner == 0)
        else { throw CleanupError.protected }

        let id = try CleanupFileSystem.withDirectory(at: directory, named: name, matching: entry) {
            try CleanupFileSystem.bundleIdentifier(at: $0)
        }
        guard let id, !id.lowercased().hasPrefix("com.apple."), id.lowercased() != ownBundleID else {
            throw CleanupError.protected
        }
        return CleanupApp(url: root.appending(path: name, directoryHint: .isDirectory), bundleID: id, entry: entry)
    }

    private func inspectPersonalItem(_ url: URL, at directory: Int32) throws -> CleanupEntry {
        let entry = try CleanupFileSystem.entry(at: directory, named: url.lastPathComponent)
        let parent = try CleanupFileSystem.entry(for: directory)
        guard entry.owner == owner, entry.device == parent.device, !entry.isProtected,
              entry.isDirectory || entry.isRegularFile
        else { throw CleanupError.protected }
        return entry
    }

    private func withUninstallParent<T>(
        for item: CleanupItem, app: CleanupApp, _ body: (Int32) throws -> T
    ) throws -> T {
        let root = item.url.deletingLastPathComponent()
        if item.id == app.id {
            return try withAppDirectory(root, body)
        }
        guard item.url.path.hasPrefix(library.path + "/") else { throw CleanupError.protected }
        return try withPersonalDirectory(root, body)
    }

    private func movePersonalItemToTrash(_ item: CleanupItem) throws {
        guard item.url.path.hasPrefix(library.path + "/") else { throw CleanupError.protected }
        try withPersonalDirectory(item.url.deletingLastPathComponent()) { directory in
            guard try inspectPersonalItem(item.url, at: directory) == item.entry else { throw CleanupError.changed }
            try withTrashForMoving { trashDirectory in
                try CleanupFileSystem.moveToTrash(from: directory, named: item.url.lastPathComponent,
                                                   matching: item.entry, trash: trashDirectory)
            }
        }
    }

    private func withAppDirectory<T>(_ url: URL, _ body: (Int32) throws -> T) throws -> T {
        if url.path == personalApplications.path { return try withPersonalDirectory(url, body) }
        guard owner != 0, url.path == applications.path else { throw CleanupError.protected }
        return try CleanupFileSystem.withDirectory(at: applications) { directory in
            let root = try CleanupFileSystem.entry(for: directory)
            guard root.owner == 0 || root.owner == owner else { throw CleanupError.protected }
            return try body(directory)
        }
    }

    private func withPersonalDirectory<T>(_ url: URL, _ body: (Int32) throws -> T) throws -> T {
        guard owner != 0, url.path.hasPrefix(home.path + "/") else { throw CleanupError.protected }
        let components = url.pathComponents.dropFirst(home.pathComponents.count)[...]
        return try CleanupFileSystem.withDirectory(at: home) { directory in
            let root = try CleanupFileSystem.entry(for: directory)
            guard root.owner == owner, !root.isProtected else { throw CleanupError.protected }
            return try descend(from: directory, through: components, device: root.device, body)
        }
    }

    private func descend<T>(
        from directory: Int32, through components: ArraySlice<String>, device: dev_t,
        _ body: (Int32) throws -> T
    ) throws -> T {
        guard let name = components.first else { return try body(directory) }
        let entry = try CleanupFileSystem.entry(at: directory, named: name)
        guard entry.isDirectory, entry.owner == owner, entry.device == device, !entry.isProtected else {
            throw CleanupError.protected
        }
        return try CleanupFileSystem.withDirectory(at: directory, named: name, matching: entry) { child in
            try descend(from: child, through: components.dropFirst(), device: device, body)
        }
    }

    private func withTrashForMoving<T>(_ body: (Int32) throws -> T) throws -> T {
        try CleanupFileSystem.withDirectory(at: home) { directory in
            let root = try CleanupFileSystem.entry(for: directory)
            guard owner != 0, root.owner == owner, !root.isProtected else { throw CleanupError.protected }
            // A fresh user account might not have a Trash directory yet.
            do {
                _ = try CleanupFileSystem.entry(at: directory, named: ".Trash")
            } catch let error as CleanupError where error.isMissing {
                if mkdirat(directory, ".Trash", 0o700) != 0, errno != EEXIST {
                    throw CleanupError.inaccessible(errno)
                }
            }
            return try descend(from: directory, through: [".Trash"][...], device: root.device, body)
        }
    }

    @MainActor
    private func appIsRunning(bundleID: String, url: URL? = nil) -> Bool {
        let expected = bundleID.lowercased()
        return NSWorkspace.shared.runningApplications.contains { app in
            if let id = app.bundleIdentifier?.lowercased(), id == expected || id.hasPrefix(expected + ".") {
                return true
            }
            guard let path = url?.standardizedFileURL.path,
                  let runningPath = app.bundleURL?.standardizedFileURL.path else { return false }
            return runningPath == path || runningPath.hasPrefix(path + "/")
        }
    }
}
