import Darwin
import Foundation

enum CleanupError: LocalizedError {
    case changed
    case protected
    case differentOwner
    case running
    case privacyResetFailed
    case inaccessible(Int32)

    var errorDescription: String? {
        switch self {
        case .changed: return "Mục đã thay đổi. Hãy quét lại."
        case .protected: return "Mục nằm ngoài phạm vi an toàn hoặc đang được bảo vệ."
        case .differentOwner: return "Mục này hoặc một mục con thuộc chủ sở hữu khác. Hãy xử lý mục này trong Finder."
        case .running: return "Hãy thoát ứng dụng trước khi tiếp tục."
        case .privacyResetFailed: return "macOS không đặt lại được quyền riêng tư của ứng dụng."
        case .inaccessible(let code):
            return POSIXErrorCode(rawValue: code).map { POSIXError($0).localizedDescription }
                ?? "Không thể truy cập mục này."
        }
    }

    var isMissing: Bool {
        if case .inaccessible(ENOENT) = self { return true }
        return false
    }

    var isPermissionDenied: Bool {
        switch self {
        case .inaccessible(EACCES), .inaccessible(EPERM): return true
        default: return false
        }
    }
}

struct CleanupSize: Sendable {
    var bytes: Int64 = 0
    var isComplete = true

    mutating func add(_ other: CleanupSize) {
        bytes += other.bytes
        isComplete = isComplete && other.isComplete
    }

    var label: String {
        if !isComplete && bytes == 0 { return "Chưa xác định" }
        let value = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        return isComplete ? value : "≥ \(value)"
    }
}

struct CleanupEntry: Equatable, Sendable {
    let device: dev_t
    let inode: ino_t
    let owner: uid_t
    let mode: mode_t
    let flags: UInt32
    let fileBytes: Int64
    let modifiedSeconds: Int
    let changedSeconds: Int
    let changedNanoseconds: Int

    init(_ info: stat) {
        device = info.st_dev
        inode = info.st_ino
        owner = info.st_uid
        mode = info.st_mode
        flags = info.st_flags
        fileBytes = info.st_size
        modifiedSeconds = info.st_mtimespec.tv_sec
        changedSeconds = info.st_ctimespec.tv_sec
        changedNanoseconds = info.st_ctimespec.tv_nsec
    }

    private var type: mode_t { mode & mode_t(S_IFMT) }
    var isDirectory: Bool { type == mode_t(S_IFDIR) }
    var isRegularFile: Bool { type == mode_t(S_IFREG) }
    var isSymbolicLink: Bool { type == mode_t(S_IFLNK) }

    var isProtected: Bool {
        let protectedFlags = UInt32(UF_IMMUTABLE | UF_APPEND | UF_DATAVAULT
            | SF_IMMUTABLE | SF_APPEND | SF_RESTRICTED | SF_NOUNLINK | SF_FIRMLINK)
        return flags & protectedFlags != 0
    }

    func isSameFile(as other: CleanupEntry) -> Bool {
        device == other.device && inode == other.inode && type == other.type
    }
}

struct CleanupTrashSnapshot: Sendable {
    let name: String
    let entry: CleanupEntry
    let children: [CleanupTrashSnapshot]
}

