import Combine
import SwiftUI

extension Color {
    // Fixed contrast for white labels, including when the system accent is light.
    static let mateSelection = Color(red: 0.20, green: 0.33, blue: 0.80)
}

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
    @Published var selectedTab: MainTab = .window {
        willSet {
            if selectedTab != .configuration { previousTab = selectedTab }
        }
    }
    private(set) var previousTab: MainTab = .window
    @Published var size = MainView.menuSize
}

@MainActor
public struct MainView: View {
    static let menuSize = CGSize(width: 462, height: 620)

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
                navigation.selectedTab = selectedTab == .configuration ? navigation.previousTab : .configuration
            }

            // Segmented Navigation Tabs
            tabBar
                .padding(.horizontal, 14)
                .padding(.bottom, 8)

            Divider()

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

            Divider()

            MacMateFooter()
        }
        .frame(width: navigation.size.width, height: navigation.size.height)
        .background {
            Color(nsColor: .windowBackgroundColor)
                .overlay(LinearGradient(colors: [.accentColor.opacity(0.085), .clear],
                                        startPoint: .topLeading, endPoint: .center))
        }
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(MainTab.allCases.filter { $0 != .configuration }) { tab in
                Button {
                    navigation.selectedTab = tab
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 16, weight: selectedTab == tab ? .semibold : .regular))
                            .frame(height: 19)
                        Text(tab.title)
                            .font(.system(size: 11, weight: selectedTab == tab ? .bold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .frame(minWidth: 0, maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selectedTab == tab ? Color.mateSelection : Color.clear)
                    )
                    .foregroundStyle(selectedTab == tab ? Color.white : Color.primary.opacity(0.74))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(selectedTab == tab ? Color.primary.opacity(0.08) : Color.clear, lineWidth: 1)
                    )
                    .shadow(color: selectedTab == tab ? Color.black.opacity(0.04) : Color.clear, radius: 2, y: 1)
                }
                .buttonStyle(MateHoverStyle())
                .help(tab.title)
                .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
    }
}
