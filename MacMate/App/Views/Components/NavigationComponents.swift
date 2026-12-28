import SwiftUI

struct MacMateHeader: View {
    @ObservedObject var metrics: SystemMetrics
    @ObservedObject private var input = VietnameseInput.shared
    let showingConfiguration: Bool
    let toggleConfiguration: () -> Void

    var body: some View {
        let indicator = input.indicator
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 11)
                    .fill(LinearGradient(colors: [.blue, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 40, height: 40)
                Image("MenuBarIcon")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("MacMate")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Text(indicator.label)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.primary.opacity(0.07), in: Capsule())
                        .help(indicator.help)
                        .accessibilityLabel(indicator.help)
                }
                HStack(spacing: 7) {
                    Label("CPU \(formatted(metrics.snapshot.cpu, unit: "%"))", systemImage: "cpu")
                        .help("Mức sử dụng CPU toàn máy")
                    Label("RAM \(formatted(metrics.snapshot.memory, unit: "%"))", systemImage: "memorychip")
                        .help("Memory Used / Physical Memory trong Activity Monitor")
                    Label(formatted(metrics.snapshot.temperature, unit: " °C"), systemImage: "thermometer.medium")
                        .help(metrics.snapshot.temperature == nil ? "Không đọc được cảm biến nhiệt độ CPU" : "Nhiệt độ CPU")
                }
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            }

            Spacer()

            Button(action: toggleConfiguration) {
                Image(systemName: showingConfiguration ? "arrow.uturn.backward" : MainTab.configuration.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(showingConfiguration ? Color.accentColor : .secondary)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(showingConfiguration ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.06)))
            }
            .buttonStyle(MateHoverStyle())
            .help(showingConfiguration ? "Quay lại" : MainTab.configuration.title)
            .accessibilityLabel(showingConfiguration ? "Quay lại" : MainTab.configuration.title)
            .accessibilityAddTraits(showingConfiguration ? .isSelected : [])

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.primary.opacity(0.06)))
            }
            .buttonStyle(MateHoverStyle())
            .help("Thoát MacMate")
            .accessibilityLabel("Thoát MacMate")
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
        let strokeColor = tint.map { $0.opacity(0.35) } ?? Color.primary.opacity(0.10)
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.90))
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

struct MateHoverStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(MateHoverFeedback(pressed: configuration.isPressed))
    }
}

private struct MateHoverFeedback: ViewModifier {
    let pressed: Bool
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .background(Color.primary.opacity(hovered && enabled ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 8))
            .opacity(enabled ? (pressed ? 0.6 : 1) : 0.45)
            .onHover { hovered = $0 }
    }
}

struct MateNotice: View {
    let message: String
    var icon = "info.circle.fill"
    var tint = Color.accentColor

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: icon).foregroundStyle(tint)
            Text(message).fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 12, weight: .medium))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 9))
        .accessibilityElement(children: .combine)
    }
}

struct MateHUDBackground: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow)
            .overlay(Color(nsColor: .windowBackgroundColor).opacity(0.68))
            .overlay(LinearGradient(colors: [.accentColor.opacity(0.09), .clear],
                                    startPoint: .topLeading, endPoint: .center))
            .clipShape(shape)
            .overlay(shape.strokeBorder(.primary.opacity(0.14)))
    }
}
