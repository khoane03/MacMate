import SwiftUI

struct MacMateFooter: View {
    @State private var status = UpdateStatus.idle

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Link(destination: URL(string: "https://github.com/khoane03/MacMate/blob/main/LICENSE")!) {
                    icon("Điều khoản", systemImage: "doc.text")
                }
                .help("Điều khoản")

                Link(destination: URL(string: "https://github.com/khoane03/MacMate")!) {
                    icon("Mã nguồn mở", systemImage: "chevron.left.forwardslash.chevron.right")
                }
                .help("Mã nguồn mở")

                Button {
                    Task { await checkForUpdates() }
                } label: {
                    Label("Kiểm tra cập nhật", systemImage: "arrow.clockwise")
                        .padding(6)
                }
                .help("Kiểm tra cập nhật")
                .disabled(status == .checking)

                Spacer(minLength: 0)
                if !version.isEmpty {
                    Text("v\(version)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .buttonStyle(MateHoverStyle())

            switch status {
            case .idle:
                EmptyView()
            case .checking:
                Label("Đang kiểm tra cập nhật…", systemImage: "clock")
            case .current:
                MateNotice(message: "Bạn đang dùng bản mới nhất.", icon: "checkmark.circle.fill", tint: .green)
            case .available(let release):
                Link("Có bản \(release.tag) trên GitHub ↗", destination: release.url).lineLimit(2)
            case .failed:
                MateNotice(message: "Không kiểm tra được bản cập nhật. Hãy thử lại.", icon: "exclamationmark.triangle.fill", tint: .orange)
            }
        }
        .font(.system(size: 11))
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private func icon(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .labelStyle(.iconOnly)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(width: 28, height: 24)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
    }

    @MainActor
    private func checkForUpdates() async {
        guard status != .checking else { return }
        status = .checking
        do {
            let release = try await GitHubRelease.latest()
            status = try release.isNewer(than: version) ? .available(release) : .current
        } catch {
            status = .failed
        }
    }

    private enum UpdateStatus: Equatable {
        case idle, checking, current, available(GitHubRelease), failed
    }
}
