import SwiftUI
import Combine

@MainActor
final class CleanupModel: ObservableObject {
    @Published private(set) var mode = CleanupMode.uninstall
    @Published private(set) var appList: CleanupAppList?
    @Published private(set) var appID: URL?
    @Published private(set) var appSizes: [URL: CleanupSize] = [:]
    @Published private(set) var dataSizes: [URL: CleanupSize] = [:]
    @Published private(set) var plan: CleanupPlan?
    @Published private(set) var selected: Set<URL> = []
    @Published private(set) var busy = false
    @Published private(set) var confirming = false
    @Published private(set) var result: CleanupResult?
    @Published private(set) var error: String?

    private let service = CleanupService()
    private var appMeasurement: Task<Void, Never>?
    private var dataMeasurement: Task<Void, Never>?

    var currentApp: CleanupApp? { appList?.apps.first { $0.id == appID } }

    func loadAppsIfNeeded() {
        if mode == .uninstall, appList == nil { scan() }
    }

    func size(for item: CleanupItem) -> CleanupSize? {
        item.id == appID ? appSizes[item.id] : dataSizes[item.id]
    }

    var selectionSize: String {
        var total = CleanupSize()
        for item in plan?.items ?? [] where selected.contains(item.id) {
            guard let size = size(for: item) else { return "Đang tính…" }
            total.add(size)
        }
        return total.label
    }

    func changeMode(_ mode: CleanupMode) {
        guard !busy, !confirming, self.mode != mode else { return }
        self.mode = mode
        appMeasurement?.cancel()
        appSizes = [:]
        appList = nil
        appID = nil
        clearPreview()
        loadAppsIfNeeded()
    }

    func scan() {
        guard !busy, !confirming else { return }
        clearPreview()
        busy = true
        let mode = self.mode
        Task {
            switch mode {
            case .uninstall:
                appID = nil
                await refreshApps()
            case .aiCaches:
                show(await service.aiCachePlan())
            case .systemJunk:
                let plan = await service.systemJunkPlan()
                show(plan)
                measureData(plan.items)
            case .trash:
                show(await service.trashPlan())
            }
            busy = false
        }
    }

    func chooseApp(_ id: URL?) {
        guard !busy, !confirming else { return }
        appID = id
        clearPreview()
        guard let app = appList?.apps.first(where: { $0.id == id }) else { return }
        busy = true
        Task {
            do {
                let plan = try await service.uninstallPlan(for: app)
                show(plan)
                measureData(plan.items.filter { $0.id != app.id }, for: app)
            } catch {
                self.error = error.localizedDescription
            }
            busy = false
        }
    }

    func setSelected(_ item: CleanupItem, _ include: Bool) {
        guard !busy, !confirming else { return }
        if include {
            let path = item.url.path
            for other in selected where other.path.hasPrefix(path + "/") || path.hasPrefix(other.path + "/") {
                selected.remove(other)
            }
            selected.insert(item.id)
        } else {
            selected.remove(item.id)
        }
    }

    func selectAll(_ include: Bool) {
        guard !busy, !confirming, let plan, plan.mode != .uninstall else { return }
        selected = include ? Set(plan.items.map(\.id)) : []
    }

    func askForConfirmation() {
        guard plan != nil, !selected.isEmpty, !busy else { return }
        confirming = true
    }

    func cancelConfirmation() { confirming = false }

