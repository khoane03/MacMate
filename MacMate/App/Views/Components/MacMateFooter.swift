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
                    icon("Kiểm tra cập nhật", systemImage: "arrow.clockwise")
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
            .buttonStyle(.plain)

            switch status {
            case .idle:
                EmptyView()
            case .checking:
                Text("Đang kiểm tra GitHub Releases…").foregroundStyle(.secondary)
            case .current:
                Text("Bạn đang dùng bản mới nhất.").foregroundStyle(.secondary)
            case .available(let release):
                Link("Có bản \(release.tag) trên GitHub ↗", destination: release.url)
            case .failed:
                Text("Không kiểm tra được bản cập nhật. Hãy thử lại.").foregroundStyle(.secondary)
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
