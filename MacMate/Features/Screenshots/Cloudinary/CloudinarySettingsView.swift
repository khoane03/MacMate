import SwiftUI

struct CloudinaryControls: View {
    @ObservedObject private var settings = CloudinarySettings.shared
    @State private var cloudName = ""
    @State private var preset = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Cloud name", text: $cloudName)
            SecureField("Unsigned upload preset", text: $preset)
            HStack {
                Button("Lưu cấu hình") {
                    if let configuration { settings.save(configuration) }
                }
                .disabled(configuration == nil)

                if settings.configuration != nil {
                    Button("Xóa cấu hình") {
                        settings.removeConfiguration()
                        if settings.configuration == nil { load() }
                    }
                }
            }

            if let saved = settings.configuration {
                Label("Đã lưu cấu hình cho \(saved.cloudName)", systemImage: "checkmark.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("Với preset công khai, ai có liên kết đều xem được ảnh.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Link("Hướng dẫn tạo unsigned preset",
                 destination: URL(string: "https://cloudinary.com/documentation/upload_presets")!)
                .font(.caption)

            if let error = settings.errorMessage {
                Text(error).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear(perform: load)
    }

    private var configuration: CloudinaryConfiguration? {
        CloudinaryConfiguration(cloudName: cloudName, uploadPreset: preset)
    }

    private func load() {
        cloudName = settings.configuration?.cloudName ?? ""
        preset = settings.configuration?.uploadPreset ?? ""
    }
}

struct CloudinarySetupView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Cloudinary").font(.headline)
            CloudinaryControls()
            HStack {
                Spacer()
                Button("Xong") { dismiss() }
            }
        }
        .padding(20)
        .frame(width: 380)
    }
}
