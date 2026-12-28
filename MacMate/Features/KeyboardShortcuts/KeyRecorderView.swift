import AppKit
import SwiftUI

public struct KeyRecorderView: View {
    @MainActor fileprivate static weak var captureView: NSView?

    @MainActor static var isCapturingShortcut: Bool {
        guard let captureView, let window = captureView.window else { return false }
        return NSApp.isActive && window.isKeyWindow && window.firstResponder === captureView
    }

    let binding: ShortcutBinding
    let onRecord: (ShortcutBinding) -> Bool
    @State private var isRecording = false
    @State private var message: String?

    public init(binding: ShortcutBinding, onRecord: @escaping (ShortcutBinding) -> Bool) {
        self.binding = binding
        self.onRecord = onRecord
    }

    public var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            if isRecording {
                ShortcutCaptureField { captured in
                    if onRecord(captured) {
                        message = nil
                        isRecording = false
                    } else {
                        message = "Tổ hợp này đã được dùng"
                    }
                } onMissingModifier: {
                    message = "Giữ phím bổ trợ rồi nhấn một phím"
                } onCancel: {
                    message = nil
                    isRecording = false
                }
                .frame(width: 116, height: 24)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.accentColor.opacity(0.5)))
                .accessibilityLabel("Đang ghi phím tắt. Nhấn Escape để hủy.")
            } else {
                Button {
                    message = nil
                    isRecording = true
                } label: {
                    HStack {
                        Image(systemName: "pencil").foregroundStyle(.secondary)
                        Text(ShortcutKeyLabel.text(for: binding))
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .frame(maxWidth: .infinity, minHeight: 27)
                    .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(.primary.opacity(0.12)))
                }
                .buttonStyle(MateHoverStyle())
                .frame(width: 116)
            }
            if let message {
                Label(message, systemImage: "exclamationmark.circle")
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .frame(width: 116, alignment: .trailing)
                    .multilineTextAlignment(.trailing)
            }
        }
        .help("Bấm để ghi tổ hợp phím mới")
    }
}

private struct ShortcutCaptureField: NSViewRepresentable {
    let onRecord: (ShortcutBinding) -> Void
    let onMissingModifier: () -> Void
    let onCancel: () -> Void

    func makeNSView(context: Context) -> CaptureView {
        CaptureView()
    }

    func updateNSView(_ nsView: CaptureView, context: Context) {
        nsView.onRecord = onRecord
        nsView.onMissingModifier = onMissingModifier
        nsView.onCancel = onCancel
    }

    static func dismantleNSView(_ nsView: CaptureView, coordinator: ()) {
        nsView.stopCapture()
    }

    final class CaptureView: NSView {
        var onRecord: ((ShortcutBinding) -> Void)?
        var onMissingModifier: (() -> Void)?
        var onCancel: (() -> Void)?
        private var monitor: Any?

        override var acceptsFirstResponder: Bool { true }

        override func becomeFirstResponder() -> Bool {
            KeyRecorderView.captureView = self
            return true
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopCapture()
            guard window != nil else { return }
            // A menu-bar popover can be visible while another app owns the keyboard.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.monitor != nil, let window = self.window else { return }
                NSApp.activate()
                window.makeKey()
                window.makeFirstResponder(self)
            }
            // Catch Command combinations before AppKit dispatches menu equivalents.
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, KeyRecorderView.captureView === self,
                      KeyRecorderView.isCapturingShortcut else { return event }
                self.record(event)
                return nil
            }
        }

        func stopCapture() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
            if KeyRecorderView.captureView === self {
                KeyRecorderView.captureView = nil
            }
        }

        override func draw(_ dirtyRect: NSRect) {
            let text = "Ấn tổ hợp phím…"
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 10, weight: .medium),
                .foregroundColor: NSColor.labelColor
            ]
            let size = (text as NSString).size(withAttributes: attributes)
            (text as NSString).draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2), withAttributes: attributes)
        }

        private func record(_ event: NSEvent) {
            guard !event.isARepeat else { return }
            let flags = ShortcutRegistryFlags.normalized(event.modifierFlags)
            if event.keyCode == 53 && flags == 0 {
                onCancel?()
                return
            }
            guard flags != 0 else {
                onMissingModifier?()
                return
            }
            onRecord?(ShortcutBinding(
                keyCode: event.keyCode,
                modifierFlags: flags,
                isEnabled: true
            ))
        }
    }
}

private enum ShortcutRegistryFlags {
    static func normalized(_ flags: NSEvent.ModifierFlags) -> UInt64 {
        var value: UInt64 = 0
        if flags.contains(.command) { value |= CGEventFlags.maskCommand.rawValue }
        if flags.contains(.option) { value |= CGEventFlags.maskAlternate.rawValue }
        if flags.contains(.control) { value |= CGEventFlags.maskControl.rawValue }
        if flags.contains(.shift) { value |= CGEventFlags.maskShift.rawValue }
        return value
    }
}
