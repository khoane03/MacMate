import Combine
import SwiftUI

struct ConfigurationCards: View {
    @State private var confirmingReset = false

    var body: some View {
        PermissionsCard()

        SettingsCard(
            title: "Cloudinary",
            subtitle: "Tải ảnh chụp lên Cloudinary và sao chép liên kết.",
            icon: "icloud.and.arrow.up",
            tint: .blue,
            inlineControl: false
        ) {
            CloudinaryControls()
        } content: {
            EmptyView()
        }

        Button {
            confirmingReset = true
        } label: {
            Label("Khôi phục phím tắt mặc định", systemImage: "arrow.counterclockwise")
        }
        .controlSize(.regular)
        .alert("Khôi phục phím tắt mặc định?", isPresented: $confirmingReset) {
            Button("Hủy", role: .cancel) {}
            Button("Khôi phục", role: .destructive) { ShortcutManager.shared.restoreDefaults() }
        } message: {
            Text("Các phím tắt đã tùy chỉnh sẽ được đặt lại.")
        }
    }
}

private struct PermissionsCard: View {
    @ObservedObject private var keyInterceptor = KeyInterceptor.shared
    @State private var screenRecordingGranted: Bool?
    @State private var trashAccess: CleanupTrashAccess?
    private let cleanupService = CleanupService()
    @State private var checkID = 0

    var body: some View {
        SettingsCard(
            title: "Quyền macOS",
            subtitle: "Cấp quyền cho phím tắt, chụp màn hình và quét Thùng rác.",
            icon: "lock.shield",
            tint: .orange,
            inlineControl: false
        ) {
            VStack(spacing: 8) {
                permissionRow("Trợ năng", detail: "Phím tắt, quản lý cửa sổ và thao tác chuột", granted: keyInterceptor.hasAccessibility) {
                    keyInterceptor.requestAccessibility()
                }
                permissionRow("Ghi màn hình", granted: screenRecordingGranted) {
                    if screenRecordingGranted != true { _ = CGRequestScreenCaptureAccess() }
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                        NSWorkspace.shared.open(url)
                    }
                }
                permissionRow("Truy cập Thùng rác", granted: trashAccess?.granted,
                              unavailable: trashAccess == .unavailable,
                              openSettings: CleanupPermissionSettings.openFullDiskAccess)
                HStack {
                    Label("Quản lý ứng dụng", systemImage: "app.badge")
                    Spacer()
                    Button("Cài đặt", action: CleanupPermissionSettings.openAppManagement)
                        .accessibilityLabel("Cài đặt quyền Quản lý ứng dụng")
                }
                HStack {
                    Spacer()
                    Button("Kiểm tra lại", systemImage: "arrow.clockwise") { checkID += 1 }
                }
            }
        } content: {
            EmptyView()
        }
        .task(id: checkID) {
            keyInterceptor.refreshAccessibility()
            let granted = await Task.detached(priority: .utility) { CGPreflightScreenCaptureAccess() }.value
            if !Task.isCancelled { screenRecordingGranted = granted }
            let access = await cleanupService.trashAccess()
            if !Task.isCancelled { trashAccess = access }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            checkID += 1
        }
    }

    private func permissionRow(
        _ title: String, detail: String? = nil, granted: Bool?, unavailable: Bool = false,
        openSettings: @escaping () -> Void
    ) -> some View {
        let buttonTitle = granted == false ? "Cấp quyền" : "Cài đặt"
        return HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let granted {
                Label(granted ? "Đã cấp" : "Chưa cấp",
                      systemImage: granted ? "checkmark.circle.fill" : "exclamationmark.circle")
                    .foregroundStyle(granted ? Color.green : Color.orange)
            } else {
                Text(unavailable ? "Chưa xác định" : "Đang kiểm tra").foregroundStyle(.secondary)
            }
            Button(buttonTitle, action: openSettings)
                .disabled(granted == nil && !unavailable)
                .accessibilityLabel("\(buttonTitle) \(title)")
        }
    }
}

enum CleanupPermissionSettings {
    static func openFullDiskAccess() {
        openPrivacyPane("Privacy_AllFiles")
    }

    static func openAppManagement() {
        openPrivacyPane("Privacy_AppBundles")
    }

    private static func openPrivacyPane(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}