    func apply(resetPrivacyPermissions: Bool = false) {
        guard confirming, !busy, let plan, !selected.isEmpty else { return }
        let selection = selected
        clearPreview()
        appID = nil
        busy = true
        Task {
            let outcome = await service.apply(plan, selected: selection, resetPrivacyPermissions: resetPrivacyPermissions)
            result = outcome
            if plan.mode == .uninstall { await refreshApps() }
            busy = false
            if outcome.failures.isEmpty, let url = outcome.finderApp {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        }
    }

    private func refreshApps() async {
        appMeasurement?.cancel()
        appSizes = [:]
        let list = await service.installedApps()
        appList = list
        appMeasurement = Task.detached(priority: .utility) { [weak self] in
            for app in list.apps {
                guard !Task.isCancelled else { return }
                let size = CleanupFileSystem.measuredSize(of: app.url, matching: app.entry)
                guard !Task.isCancelled else { return }
                await self?.recordAppSize(size, at: app.id)
            }
        }
    }

    private func measureData(_ items: [CleanupItem], for app: CleanupApp? = nil) {
        dataMeasurement = Task.detached(priority: .utility) { [weak self] in
            // Show the preselected cache sizes before scanning optional app data.
            for item in items.filter(\.selectedByDefault) + items.filter({ !$0.selectedByDefault }) {
                guard !Task.isCancelled else { return }
                let size = CleanupFileSystem.measuredSize(of: item.url, matching: item.entry)
                guard !Task.isCancelled else { return }
                await self?.recordDataSize(size, at: item.id)
            }
            guard !Task.isCancelled, let app, await self?.appSizes[app.id] == nil else { return }
            let size = CleanupFileSystem.measuredSize(of: app.url, matching: app.entry)
            await self?.recordAppSize(size, at: app.id)
        }
    }

    private func recordAppSize(_ size: CleanupSize, at id: URL) {
        guard !Task.isCancelled else { return }
        appSizes[id] = size
    }

    private func recordDataSize(_ size: CleanupSize, at id: URL) {
        guard !Task.isCancelled else { return }
        dataSizes[id] = size
    }

    private func show(_ plan: CleanupPlan) {
        self.plan = plan
        selected = Set(plan.items.filter(\.selectedByDefault).map(\.id))
    }

    private func clearPreview() {
        dataMeasurement?.cancel()
        dataSizes = [:]
        plan = nil
        selected = []
        confirming = false
        result = nil
        error = nil
    }
}

struct CleanupTabView: View {
    @ObservedObject var model: CleanupModel

    var body: some View {
        VStack(spacing: 0) {
            Picker("Chế độ dọn dẹp", selection: Binding(get: { model.mode }, set: model.changeMode)) {
                ForEach(CleanupMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(model.busy || model.confirming)
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 10)

            if model.mode == .uninstall {
                CleanupUninstallView(model: model)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        controls
                        if let result = model.result { CleanupResultCard(result: result, mode: model.mode) }
                        if let plan = model.plan { preview(plan) }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 14)
                }
            }
        }
        .font(.system(size: 12))
        .task { model.loadAppsIfNeeded() }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(model.mode.rawValue, systemImage: model.mode == .trash ? "trash" : model.mode == .aiCaches ? "cpu" : "internaldrive")
                .font(.headline)
            Text(model.mode.description)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button(model.plan == nil ? "Quét" : "Quét lại", systemImage: "magnifyingglass") { model.scan() }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.busy || model.confirming)
                if model.busy {
                    ProgressView().controlSize(.small)
                        .accessibilityLabel("Đang xử lý")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .macMateCard()
    }

