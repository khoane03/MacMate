import Combine
import SwiftUI

struct ConfigurationCards: View {
    @State private var confirmingReset = false

    var body: some View {
        PermissionsCard()

        SettingsCard(
            title: "Cloudinary",
            subtitle: "Kết nối bằng Cloud name và unsigned upload preset.",
            icon: "icloud.and.arrow.up",
            tint: .blue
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
        .controlSize(.small)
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
    @State private var checkID = 0

    var body: some View {
        SettingsCard(
            title: "Quyền macOS",
            subtitle: "Dùng phím tắt toàn cục, chụp và xem trước cửa sổ.",
            icon: "lock.shield",
            tint: .orange
        ) {
            VStack(spacing: 8) {
                permissionRow("Trợ năng", granted: keyInterceptor.hasAccessibility) {
                    keyInterceptor.requestAccessibility()
                }
                permissionRow("Ghi màn hình", granted: screenRecordingGranted) {
                    if screenRecordingGranted != true { _ = CGRequestScreenCaptureAccess() }
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                        NSWorkspace.shared.open(url)
                    }
                }
                HStack {
                    Spacer()
                    Button("Kiểm tra lại") { checkID += 1 }
                }
            }
        } content: {
            EmptyView()
        }
        .task(id: checkID) {
            keyInterceptor.refreshAccessibility()
            let granted = await Task.detached(priority: .utility) { CGPreflightScreenCaptureAccess() }.value
            if !Task.isCancelled { screenRecordingGranted = granted }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            checkID += 1
        }
    }

    private func permissionRow(_ title: String, granted: Bool?, openSettings: @escaping () -> Void) -> some View {
        HStack(spacing: 6) {
            Text(title)
            Spacer()
            if let granted {
                Label(granted ? "Đã cấp" : "Chưa cấp",
                      systemImage: granted ? "checkmark.circle.fill" : "exclamationmark.circle")
                    .foregroundStyle(granted ? Color.green : Color.orange)
            } else {
                Text("Đang kiểm tra").foregroundStyle(.secondary)
            }
            Button(granted == true ? "Cài đặt" : "Cấp quyền", action: openSettings)
                .disabled(granted == nil)
                .accessibilityLabel("\(granted == true ? "Cài đặt" : "Cấp quyền") \(title)")
        }
    }
}
