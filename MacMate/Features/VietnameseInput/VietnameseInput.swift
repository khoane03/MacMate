import AppKit
import Carbon
import Combine

enum VietnameseBackend: String, CaseIterable, Identifiable {
    case simpleTelex, direct

    var id: Self { self }

    var title: String {
        switch self {
        case .simpleTelex: return "Simple Telex (UniKey)"
        case .direct: return "Gõ trực tiếp (Dấu)"
        }
    }

    var modeID: String {
        switch self {
        case .simpleTelex: return "com.apple.inputmethod.VietnameseSimpleTelex"
        case .direct: return "com.codefastlabs.dau.inputmethod.Dau.vi"
        }
    }

    var parentID: String {
        switch self {
        case .simpleTelex: return "com.apple.inputmethod.VietnameseIM"
        case .direct: return "com.codefastlabs.dau.inputmethod.Dau"
        }
    }
}

@MainActor
final class VietnameseInput: ObservableObject {
    static let shared = VietnameseInput()
    static let mirroringID = "com.apple.ScreenContinuity"
    private static let abcID = "com.apple.keylayout.ABC"
    private static let evKeyID = "com.lamquangminh.evkey"
    private static let exclusionsKey = "vietnamese_excluded_apps"
    private static let backendKey = "vietnamese_input_backend"

    @Published private(set) var sourceName = ""
    @Published private(set) var activeBackend: VietnameseBackend?
    @Published private(set) var preferredBackend =
        VietnameseBackend(rawValue: UserDefaults.standard.string(forKey: backendKey) ?? "") ?? .simpleTelex
    @Published private(set) var isDirectAvailable = false
    @Published private(set) var error: String?
    @Published private(set) var excludedApps =
        UserDefaults.standard.dictionary(forKey: exclusionsKey) as? [String: String]
        ?? UserDefaults.standard.dictionary(forKey: "uvie_excluded_apps") as? [String: String]
        ?? [mirroringID: "iPhone Mirroring"]
    @Published private(set) var isEVKeyRunning = false
    @Published private var foregroundAppID: String?

    private var observers: Set<AnyCancellable> = []
    private var suspendedSource: (layoutID: String, backend: VietnameseBackend)?