    private func preview(_ plan: CleanupPlan) -> some View {
        LazyVStack(alignment: .leading, spacing: 9) {
            ForEach(plan.notices, id: \.self) { notice in
                note(notice)
            }
            if plan.needsFinder { OpenTrashInFinderButton() }

            if plan.trashAccessDenied {
                trashPermission
            } else if plan.items.isEmpty {
                if plan.notices.isEmpty {
                    note("Không có mục nào để dọn.")
                }
            } else {
                reviewControls(plan)
                ForEach(plan.items) { item in
                    previewRow(item)
                    if item.id != plan.items.last?.id { Divider().opacity(0.35) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .macMateCard()
    }

    private var trashPermission: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Cần quyền đọc Thùng rác", systemImage: "lock.shield")
                .fontWeight(.semibold)
            note("Trong Truy cập toàn bộ ổ đĩa (Full Disk Access), bật MacMate hoặc thêm ứng dụng bằng nút +. Sau đó mở lại MacMate và quét lại.")
            Button("Mở cài đặt quyền", systemImage: "lock.open", action: CleanupPermissionSettings.openFullDiskAccess)
            .buttonStyle(.borderedProminent)
        }
    }

    private func reviewControls(_ plan: CleanupPlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Đã chọn \(model.selected.count)/\(plan.items.count) mục")
                        .fontWeight(.semibold)
                    if plan.mode == .systemJunk, !model.selected.isEmpty {
                        Text(model.selectionSize).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .monospacedDigit()
                Spacer()
                if !model.confirming {
                    let allSelected = model.selected.count == plan.items.count
                    Button(allSelected ? "Bỏ chọn hết" : "Chọn tất cả") { model.selectAll(!allSelected) }
                        .buttonStyle(.borderless)
                }
            }

            if model.confirming {
                MateNotice(message: plan.mode == .trash
                           ? "Xóa vĩnh viễn các mục đã chọn? Bạn không thể hoàn tác."
                           : "Chuyển các mục đã chọn vào Thùng rác?",
                           icon: "exclamationmark.triangle.fill", tint: .orange)
                HStack {
                    Button("Hủy") { model.cancelConfirmation() }
                        .keyboardShortcut(.cancelAction)
                    Button(plan.mode == .trash ? "Xác nhận xóa vĩnh viễn" : "Xác nhận chuyển") { model.apply() }
                        .buttonStyle(.borderedProminent)
                        .tint(plan.mode == .trash ? .red : .accentColor)
                }
            } else {
                Button(plan.mode == .trash ? "Xóa mục đã chọn…" : "Chuyển vào Thùng rác…", systemImage: "trash") {
                    model.askForConfirmation()
                }
                .disabled(model.selected.isEmpty)
            }
        }
    }

    private func previewRow(_ item: CleanupItem) -> some View {
        Toggle(isOn: Binding(
            get: { model.selected.contains(item.id) },
            set: { model.setSelected(item, $0) }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(item.url.lastPathComponent).fontWeight(.medium)
                    if model.mode == .systemJunk {
                        Spacer(minLength: 2)
                        Text(model.size(for: item)?.label ?? "Đang tính…")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .fixedSize()
                    }
                }
                Text(item.label + " · " + item.url.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .toggleStyle(.checkbox)
        .disabled(model.confirming)
    }

    private func note(_ message: String) -> some View {
        Text(message)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct CleanupResultCard: View {
    let result: CleanupResult
    let mode: CleanupMode

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if result.completed == 0, result.finderApp != nil {
                Label("Gỡ ứng dụng trong Finder", systemImage: "folder").fontWeight(.semibold)
            } else {
                Label(mode == .trash || mode == .uninstall
                     ? "Đã xóa \(result.completed) mục"
                     : "Đã chuyển \(result.completed) mục vào Thùng rác",
                      systemImage: result.failures.isEmpty ? "checkmark.circle.fill" : "exclamationmark.circle")
                    .fontWeight(.semibold)
            }
            if result.privacyPermissionsReset {
                Label("Đã đặt lại quyền riêng tư của ứng dụng", systemImage: "checkmark.circle")
                    .font(.caption)
            }
            if let app = result.finderApp {
                Text("Trong Finder, nhấn ⌥⌘⌫ để xóa vĩnh viễn ứng dụng.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Hiện ứng dụng trong Finder") { NSWorkspace.shared.activateFileViewerSelecting([app]) }
            }
            if !result.failures.isEmpty {
                if mode == .trash || mode == .uninstall {
                    Text("Một thư mục gặp lỗi có thể đã được xóa một phần.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(result.failures, id: \.self) { failure in
                    Label(failure, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if result.permissionHints.contains(.appManagement) {
                Button("Mở Quản lý ứng dụng", action: CleanupPermissionSettings.openAppManagement)
            }
            if result.permissionHints.contains(.fullDiskAccess) {
                Button("Mở cài đặt Truy cập toàn bộ ổ đĩa", action: CleanupPermissionSettings.openFullDiskAccess)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .macMateCard()
    }
}

private struct OpenTrashInFinderButton: View {
    var body: some View {
        Button("Mở Thùng rác trong Finder", systemImage: "folder") {
            let trash = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".Trash")
            NSWorkspace.shared.open(trash)
        }
    }
}