enum CleanupFileSystem {
    static func entry(at parent: Int32, named name: String) throws -> CleanupEntry {
        try validate(name)
        var info = stat()
        guard fstatat(parent, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else {
            throw CleanupError.inaccessible(errno)
        }
        return CleanupEntry(info)
    }

    static func entry(for descriptor: Int32) throws -> CleanupEntry {
        var info = stat()
        guard fstat(descriptor, &info) == 0 else { throw CleanupError.inaccessible(errno) }
        return CleanupEntry(info)
    }

    static func withDirectory<T>(at url: URL, _ body: (Int32) throws -> T) throws -> T {
        let descriptor = open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard descriptor >= 0 else { throw CleanupError.inaccessible(errno) }
        defer { close(descriptor) }
        return try body(descriptor)
    }

    static func withDirectory<T>(
        at parent: Int32, named name: String, matching expected: CleanupEntry,
        _ body: (Int32) throws -> T
    ) throws -> T {
        try validate(name)
        let descriptor = openat(parent, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { throw CleanupError.inaccessible(errno) }
        defer { close(descriptor) }
        guard try entry(for: descriptor) == expected else { throw CleanupError.changed }
        return try body(descriptor)
    }

    static func checkReadableDirectory(_ directory: Int32) throws {
        try withDirectoryStream(directory) { stream in
            _ = try nextEntry(in: stream)
        }
    }

    static func names(in directory: Int32) throws -> [String] {
        try withDirectoryStream(directory) { stream in
            var names: [String] = []
            while let item = try nextEntry(in: stream) {
                let length = Int(item.pointee.d_namlen) + 1
                let name = withUnsafePointer(to: &item.pointee.d_name) {
                    $0.withMemoryRebound(to: CChar.self, capacity: length) {
                        String(validatingCString: $0)
                    }
                }
                guard let name else { throw CleanupError.protected }
                if name != "." && name != ".." { names.append(name) }
            }
            return names
        }
    }

    private static func withDirectoryStream<T>(_ directory: Int32, _ body: (UnsafeMutablePointer<DIR>) throws -> T) throws -> T {
        // Opening "." creates an independent directory cursor for each read.
        let iterator = openat(directory, ".", O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard iterator >= 0 else { throw CleanupError.inaccessible(errno) }
        guard let stream = fdopendir(iterator) else {
            let error = errno
            close(iterator)
            throw CleanupError.inaccessible(error)
        }
        defer { closedir(stream) }
        return try body(stream)
    }

    private static func nextEntry(in stream: UnsafeMutablePointer<DIR>) throws -> UnsafeMutablePointer<dirent>? {
        errno = 0
        let item = readdir(stream)
        if item == nil && errno != 0 { throw CleanupError.inaccessible(errno) }
        return item
    }

    static func measuredSize(of url: URL, matching expected: CleanupEntry) -> CleanupSize {
        do {
            return try withDirectory(at: url.deletingLastPathComponent()) { directory in
                let info = try entry(at: directory, named: url.lastPathComponent)
                guard info == expected else { throw CleanupError.changed }
                return try measure(at: directory, named: url.lastPathComponent, entry: info, depth: 0)
            }
        } catch {
            return CleanupSize(isComplete: false)
        }
    }

    private static func measure(
        at parent: Int32, named name: String, entry info: CleanupEntry, depth: Int
    ) throws -> CleanupSize {
        guard !Task.isCancelled, depth < 128 else { return CleanupSize(isComplete: false) }
        if info.isRegularFile { return CleanupSize(bytes: max(0, info.fileBytes)) }
        guard info.isDirectory else { return CleanupSize() }

        return try withDirectory(at: parent, named: name, matching: info) { directory in
            var size = CleanupSize()
            for child in try names(in: directory) {
                guard !Task.isCancelled else { return CleanupSize(isComplete: false) }
                do {
                    let entry = try self.entry(at: directory, named: child)
                    guard entry.device == info.device else { continue }
                    size.add(try measure(at: directory, named: child, entry: entry, depth: depth + 1))
                } catch {
                    size.isComplete = false
                }
            }
            return size
        }
    }

    static func bundleIdentifier(at directory: Int32) throws -> String? {
        let descriptor = openat(directory, "Contents/Info.plist", O_RDONLY | O_NOFOLLOW_ANY | O_CLOEXEC | O_NONBLOCK)
        guard descriptor >= 0 else { throw CleanupError.inaccessible(errno) }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        let limit = 2 * 1024 * 1024
        guard try entry(for: descriptor).isRegularFile,
              let data = try file.read(upToCount: limit + 1), data.count <= limit,
              let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let identifier = plist["CFBundleIdentifier"] as? String,
              identifier.split(separator: ".", omittingEmptySubsequences: false).count >= 2,
              identifier.split(separator: ".", omittingEmptySubsequences: false).allSatisfy({ !$0.isEmpty }),
              identifier.utf8.allSatisfy({
                  (48...57).contains($0) || (65...90).contains($0)
                      || (97...122).contains($0) || $0 == 45 || $0 == 46
              })
        else { return nil }
        return identifier
    }

    static func moveToTrash(
        from parent: Int32, named name: String, matching expected: CleanupEntry, trash: Int32
    ) throws {
        guard try entry(for: trash).device == expected.device else { throw CleanupError.protected }
        guard try entry(at: parent, named: name) == expected else { throw CleanupError.changed }
        if renameatx_np(parent, name, trash, name, UInt32(RENAME_EXCL)) == 0 { return }
        guard errno == EEXIST else { throw CleanupError.inaccessible(errno) }

        let file = name as NSString
        let suffix = " (\(UUID().uuidString.prefix(8)))"
        let stem = String(file.deletingPathExtension.prefix(48))
        let uniqueName = file.pathExtension.isEmpty ? stem + suffix : stem + suffix + "." + file.pathExtension
        guard try entry(at: parent, named: name) == expected else { throw CleanupError.changed }
        guard renameatx_np(parent, name, trash, uniqueName, UInt32(RENAME_EXCL)) == 0 else {
            throw CleanupError.inaccessible(errno)
        }
    }

    static func snapshotTrashItem(
        at parent: Int32, named name: String, owner: uid_t, device: dev_t, depth: Int = 0
    ) throws -> CleanupTrashSnapshot {
        let info = try entry(at: parent, named: name)
        guard depth < 128, info.device == device, !info.isProtected,
              info.isDirectory || info.isRegularFile || info.isSymbolicLink
        else { throw CleanupError.protected }
        guard info.owner == owner else { throw CleanupError.differentOwner }

        var children: [CleanupTrashSnapshot] = []
        if info.isDirectory {
            children = try withDirectory(at: parent, named: name, matching: info) { directory in
                try names(in: directory).sorted().map {
                    try snapshotTrashItem(at: directory, named: $0, owner: owner, device: device, depth: depth + 1)
                }
            }
        }
        guard try entry(at: parent, named: name) == info else { throw CleanupError.changed }
        return CleanupTrashSnapshot(name: name, entry: info, children: children)
    }

    static func purge(at trash: Int32, snapshot: CleanupTrashSnapshot) throws {
        // Validate every approved entry before deleting anything in the top-level item.
        try purgeTree(at: trash, snapshot: snapshot, deleting: false)
        try purgeTree(at: trash, snapshot: snapshot, deleting: true)
    }

    private static func purgeTree(at parent: Int32, snapshot: CleanupTrashSnapshot, deleting: Bool) throws {
        let name = snapshot.name
        let expected = snapshot.entry
        guard try entry(at: parent, named: name) == expected else { throw CleanupError.changed }

        if expected.isDirectory {
            try withDirectory(at: parent, named: name, matching: expected) { directory in
                if !deleting {
                    guard try names(in: directory).sorted() == snapshot.children.map(\.name) else {
                        throw CleanupError.changed
                    }
                }
                // Both passes traverse only the entries that were present during the scan.
                for child in snapshot.children {
                    try purgeTree(at: directory, snapshot: child, deleting: deleting)
                }
            }
        }

        guard deleting else { return }
        let current = try entry(at: parent, named: name)
        // Deleting children changes the directory's ctime.
        guard current.isSameFile(as: expected), current.owner == expected.owner, !current.isProtected,
              expected.isDirectory || current == expected
        else { throw CleanupError.changed }
        guard unlinkat(parent, name, expected.isDirectory ? AT_REMOVEDIR : 0) == 0 else {
            if errno == ENOTEMPTY { throw CleanupError.changed }
            throw CleanupError.inaccessible(errno)
        }
    }

    private static func validate(_ name: String) throws {
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.utf8.contains(0) else {
            throw CleanupError.protected
        }
    }
}
