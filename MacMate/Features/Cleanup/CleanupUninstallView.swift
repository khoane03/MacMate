import SwiftUI

struct CleanupUninstallView: View {
    @ObservedObject var model: CleanupModel
    @State private var query = ""
    @State private var resetPrivacyPermissions = false

    private var visibleApps: [CleanupApp] {
        let apps = model.appList?.apps ?? []
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !search.isEmpty else { return apps }
        return apps.filter { $0.name.localizedStandardContains(search) || $0.bundleID.localizedStandardContains(search) }
    }

    var body: some View {
        Group {
            if let app = model.currentApp {
                detail(app)
            } else {
                appList
            }
        }
        .onChange(of: model.appID) { resetPrivacyPermissions = false }
    }

    private var appList: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Tìm tên hoặc mã ứng dụng", text: $query).textFieldStyle(.plain)
                    if !query.isEmpty {
                        Button("Xóa tìm kiếm", systemImage: "xmark.circle.fill") { query = "" }
                            .labelStyle(.iconOnly).buttonStyle(.plain)
                    }
                }
                .macMateCard(padding: 9)
                Button {
                    model.scan()
                } label: {
                    Image(systemName: "arrow.clockwise").frame(width: 16)
                }
                .help("Quét lại ứng dụng")
                .accessibilityLabel("Quét lại ứng dụng")
                .disabled(model.busy)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 5) {
                    if let result = model.result { CleanupResultCard(result: result, mode: .uninstall) }
                    if model.busy {
                        ProgressView("Đang tìm ứng dụng…")
                            .controlSize(.small)
                            .padding(8)
                    } else if visibleApps.isEmpty {
                        Label(query.isEmpty ? "Không tìm thấy ứng dụng có thể gỡ." : "Không có ứng dụng khớp tìm kiếm.", systemImage: "magnifyingglass")
                            .foregroundStyle(.secondary)
                            .padding(8)
                    }
                    ForEach(model.appList?.notices ?? [], id: \.self) { notice in
                        note(notice).padding(.horizontal, 8)
                    }
                    if !visibleApps.isEmpty {
                        HStack {
                            Text("\(visibleApps.count) ứng dụng")
                            Spacer()
                            Text("Dung lượng").help("Tổng kích thước các tệp trong ứng dụng")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 2)
                    }
                    ForEach(visibleApps) { app in
                        Button { model.chooseApp(app.id) } label: {
                            HStack(spacing: 9) {
                                CleanupAppIcon(url: app.url, size: 30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(app.name).fontWeight(.semibold).lineLimit(1)
                                    Text(shortPath(app.url.deletingLastPathComponent()))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                sizeLabel(model.appSizes[app.id])
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 5)
                            .padding(.horizontal, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(MateHoverStyle())
                        .background(Color(nsColor: .controlBackgroundColor).opacity(0.75), in: RoundedRectangle(cornerRadius: 9))
                        .disabled(model.busy)
                        .help(app.url.path)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }
        }
    }

    private func detail(_ app: CleanupApp) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    model.chooseApp(nil)
                } label: {
                    Label("Ứng dụng", systemImage: "chevron.left")
                }
                .buttonStyle(.borderless)
                .disabled(model.busy || model.confirming)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 6)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 9) {
                        CleanupAppIcon(url: app.url, size: 40)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(app.name).font(.system(size: 15, weight: .semibold))
                                .lineLimit(1)
                            Text(shortPath(app.url))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer(minLength: 4)
                        sizeLabel(model.appSizes[app.id])
                    }
                    .help(app.url.path)
                    .macMateCard()

                    if let error = model.error {
                        MateNotice(message: error, icon: "exclamationmark.circle.fill", tint: .red)
                    } else if let plan = model.plan {
                        if !app.needsFinderForPurge { associatedData(plan, app: app) }
                        if plan.canResetPrivacyPermissions {
                            VStack(alignment: .leading, spacing: 4) {
                                Toggle("Đặt lại quyền riêng tư", isOn: $resetPrivacyPermissions)
                                    .toggleStyle(.checkbox)
                                    .disabled(model.confirming)
                                note("Xóa các quyết định cấp quyền macOS đã lưu cho ứng dụng trong tài khoản này.")
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .macMateCard()
                        }
                    } else if model.busy {
                        ProgressView("Đang tìm dữ liệu đi kèm…").controlSize(.small)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }

            if model.plan != nil { actionBar(for: app) }
        }
    }

    private func associatedData(_ plan: CleanupPlan, app: CleanupApp) -> some View {
        let data = plan.items.filter { $0.id != app.id }
        return VStack(alignment: .leading, spacing: 8) {
            Text("Dữ liệu đi kèm").font(.system(size: 13, weight: .semibold))
            if data.isEmpty {
                note("Không tìm thấy dữ liệu đi kèm có thể xóa.")
            } else {
                ForEach(data) { item in
                    let includedByParent = model.selected.contains { item.url.path.hasPrefix($0.path + "/") }
                    if item.id != data.first?.id { Divider().opacity(0.5) }
                    HStack(alignment: .top, spacing: 8) {
                        Toggle(isOn: Binding(
                            get: { model.selected.contains(item.id) || includedByParent },
                            set: { model.setSelected(item, $0) }
                        )) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.label).fontWeight(.medium)
                                Text(shortPath(item.url))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                    .truncationMode(.middle)
                                if includedByParent {
                                    Text("Đã gồm trong thư mục được chọn")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .toggleStyle(.checkbox)
                        .disabled(model.confirming || includedByParent)
                        .help(item.url.path)

                        Spacer(minLength: 4)
                        sizeLabel(model.size(for: item))
                    }
                }
            }
            ForEach(plan.notices, id: \.self) { notice in note(notice) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .macMateCard()
    }

    private func actionBar(for app: CleanupApp) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if app.needsFinderForPurge {
                note("Ứng dụng thuộc sở hữu quản trị viên. Dùng ⌥⌘⌫ trong Finder để xóa vĩnh viễn.")
            }
            if model.confirming {
                MateNotice(message: app.needsFinderForPurge
                     ? (resetPrivacyPermissions ? "Đặt lại quyền riêng tư rồi hiện ứng dụng trong Finder?" : "Hiện ứng dụng trong Finder?")
                     : (resetPrivacyPermissions
                        ? "Đặt lại quyền riêng tư và xóa vĩnh viễn các mục đã chọn?"
                        : "Xóa vĩnh viễn các mục đã chọn?"), icon: "exclamationmark.triangle.fill", tint: .orange)
            }
            HStack(spacing: 8) {
                if !app.needsFinderForPurge {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Đã chọn · \(model.selected.count) mục").font(.caption).foregroundStyle(.secondary)
                        Text(model.selectionSize).fontWeight(.semibold).monospacedDigit()
                            .help("Tổng kích thước các tệp đã chọn")
                    }
                    .accessibilityElement(children: .combine)
                }
                Spacer()
                if model.confirming {
                    Button("Hủy") { model.cancelConfirmation() }
                        .keyboardShortcut(.cancelAction)
                    Button(app.needsFinderForPurge ? "Mở Finder" : "Xác nhận xóa") {
                        model.apply(resetPrivacyPermissions: resetPrivacyPermissions)
                    }
                        .buttonStyle(.borderedProminent)
                        .tint(app.needsFinderForPurge ? .accentColor : .red)
                } else {
                    Button(app.needsFinderForPurge ? "Gỡ trong Finder…" : "Xóa vĩnh viễn…", systemImage: app.needsFinderForPurge ? "folder" : "trash") { model.askForConfirmation() }
                        .tint(app.needsFinderForPurge ? .accentColor : .red)
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.bar)
        .overlay(alignment: .top) { Divider().opacity(0.5) }
    }

    private func sizeLabel(_ size: CleanupSize?) -> some View {
        Text(size?.label ?? "Đang tính…")
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .fixedSize()
    }

    private func shortPath(_ url: URL) -> String {
        (url.path as NSString).abbreviatingWithTildeInPath
    }

    private func note(_ message: String) -> some View {
        Text(message)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct CleanupAppIcon: View {
    let url: URL
    let size: CGFloat
    @State private var icon: NSImage?

    var body: some View {
        Group {
            if let icon {
                Image(nsImage: icon).resizable().scaledToFit()
            } else {
                Image(systemName: "app.dashed").foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        .task(id: url) { icon = NSWorkspace.shared.icon(forFile: url.path) }
    }
}
