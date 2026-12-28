import SwiftUI

struct CloudinaryControls: View {
    @ObservedObject private var settings = CloudinarySettings.shared
    @State private var confirmingRemoval = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if settings.configuration != nil {
                HStack {
                    Label("Đã cấu hình", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Spacer()
                    Button("Xóa cấu hình", systemImage: "trash", role: .destructive) {
                        confirmingRemoval = true
                    }
                    .alert("Xóa cấu hình Cloudinary?", isPresented: $confirmingRemoval) {
                        Button("Hủy", role: .cancel) {}
                        Button("Xóa", role: .destructive) { settings.removeConfiguration() }
                    } message: {
                        Text("Bạn cần nhập lại thông tin để tiếp tục tải ảnh lên.")
                    }
                }
            } else {
                CloudinarySetupForm(settings: settings)
            }

            if let error = settings.errorMessage {
                MateNotice(message: error, icon: "exclamationmark.triangle.fill", tint: .red)
            }
        }
    }
}

private struct CloudinarySetupForm: View {
    let settings: CloudinarySettings
    @State private var cloudName = ""
    @State private var preset = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Cloud name", text: $cloudName)
            SecureField("Unsigned upload preset", text: $preset)
            Button("Lưu cấu hình", systemImage: "checkmark") {
                if let configuration { settings.save(configuration) }
            }
            .buttonStyle(.borderedProminent)
            .disabled(configuration == nil)

            Text("Với preset công khai, ai có liên kết đều xem được ảnh.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Link("Hướng dẫn tạo unsigned preset",
                 destination: URL(string: "https://cloudinary.com/documentation/upload_presets")!)
                .font(.caption)
        }
        .textFieldStyle(.roundedBorder)
    }

    private var configuration: CloudinaryConfiguration? {
        CloudinaryConfiguration(cloudName: cloudName, uploadPreset: preset)
    }
}