    private init() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &observers)
        workspace.publisher(for: NSWorkspace.didLaunchApplicationNotification)
            .merge(with: workspace.publisher(for: NSWorkspace.didTerminateApplicationNotification))
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshEVKeyState()
                self?.updateDirectAvailability()
            }
            .store(in: &observers)

        let changed = Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String)
        DistributedNotificationCenter.default().publisher(for: changed)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &observers)
        let listChanged = Notification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String)
        DistributedNotificationCenter.default().publisher(for: listChanged)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateDirectAvailability()
                self?.refresh()
            }
            .store(in: &observers)
        refreshEVKeyState()
        updateDirectAvailability()
        refresh()
    }

    var isVietnamese: Bool { activeBackend != nil }

    var excludedAppName: String? {
        foregroundAppID.flatMap { excludedApps[$0] }
    }

    var indicator: (label: String, help: String) {
        if foregroundAppID == Self.mirroringID, excludedAppName != nil {
            return ("Bàn phím iOS", "iPhone Mirroring dùng bàn phím trên iPhone")
        }
        if let name = excludedAppName {
            return ("Loại trừ", "MacMate tạm dừng bộ gõ tiếng Việt trong \(name)")
        }
        switch activeBackend {
        case .simpleTelex:
            return ("VI · Simple Telex", "Simple Telex của macOS dùng lõi UniKey")
        case .direct:
            return ("VI · Dấu", "Đang gõ trực tiếp bằng Dấu")
        case nil:
            let label = sourceName.isEmpty ? "Nguồn nhập macOS" : sourceName
            return (label, "Nguồn nhập hiện tại: \(label)")
        }
    }

    func refresh() {
        let app = NSWorkspace.shared.frontmostApplication
        if foregroundAppID != app?.bundleIdentifier { foregroundAppID = app?.bundleIdentifier }
        let current = currentSource()
        let currentID = current.flatMap { string(kTISPropertyInputSourceID, in: $0) }

        if let suspendedSource, suspendedSource.layoutID != currentID {
            self.suspendedSource = nil
        }
        if excludedAppName != nil, let backend = backend(of: current), let layoutID = selectRomanLayout() {
            suspendedSource = (layoutID, backend)
        } else if excludedAppName == nil, let suspendedSource {
            self.suspendedSource = nil
            _ = selectVietnamese(suspendedSource.backend)
        }
        updateSelection()
    }

    func setBackend(_ backend: VietnameseBackend) {
        refresh()
        guard preferredBackend != backend, excludedAppName == nil else { return }
        guard !isVietnamese || selectVietnamese(backend) else { return }
        rememberBackend(backend)
        updateSelection()
    }

    func setVietnamese(_ enabled: Bool) {
        refresh()
        guard excludedAppName == nil else { return }
        error = nil
        if enabled, !isVietnamese {
            _ = selectVietnamese(preferredBackend)
        } else if !enabled, isVietnamese {
            _ = selectRomanLayout()
        }
        updateSelection()
    }

    func toggleFromKeyboard(_ event: CGEvent) -> Bool {
        guard let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
              excludedApps[id] == nil, !IsSecureEventInputEnabled() else { return false }
        if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
            // Source selection can call back into the window server.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                refresh()
                setVietnamese(!isVietnamese)
            }
        }
        return true
    }

    func excludeApp(at url: URL) -> Bool {
        guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier,
              bundle.object(forInfoDictionaryKey: "CFBundlePackageType") as? String == "APPL" else { return false }
        excludedApps[id] = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent
        saveExclusions()
        return true
    }

    func includeApp(_ id: String) {
        excludedApps.removeValue(forKey: id)
        saveExclusions()
    }

    private func saveExclusions() {
        UserDefaults.standard.set(excludedApps, forKey: Self.exclusionsKey)
        refresh()
    }

    private func refreshEVKeyState() {
        let running = !NSRunningApplication.runningApplications(withBundleIdentifier: Self.evKeyID).isEmpty
        if isEVKeyRunning != running { isEVKeyRunning = running }
    }

    private func updateSelection() {
        let source = currentSource()
        let name = source.flatMap { string(kTISPropertyLocalizedName, in: $0) } ?? ""
        let vietnamese = backend(of: source)
        if sourceName != name { sourceName = name }
        if activeBackend != vietnamese { activeBackend = vietnamese }
        if let vietnamese, vietnamese != preferredBackend { rememberBackend(vietnamese) }
    }

    private func rememberBackend(_ backend: VietnameseBackend) {
        preferredBackend = backend
        UserDefaults.standard.set(backend.rawValue, forKey: Self.backendKey)
    }

    private func backend(of source: TISInputSource?) -> VietnameseBackend? {
        guard let source, let modeID = string(kTISPropertyInputModeID, in: source) else { return nil }
        return VietnameseBackend.allCases.first { $0.modeID == modeID }
    }

    func updateDirectAvailability() {
        let available = source(with: kTISPropertyInputModeID, value: VietnameseBackend.direct.modeID) != nil
        if isDirectAvailable != available { isDirectAvailable = available }
    }

    func openDirectSetup() {
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.codefastlabs.dau") {
            NSWorkspace.shared.open(app)
        } else if let releases = URL(string: "https://github.com/codefastlabs/dau/releases") {
            NSWorkspace.shared.open(releases)
        }
    }

    private func selectVietnamese(_ backend: VietnameseBackend) -> Bool {
        // The mode may appear enabled even while its parent IME is disabled.
        guard let parent = source(with: kTISPropertyInputSourceID, value: backend.parentID), enable(parent),
              let source = source(with: kTISPropertyInputModeID, value: backend.modeID), select(source) else {
            error = "Không chuyển được sang \(backend.title). Hãy kiểm tra nguồn nhập trong Cài đặt Bàn phím."
            return false
        }
        error = nil
        return true
    }

    private func selectRomanLayout() -> String? {
        // Preserve the user's most recently selected ASCII keyboard layout.
        let layout = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue()
        for source in [layout, source(with: kTISPropertyInputSourceID, value: Self.abcID)].compactMap({ $0 }) {
            if let id = string(kTISPropertyInputSourceID, in: source), select(source) {
                error = nil
                return id
            }
        }
        error = "Không chuyển được sang bàn phím ABC."
        return nil
    }

    private func select(_ source: TISInputSource) -> Bool {
        enable(source) && TISSelectInputSource(source) == noErr
    }

    private func enable(_ source: TISInputSource) -> Bool {
        flag(kTISPropertyInputSourceIsEnabled, in: source) || TISEnableInputSource(source) == noErr
    }

    private func currentSource() -> TISInputSource? {
        TISCopyCurrentKeyboardInputSource()?.takeRetainedValue()
    }

    private func source(with key: CFString, value: String) -> TISInputSource? {
        let match = [key as String: value] as CFDictionary
        let results = TISCreateInputSourceList(match, true)?.takeRetainedValue() as? [TISInputSource]
        return results?.first
    }

    private func string(_ key: CFString, in source: TISInputSource) -> String? {
        guard let property = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(property).takeUnretainedValue() as String
    }

    private func flag(_ key: CFString, in source: TISInputSource) -> Bool {
        guard let property = TISGetInputSourceProperty(source, key) else { return false }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(property).takeUnretainedValue())
    }
}
