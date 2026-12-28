import SwiftUI
import UniformTypeIdentifiers

struct ScreenshotEditorView: View {
    private enum Tool: String, CaseIterable {
        case preview = "Xem"
        case pen = "Bút"
        case rectangle = "Khung"
        case arrow = "Mũi tên"
        case text = "Chữ"
        case crop = "Cắt"

        var icon: String {
            switch self {
            case .preview: return "eye"
            case .pen: return "pencil.tip"
            case .rectangle: return "rectangle"
            case .arrow: return "arrow.up.right"
            case .text: return "textformat"
            case .crop: return "crop"
            }
        }
    }

    private enum ExportResult {
        case closeEditor
        case uploaded(URL, copied: Bool)
        case failed(String)
    }

    private struct UploadState {
        let id: UUID
        let control = CloudinaryUploadControl()
        var progress: Double?
    }

    let screenshot: ScreenshotImage
    let onUploadStateChanged: (Bool) -> Void
    let closeEditor: () -> Void
    @State private var edits: ScreenshotEdits
    @State private var undoHistory: [ScreenshotEdits] = []
    @State private var redoHistory: [ScreenshotEdits] = []
    @State private var tool: Tool = .preview
    @State private var ink: ScreenshotInk = .red
    @State private var caption = ""
    @State private var stroke: [CGPoint] = []
    @State private var pending: ScreenshotMark?
    @State private var pendingCrop: CGRect?
    @State private var exporting = false
    @State private var exportResult: ExportResult?
    @State private var exportTask: Task<Void, Never>?
    @State private var uploadState: UploadState?
    @State private var confirmingDiscard = false
    @FocusState private var captionFocused: Bool

    init(
        screenshot: ScreenshotImage, onUploadStateChanged: @escaping (Bool) -> Void = { _ in },
        closeEditor: @escaping () -> Void
    ) {
        self.screenshot = screenshot
        self.onUploadStateChanged = onUploadStateChanged
        self.closeEditor = closeEditor
        _edits = State(initialValue: ScreenshotEdits(crop: screenshot.bounds))
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
                .disabled(exporting)
            toolOptions
                .disabled(exporting)
            Divider()
            preview
                .allowsHitTesting(!exporting)
            Divider()
            footer
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .alert("Xóa ảnh đang mở?", isPresented: $confirmingDiscard) {
            Button("Giữ ảnh", role: .cancel) {}
            Button("Xóa ảnh", role: .destructive, action: closeEditor)
        }
        .onDisappear {
            if uploadState != nil { cancelUpload() }
        }
    }

    private var preview: some View {
        GeometryReader { geometry in
            let scale = min(max(1, geometry.size.width - 24) / edits.crop.width,
                            max(1, geometry.size.height - 24) / edits.crop.height)
            canvas(scale: scale)
                .frame(width: edits.crop.width * scale, height: edits.crop.height * scale)
                .overlay {
                    Rectangle().strokeBorder(.primary.opacity(0.15))
                        .allowsHitTesting(false)
                }
                .shadow(color: .black.opacity(0.16), radius: 5, y: 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(nsColor: .underPageBackgroundColor))
    }

    private var toolbar: some View {
        ViewThatFits(in: .horizontal) {
            toolbarRow(showTitles: true)
            toolbarRow(showTitles: false)
            ScrollView(.horizontal) { toolbarRow(showTitles: false).fixedSize() }.frame(height: 42)
        }
        .buttonStyle(MateHoverStyle())
        .padding(10)
        .background(.bar)
        .onChange(of: tool) {
            resetGesture()
            captionFocused = tool == .text
        }
    }

    private func toolbarRow(showTitles: Bool) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                ForEach(Tool.allCases, id: \.self) { item in
                    Button { tool = item } label: {
                        HStack(spacing: 4) {
                            Image(systemName: item.icon)
                            if showTitles {
                                Text(item.rawValue)
                                    .lineLimit(1)
                            }
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 7)
                        .frame(minWidth: 28, minHeight: 30)
                        .background {
                            if tool == item {
                                RoundedRectangle(cornerRadius: 8).fill(Color.mateSelection)
                            }
                        }
                        .foregroundStyle(tool == item ? Color.white : .primary)
                        .contentShape(Rectangle())
                    }
                    .help(item.rawValue)
                    .accessibilityLabel(item.rawValue)
                    .accessibilityAddTraits(tool == item ? .isSelected : [])
                }
            }
            .fixedSize(horizontal: true, vertical: false)

