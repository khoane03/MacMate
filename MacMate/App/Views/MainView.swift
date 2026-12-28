import Combine
import SwiftUI

public enum MainTab: String, CaseIterable, Identifiable {
    case window = "Cửa sổ"
    case clipboard = "Clipboard"
    case mouse = "Chuột"
    case screenshot = "Chụp ảnh"
    case vietnameseInput = "Bộ gõ"
    case cleanup = "Dọn dẹp"
    case configuration = "Cấu hình"

    public var id: String { rawValue }

    public var title: String { rawValue }

    public var icon: String {
        switch self {
        case .window: return "macwindow.on.rectangle"
        case .clipboard: return "doc.on.clipboard.fill"
        case .mouse: return "computermouse.fill"
        case .screenshot: return "camera.viewfinder"
        case .vietnameseInput: return "keyboard"
        case .cleanup: return "trash"
        case .configuration: return "gearshape"
        }
    }
}

@MainActor
final class MainMenuNavigation: ObservableObject {
    @Published var selectedTab: MainTab = .window
}

@MainActor
public struct MainView: View {
    static let menuSize = CGSize(width: 390, height: 570)

    private let snapManager = WindowSnapManager.shared
    private let windowManager = WindowManager.shared
    private let clipboardManager = ClipboardManager.shared

    @StateObject private var cleanup = CleanupModel()
    @ObservedObject private var navigation: MainMenuNavigation
    private let metrics: SystemMetrics
    private var selectedTab: MainTab { navigation.selectedTab }

    public init() {
        self.init(navigation: MainMenuNavigation(), metrics: SystemMetrics())
    }

    init(navigation: MainMenuNavigation, metrics: SystemMetrics) {
        self.navigation = navigation
        self.metrics = metrics
    }

    public var body: some View {
        VStack(spacing: 0) {
            // App Header
            MacMateHeader(metrics: metrics, showingConfiguration: selectedTab == .configuration) {
                navigation.selectedTab = selectedTab == .configuration ? .window : .configuration
            }

            // Segmented Navigation Tabs
            tabBar
                .padding(.horizontal, 14)
                .padding(.bottom, 8)

            Divider().opacity(0.15)

            // Content Area by Tab
            ShortcutsTabView(
                selectedTab: selectedTab,
                snapManager: snapManager,
                windowManager: windowManager,
                clipboardManager: clipboardManager,
                cleanup: cleanup,
                openConfiguration: { navigation.selectedTab = .configuration }
            )
            .id(selectedTab)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().opacity(0.15)

            MacMateFooter()
        }
        .frame(width: Self.menuSize.width, height: Self.menuSize.height)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(MainTab.allCases.filter { $0 != .configuration }) { tab in
                Button {
                    navigation.selectedTab = tab
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 13, weight: selectedTab == tab ? .semibold : .regular))
                            .frame(height: 15)
                        Text(tab.title)
                            .font(.system(size: 11.5, weight: selectedTab == tab ? .bold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .frame(minWidth: 0, maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selectedTab == tab ? Color(nsColor: .controlBackgroundColor) : Color.clear)
                    )
                    .foregroundStyle(selectedTab == tab ? Color.accentColor : Color.secondary)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(selectedTab == tab ? Color.primary.opacity(0.08) : Color.clear, lineWidth: 1)
                    )
                    .shadow(color: selectedTab == tab ? Color.black.opacity(0.04) : Color.clear, radius: 2, y: 1)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
    }
}
