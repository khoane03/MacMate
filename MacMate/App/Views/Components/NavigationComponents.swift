import SwiftUI

struct MacMateHeader: View {
    @ObservedObject var metrics: SystemMetrics
    let showingConfiguration: Bool
    let toggleConfiguration: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.14))
                    .frame(width: 32, height: 32)
                Image("MenuBarIcon")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 18, height: 18)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("MacMate")
                        .font(.system(size: 14.5, weight: .bold, design: .rounded))
                    HStack(spacing: 3) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 6, height: 6)
                        Text("Đang chạy")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.green.opacity(0.12)))
                }
                HStack(spacing: 7) {
                    Text("CPU \(formatted(metrics.snapshot.cpu, unit: "%"))")
                        .help("Mức sử dụng CPU toàn máy")
                    Text("RAM \(formatted(metrics.snapshot.memory, unit: "%"))")
                        .help("Memory Used / Physical Memory trong Activity Monitor")
                    Label(formatted(metrics.snapshot.temperature, unit: " °C"), systemImage: "thermometer.medium")
                        .help(metrics.snapshot.temperature == nil ? "Không đọc được cảm biến nhiệt độ CPU" : "Nhiệt độ CPU")
                }
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
            }

            Spacer()

            Button(action: toggleConfiguration) {
                Image(systemName: MainTab.configuration.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(showingConfiguration ? Color.accentColor : .secondary)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(showingConfiguration ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.06)))
            }
            .buttonStyle(.plain)
            .help(MainTab.configuration.title)
            .accessibilityLabel(MainTab.configuration.title)
            .accessibilityAddTraits(showingConfiguration ? .isSelected : [])

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.primary.opacity(0.06)))
            }
            .buttonStyle(.plain)
            .help("Thoát MacMate")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func formatted(_ value: Int?, unit: String) -> String {
        (value.map(String.init) ?? "—") + unit
    }
}

struct MacMateCardStyle: ViewModifier {
    var padding: CGFloat = 12
    var tint: Color? = nil

    func body(content: Content) -> some View {
        let strokeColor = tint.map { $0.opacity(0.35) } ?? Color.primary.opacity(0.08)
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(strokeColor, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.04), radius: 4, x: 0, y: 2)
    }
}

extension View {
    func macMateCard(padding: CGFloat = 12, tint: Color? = nil) -> some View {
        modifier(MacMateCardStyle(padding: padding, tint: tint))
    }
}
