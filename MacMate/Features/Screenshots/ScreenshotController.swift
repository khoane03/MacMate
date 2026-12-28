import AppKit
import SwiftUI

private final class ScreenshotEditorPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    var isUploading = false {
        didSet { standardWindowButton(.closeButton)?.isEnabled = !isUploading }
    }
}

@MainActor
final class ScreenshotController: NSObject, NSWindowDelegate {
    static let shared = ScreenshotController()
    private static let editorLimit = 4

    private var selectionPanel: ScreenshotSelectionPanel?
    private var editorWindows: [NSWindow] = []
    private var isCapturing = false

    func begin(selectRegion: Bool, at pointer: CGPoint = NSEvent.mouseLocation) {
        guard selectionPanel == nil, !isCapturing else { return }
        guard editorWindows.count < Self.editorLimit else {
            MacMateMain.delegate.closePopover()
            presentError(ScreenshotError.editorLimitReached(Self.editorLimit))
            return
        }

        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) }) ?? NSScreen.main,
              let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            presentError(ScreenshotError.displayUnavailable)
            return
        }

        MacMateMain.delegate.closePopover()
        let displayID = screenNumber.uint32Value
        if selectRegion {
            let panel = ScreenshotSelectionPanel(screen: screen) { [weak self] region in
                guard let self, let panel = self.selectionPanel else { return }
                let windowID = CGWindowID(exactly: panel.windowNumber)
                self.cancelSelection()
                if let region {
                    self.capture(on: screen, displayID: displayID, region: region, excluding: windowID)
                }
            }
            selectionPanel = panel
            panel.makeKeyAndOrderFront(nil)
            panel.orderFrontRegardless()
        } else {
            capture(on: screen, displayID: displayID, region: nil, excluding: nil)
        }
    }

    @discardableResult
    func cancelSelection() -> Bool {
        guard let selectionPanel else { return false }
        selectionPanel.orderOut(nil)
        self.selectionPanel = nil
        return true
    }

    func requestPermission() {
        Task {
            let granted = await Task.detached { CGPreflightScreenCaptureAccess() }.value
            if !granted { _ = CGRequestScreenCaptureAccess() }
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    private func capture(on screen: NSScreen, displayID: CGDirectDisplayID, region: CGRect?, excluding windowID: CGWindowID?) {
        isCapturing = true
        let displaySize = screen.frame.size
        Task {
            defer { isCapturing = false }
            do {
                let screenshot = try await ScreenshotCapture.take(
                    displayID: displayID, displaySize: displaySize, region: region, excluding: windowID
                )
                showEditor(screenshot, on: screen)
            } catch {
                presentError(error)
            }
        }
    }

    private func showEditor(_ screenshot: ScreenshotImage, on screen: NSScreen) {
        let available = screen.visibleFrame
        let style: NSWindow.StyleMask = [.titled, .closable, .resizable, .miniaturizable, .nonactivatingPanel]
        let titleBarHeight = NSWindow.frameRect(forContentRect: .zero, styleMask: style).height
        let size = CGSize(width: min(920, available.width), height: min(660, available.height - titleBarHeight))
        let contentRect = CGRect(x: available.midX - size.width / 2,
                                 y: available.midY - (size.height + titleBarHeight) / 2,
                                 width: size.width, height: size.height)
        let window = ScreenshotEditorPanel(
            contentRect: contentRect, styleMask: style, backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.becomesKeyOnlyIfNeeded = false
        window.animationBehavior = .none
        window.title = "Chỉnh sửa ảnh chụp"
        window.contentMinSize = CGSize(width: min(480, size.width), height: min(360, size.height))
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.delegate = self
        let hosting = NSHostingController(rootView: ScreenshotEditorView(
            screenshot: screenshot,
            onUploadStateChanged: { [weak window] in window?.isUploading = $0 },
            closeEditor: { [weak window] in window?.close() }
        ))
        hosting.sizingOptions = []
        window.contentViewController = hosting
        window.setFrame(NSWindow.frameRect(forContentRect: contentRect, styleMask: style), display: false)
        editorWindows.append(window)
        // Present immediately even if macOS delays activation of this menu bar app.
        window.level = .floating
        window.orderFrontRegardless()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        // Yield priority once the user leaves the editor.
        (notification.object as? NSWindow)?.level = .normal
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        editorWindows.removeAll { $0 === window }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        (sender as? ScreenshotEditorPanel)?.isUploading != true
    }

    private func presentError(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = error.localizedDescription
        if case ScreenshotError.permission = error {
            alert.addButton(withTitle: "Mở cài đặt")
            alert.addButton(withTitle: "Đóng")
        } else {
            alert.addButton(withTitle: "Đóng")
        }
        NSApp.activate()
        let response = alert.runModal()
        if case ScreenshotError.permission = error, response == .alertFirstButtonReturn {
            requestPermission()
        }
    }
}
