import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct VietnameseInputSettings: View {
    let openConfiguration: () -> Void
    @ObservedObject private var input = VietnameseInput.shared
    @ObservedObject private var interceptor = KeyInterceptor.shared
    @State private var invalidApp = false
    @State private var sample = ""

    var body: some View {
        SettingsCard(
            title: "Bộ gõ tiếng Việt",
            subtitle: "Chọn bộ gõ và phím tắt chuyển Việt/Anh",
            icon: "keyboard",
            tint: .indigo
        ) {
            Toggle("Bật tiếng Việt", isOn: Binding(
                get: { input.isVietnamese },
                set: { input.setVietnamese($0) }
            ))
            .disabled(input.excludedAppName != nil)
        } content: {
            Picker("Bộ gõ", selection: Binding(
                get: { input.preferredBackend },
                set: { input.setBackend($0) }
            )) {
                Text(VietnameseBackend.simpleTelex.title).tag(VietnameseBackend.simpleTelex)
                Text(VietnameseBackend.direct.title)
                    .tag(VietnameseBackend.direct)
                    .disabled(!input.isDirectAvailable)
            }
            .disabled(input.excludedAppName != nil)
            if !input.isDirectAvailable {
                Button("Thiết lập bộ gõ Dấu…", systemImage: "keyboard", action: input.openDirectSetup)
            }
            if input.isEVKeyRunning {
                Label("Thoát EVKey để tránh hai bộ gõ cùng xử lý dấu", systemImage: "info.circle")
                    .foregroundStyle(.secondary)
            }
            if let error = input.error {
                MateNotice(message: error, icon: "exclamationmark.triangle.fill", tint: .red)
            }
            if !interceptor.hasAccessibility {
                HStack {
                    Label("Phím tắt cần quyền Trợ năng", systemImage: "exclamationmark.circle")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Cấu hình", systemImage: "gearshape", action: openConfiguration)
                }
            }
            ShortcutBindingRow(action: .toggleVietnameseInput, canRecordWhileDisabled: true)
            TextField("Gõ thử tiếng Việt", text: $sample)
                .textFieldStyle(.roundedBorder).controlSize(.large)

            Divider()
            HStack {
                Text("Ứng dụng loại trừ").fontWeight(.semibold)
                Spacer()
                Button("Thêm ứng dụng…", systemImage: "plus", action: chooseApplication)
            }
            if input.excludedApps.isEmpty {
                Text("Chưa có ứng dụng loại trừ.").foregroundStyle(.secondary)
            }
            ForEach(input.excludedApps.keys.sorted(by: compareApps), id: \.self) { id in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(input.excludedApps[id] ?? id)
                        Text(id == VietnameseInput.mirroringID ? "Bàn phím iOS xử lý tiếng Việt" : id)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        input.includeApp(id)
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Bỏ loại trừ \(input.excludedApps[id] ?? id)")
                }
            }
        }
        .font(.system(size: 12))
        .onAppear {
            interceptor.refreshAccessibility()
            input.updateDirectAvailability()
            input.refresh()
        }
        .alert("Không thể thêm ứng dụng", isPresented: $invalidApp) {
            Button("Đóng", role: .cancel) {}
        } message: {
            Text("Hãy chọn một ứng dụng macOS (.app) hợp lệ.")
        }
    }

    private func chooseApplication() {
        let panel = NSOpenPanel()
        panel.title = "Chọn ứng dụng loại trừ"
        panel.prompt = "Thêm"
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            invalidApp = !input.excludeApp(at: url)
        }
    }

    private func compareApps(_ lhs: String, _ rhs: String) -> Bool {
        let comparison = (input.excludedApps[lhs] ?? lhs).localizedStandardCompare(input.excludedApps[rhs] ?? rhs)
        return comparison == .orderedSame ? lhs < rhs : comparison == .orderedAscending
    }
}