            Divider().frame(height: 22)
            colorSwatches
                .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                Button { undo() } label: {
                    Label("Hoàn tác", systemImage: "arrow.uturn.backward")
                }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(undoHistory.isEmpty)
                .help("Hoàn tác")
                Button { redo() } label: {
                    Label("Làm lại", systemImage: "arrow.uturn.forward")
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(redoHistory.isEmpty)
                .help("Làm lại")
            }
            .labelStyle(.iconOnly)
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    @ViewBuilder
    private var toolOptions: some View {
        if tool == .text {
            TextField("Nhập chữ rồi bấm lên ảnh", text: $caption)
                .focused($captionFocused)
                .frame(maxWidth: 320)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding([.horizontal, .bottom], 10)
        } else if tool == .crop {
            Text("Kéo để cắt ảnh")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding([.horizontal, .bottom], 10)
        }
    }

    private var colorSwatches: some View {
        HStack(spacing: 2) {
            ForEach(ScreenshotInk.allCases, id: \.self) { item in
                Button {
                    ink = item
                    if tool == .preview || tool == .crop { tool = .pen }
                } label: {
                    Circle()
                        .fill(Color(cgColor: item.cgColor))
                        .overlay { Circle().strokeBorder(.primary.opacity(0.35)) }
                        .frame(width: 17, height: 17)
                        .padding(3)
                        .overlay {
                            if ink == item { Circle().strokeBorder(Color.accentColor, lineWidth: 2) }
                        }
                        .frame(width: 25, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Màu \(item.rawValue)")
                .accessibilityAddTraits(ink == item ? .isSelected : [])
                .help("Màu \(item.rawValue)")
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            if exporting || exportResult != nil {
                exportStatus
            }
            ViewThatFits(in: .horizontal) {
                footerRow(compact: false)
                footerRow(compact: true)
                ScrollView(.horizontal) { footerRow(compact: true).fixedSize() }.frame(height: 42)
            }
        }
        .buttonStyle(.bordered)
        .padding(10)
        .background(.bar)
    }

    private func footerRow(compact: Bool) -> some View {
        HStack(spacing: 8) {
            Button(role: .destructive) {
                confirmingDiscard = true
            } label: {
                Image(systemName: "trash").foregroundStyle(.red)
                if !compact { Text("Xóa ảnh").foregroundStyle(.red) }
            }
            .help("Xóa ảnh")
            .accessibilityLabel("Xóa ảnh")
            .disabled(exporting)
            .fixedSize()

            Spacer(minLength: 0)
            if !compact && !exporting && exportResult == nil {
                exportStatus.fixedSize()
                Spacer(minLength: 0)
            }

            Button { copyImage() } label: {
                Image(systemName: "doc.on.doc")
                if !compact { Text("Sao chép ảnh") }
            }
            .accessibilityLabel("Sao chép ảnh")
            .help("Sao chép ảnh đã chỉnh sửa vào clipboard")
            .disabled(exporting)
            .fixedSize()
            if let uploadState {
                if uploadState.progress == 1 {
                    Text(compact ? "Chờ phản hồi" : "Đang chờ Cloudinary")
                        .foregroundStyle(.secondary)
                        .fixedSize()
                } else {
                    Button("Hủy tải", systemImage: "xmark") { cancelUpload() }
                        .fixedSize()
                }
            } else {
                Button { uploadToCloudinary() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "icloud.and.arrow.up")
                        if !compact { Text("Tải lên Cloudinary") }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Tải ảnh lên Cloudinary")
                .help("Tải ảnh lên Cloudinary và sao chép liên kết trực tiếp")
                .disabled(exporting)
                .fixedSize()
            }
            Button("Lưu thành…", systemImage: "folder") { chooseDestination() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(exporting)
                .fixedSize()
            Button {
                let url = ScreenshotSettings.shared.folder.appendingPathComponent(makeFilename())
                save(to: url, replaceExisting: false)
            } label: {
                Label("Lưu PNG", systemImage: "square.and.arrow.down")
                    .fontWeight(.semibold)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut("s", modifiers: .command)
            .disabled(exporting)
            .fixedSize()
        }
    }

    @ViewBuilder
    private var exportStatus: some View {
        if exporting {
            if let progress = uploadState?.progress {
                ProgressView(value: progress)
                    .controlSize(.small)
                    .frame(maxWidth: 84)
                    .accessibilityLabel("Đang tải lên Cloudinary")
            } else {
                ProgressView().controlSize(.small)
            }
        } else {
            switch exportResult {
            case .uploaded(let url, let copied):
                let title = copied ? "Đã sao chép liên kết" : "Mở ảnh"
                HStack(spacing: 6) {
                    Link(destination: url) {
                        Label(title, systemImage: "link")
                    }
                    .help("\(title) · \(url.absoluteString)")
                    Button {
                        if copyLink(url) {
                            exportResult = .uploaded(url, copied: true)
                        }
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .accessibilityLabel("Sao chép liên kết")
                    .help("Sao chép liên kết")
                }
            case .failed(let message):
                MateNotice(message: message, icon: "exclamationmark.triangle.fill", tint: .red).help(message)
            case nil, .closeEditor:
                Text("\(Int(edits.crop.width)) × \(Int(edits.crop.height)) px")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private func canvas(scale: CGFloat) -> some View {
        let crop = edits.crop
        let origin = CGPoint(x: -crop.minX * scale, y: -crop.minY * scale)
        return Color.clear
            .overlay(alignment: .topLeading) {
                Image(decorative: screenshot.preview, scale: 1, orientation: .up)
                    .resizable()
                    .frame(width: screenshot.bounds.width * scale, height: screenshot.bounds.height * scale)
                    .offset(x: origin.x, y: origin.y)
            }
            .overlay {
                Canvas { context, _ in
                    context.withCGContext { drawing in
                        drawing.translateBy(x: origin.x, y: origin.y)
                        drawing.scaleBy(x: scale, y: scale)
                        for mark in edits.marks { mark.draw(in: drawing) }
                        pending?.draw(in: drawing)
                        if !stroke.isEmpty {
                            ScreenshotMark(shape: .stroke(stroke), ink: ink, lineWidth: 3 / scale).draw(in: drawing)
                        }
                        if let pendingCrop {
                            drawing.setStrokeColor(CGColor(gray: 0, alpha: 0.7))
                            drawing.setLineWidth(3 / scale)
                            drawing.stroke(pendingCrop)
                            drawing.setStrokeColor(CGColor(gray: 1, alpha: 1))
                            drawing.setLineWidth(1.5 / scale)
                            drawing.setLineDash(phase: 0, lengths: [5 / scale, 3 / scale])
                            drawing.stroke(pendingCrop)
                        }
                    }
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .accessibilityLabel("Ảnh chụp màn hình")
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { updateGesture($0, scale: scale) }
                    .onEnded { finishGesture($0, scale: scale) },
                including: tool == .preview ? .none : .all
            )
    }

    private func updateGesture(_ gesture: DragGesture.Value, scale: CGFloat) {
        let start = imagePoint(gesture.startLocation, scale: scale)
        let end = imagePoint(gesture.location, scale: scale)
        let width = 3 / scale
        switch tool {
        case .pen:
            if stroke.isEmpty { stroke.append(start) }
            if let last = stroke.last, hypot(last.x - end.x, last.y - end.y) >= 0.8 / scale {
                stroke.append(end)
            }
        case .rectangle:
            pending = ScreenshotMark(shape: .rectangle(region(from: start, to: end)), ink: ink, lineWidth: width)
        case .arrow:
            pending = ScreenshotMark(shape: .arrow(start, end), ink: ink, lineWidth: width)
        case .crop:
            pendingCrop = region(from: start, to: end)
        case .preview, .text:
            break
        }
    }

    private func finishGesture(_ gesture: DragGesture.Value, scale: CGFloat) {
        updateGesture(gesture, scale: scale)
        defer { resetGesture() }

        var next = edits
        switch tool {
        case .preview:
            return
        case .pen:
            next.marks.append(ScreenshotMark(shape: .stroke(stroke), ink: ink, lineWidth: 3 / scale))
        case .rectangle, .arrow:
            guard hypot(gesture.translation.width, gesture.translation.height) >= 2, let pending else { return }
            next.marks.append(pending)
        case .crop:
            guard let pendingCrop, pendingCrop.width * scale >= 3, pendingCrop.height * scale >= 3 else { return }
            let crop = pendingCrop.integral.intersection(edits.crop)
            guard !crop.isEmpty, crop != edits.crop else { return }
            next.crop = crop
        case .text:
            let text = caption.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            let position = imagePoint(gesture.location, scale: scale)
            next.marks.append(ScreenshotMark(shape: .text(text, at: position, size: 18 / scale), ink: ink, lineWidth: 0))
        }
        undoHistory.append(edits)
        if undoHistory.count > 50 { undoHistory.removeFirst() }
        redoHistory.removeAll()
        edits = next
    }

    private func imagePoint(_ location: CGPoint, scale: CGFloat) -> CGPoint {
        CGPoint(
            x: min(max(edits.crop.minX + location.x / scale, edits.crop.minX), edits.crop.maxX),
            y: min(max(edits.crop.minY + location.y / scale, edits.crop.minY), edits.crop.maxY)
        )
    }

    private func region(from start: CGPoint, to end: CGPoint) -> CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(start.x - end.x), height: abs(start.y - end.y))
    }

    private func resetGesture() {
        stroke.removeAll(keepingCapacity: true)
        pending = nil
        pendingCrop = nil
    }

    private func undo() {
        guard let previous = undoHistory.popLast() else { return }
        redoHistory.append(edits)
        edits = previous
        resetGesture()
    }

    private func redo() {
        guard let next = redoHistory.popLast() else { return }
        undoHistory.append(edits)
        edits = next
        resetGesture()
    }

    private func chooseDestination() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.directoryURL = ScreenshotSettings.shared.folder
        panel.nameFieldStringValue = makeFilename()
        panel.canCreateDirectories = true

        let completion: (NSApplication.ModalResponse) -> Void = { response in
            if response == .OK, let url = panel.url {
                save(to: url, replaceExisting: true)
            }
        }
        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: completion)
        } else {
            panel.begin(completionHandler: completion)
        }
    }

    private func save(to url: URL, replaceExisting: Bool) {
        export { original, edits in
            try await Task.detached(priority: .userInitiated) {
                try ScreenshotPNG.write(original: original, edits: edits, to: url, replaceExisting: replaceExisting)
            }.value
            return .closeEditor
        }
    }

    private func copyImage() {
        export { original, edits in
            let data = try await Task.detached(priority: .userInitiated) {
                try ScreenshotPNG.data(original: original, edits: edits)
            }.value
            let item = NSPasteboardItem()
            guard item.setData(data, forType: .png) else { throw ScreenshotError.copyFailed }
            _ = item.setData(Data(), forType: .macMateScreenshot)
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            guard pasteboard.writeObjects([item]) else { throw ScreenshotError.copyFailed }
            return .closeEditor
        }
    }

    private func uploadToCloudinary() {
        guard !exporting else { return }
        guard let configuration = CloudinarySettings.shared.configuration else {
            MacMateMain.delegate.openConfiguration()
            return
        }

        let upload = UploadState(id: UUID())
        let clipboardChange = NSPasteboard.general.changeCount
        let filename = makeFilename()
        export(upload: upload) { original, edits in
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(upload.id.uuidString, isDirectory: true)
            let file = directory.appendingPathComponent(filename)
            defer { try? FileManager.default.removeItem(at: directory) }
            try await Task.detached(priority: .userInitiated) {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
                try ScreenshotPNG.write(original: original, edits: edits, to: file, replaceExisting: false)
            }.value
            try Task.checkCancellation()
            let url = try await CloudinaryUploader.shared.upload(
                file: file, configuration: configuration, control: upload.control
            ) { value in
                Task { @MainActor in
                    if uploadState?.id == upload.id {
                        uploadState?.progress = max(uploadState?.progress ?? 0, value)
                    }
                }
            }
            let copied = !Task.isCancelled && copyLink(url, ifUnchangedSince: clipboardChange)
            return .uploaded(url, copied: copied)
        }
    }

    private func copyLink(_ url: URL, ifUnchangedSince changeCount: Int? = nil) -> Bool {
        let item = NSPasteboardItem()
        guard item.setString(url.absoluteString, forType: .string) else { return false }
        let pasteboard = NSPasteboard.general
        if let changeCount, pasteboard.changeCount != changeCount { return false }
        pasteboard.clearContents()
        return pasteboard.writeObjects([item])
    }

    private func cancelUpload() {
        guard let uploadState else { return }
        switch uploadState.control.cancel() {
        case .beforeSending:
            exportTask?.cancel()
        case .whileSending:
            exportResult = .failed("Đã dừng tải. Nếu Cloudinary đã nhận ảnh, ảnh có thể vẫn nằm trong thư viện.")
            exportTask?.cancel()
        case nil:
            break
        }
    }

    private func export(
        upload: UploadState? = nil,
        _ operation: @escaping @MainActor (CGImage, ScreenshotEdits) async throws -> ExportResult
    ) {
        guard !exporting else { return }
        exporting = true
        exportResult = nil
        uploadState = upload
        if upload != nil { onUploadStateChanged(true) }
        let original = screenshot.original
        let snapshot = edits
        exportTask = Task {
            defer {
                exporting = false
                uploadState = nil
                exportTask = nil
                if upload != nil { onUploadStateChanged(false) }
            }
            do {
                let result = try await operation(original, snapshot)
                if case .closeEditor = result {
                    closeEditor()
                } else {
                    exportResult = result
                }
            } catch {
                if !Task.isCancelled {
                    if upload?.control.isAwaitingResponse == true, error is URLError {
                        exportResult = .failed("Đã gửi ảnh nhưng chưa nhận được xác nhận. Kiểm tra thư viện Cloudinary trước khi tải lại.")
                    } else {
                        exportResult = .failed(error.localizedDescription)
                    }
                }
            }
        }
    }

    private func makeFilename() -> String {
        let timestamp = Date.now.ISO8601Format().replacingOccurrences(of: ":", with: "-")
        return "MacMate-\(timestamp)-\(UUID().uuidString.prefix(6)).png"
    }
}
