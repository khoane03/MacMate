// Run on macOS from the repository root:
// swiftc -parse-as-library MacMate/Features/Cleanup/{CleanupFileSystem,CleanupService}.swift Tests/CleanupRegression.swift -o /tmp/macmate-cleanup-regression && /tmp/macmate-cleanup-regression
import Darwin
import Foundation

private struct CheckFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

@main
struct CleanupRegression {
    private static let files = FileManager.default

    static func main() async throws {
        let scratch = files.homeDirectoryForCurrentUser.appending(path: "MacMateCleanupTests-\(UUID())")
        defer { try? files.removeItem(at: scratch) }

        let home = scratch.appending(path: "Home")
        let apps = scratch.appending(path: "Applications")
        let service = CleanupService(home: home, applications: apps)
        try await checkTrashPermission(home: home, service: service)
        try await checkTrash(home: home, service: service)
        try await checkAppData(home: home, apps: apps, service: service)
        print("Cleanup regression checks passed")
    }

    private static func checkTrashPermission(home: URL, service: CleanupService) async throws {
        let trash = home.appending(path: ".Trash")
        try check(await service.trashAccess() == .unavailable, "A missing Trash should have an unknown access status")
        try files.createDirectory(at: trash, withIntermediateDirectories: true)
        try files.setAttributes([.posixPermissions: 0o000], ofItemAtPath: trash.path)
        defer { try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: trash.path) }

        try check(await service.trashAccess() == .denied, "An unreadable Trash should report denied access")
        let denied = await service.trashPlan()
        try check(denied.trashAccessDenied && denied.items.isEmpty, "Permission failure should prompt the user")
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: trash.path)

        try check(await service.trashAccess() == .available, "A readable empty Trash should report available access")
        let retried = await service.trashPlan()
        try check(!retried.trashAccessDenied && retried.items.isEmpty, "An empty accessible Trash should not prompt")
    }

    private static func checkTrash(home: URL, service: CleanupService) async throws {
        let trash = home.appending(path: ".Trash")
        let before = trash.appending(path: "changed/nested/before.txt")
        let added = trash.appending(path: "changed/nested/added-after-scan.txt")
        let replaced = trash.appending(path: "replaced/nested/notes.txt")
        let outside = home.appending(path: "outside.txt")
        let clean = trash.appending(path: "clean/nested/file.txt")
        let link = trash.appending(path: "clean/link")

        for url in [before, replaced, outside, clean] { try putFile(url) }
        try files.createSymbolicLink(at: link, withDestinationURL: outside)
        let plan = await service.trashPlan()
        try check(plan.items.count == 3, "Trash scan missed a fixture")

        try putFile(added)
        try files.moveItem(at: replaced, to: replaced.deletingLastPathComponent().appending(path: "saved.txt"))
        try putFile(replaced)
        let selected = Set(plan.items.map(\.id))
        let result = await service.apply(plan, selected: selected)

        try check(result.completed == 1 && result.failures.count == 2, "Expected only the unchanged folder to be deleted")
        try check([before, added, replaced, outside].allSatisfy(exists), "An unapproved entry or link target was removed")
        try check(!exists(clean), "Unchanged selected files were retained")

        try CleanupFileSystem.withDirectory(at: trash) { directory in
            let device = try CleanupFileSystem.entry(for: directory).device
            do {
                _ = try CleanupFileSystem.snapshotTrashItem(at: directory, named: "changed",
                                                            owner: getuid() ^ 1, device: device)
                throw CheckFailure(message: "Trash scan accepted an entry belonging to another owner")
            } catch CleanupError.differentOwner {
                // The UI directs the user to Finder for these items.
            }
        }
        var rootOwned = stat()
        rootOwned.st_uid = 0
        let managed = CleanupApp(url: trash.appending(path: "Managed.app"), bundleID: "example.managed",
                                 entry: CleanupEntry(rootOwned))
        try check(managed.needsFinderForPurge, "A root-owned app is missing the Finder warning")
    }

    private static func checkAppData(home: URL, apps: URL, service: CleanupService) async throws {
        let library = home.appending(path: "Library")
        let chromeCache = library.appending(path: "Caches/Google/Chrome")
        let chromeProfile = library.appending(path: "Application Support/Google/Chrome")
        let codeData = library.appending(path: "Application Support/Code")
        let codeCache = codeData.appending(path: "Cache")

        try makeApp("Chrome", bundleID: "com.google.Chrome", in: apps)
        try makeApp("Code", bundleID: "com.microsoft.VSCode", in: apps)
        for url in [chromeCache, chromeProfile, codeCache] {
            try putFile(url.appending(path: "contents"))
        }
        let inventory = await service.installedApps()
        guard let chrome = inventory.apps.first(where: { $0.name == "Chrome" }),
              let code = inventory.apps.first(where: { $0.name == "Code" })
        else { throw CheckFailure(message: "Fixture apps were not discovered") }

        let chromePlan = try await service.uninstallPlan(for: chrome)
        let codePlan = try await service.uninstallPlan(for: code)
        for (plan, cache, data) in [(chromePlan, chromeCache, chromeProfile), (codePlan, codeCache, codeData)] {
            try check(plan.items.first { $0.url.path == cache.path }?.selectedByDefault == true,
                      "Known cache missing from the default selection")
            try check(plan.items.first { $0.url.path == data.path }?.selectedByDefault == false,
                      "User data should be visible and unchecked")
        }

        let fixtureID = "example.macmate.permission-test"
        let fixtureCache = library.appending(path: "Caches").appending(path: fixtureID)
        try makeApp("Permission Fixture", bundleID: fixtureID, in: apps)
        try putFile(fixtureCache.appending(path: "cache"))
        let fixtures = await service.installedApps()
        guard let fixture = fixtures.apps.first(where: { $0.bundleID == fixtureID }) else {
            throw CheckFailure(message: "Permission fixture was not discovered")
        }
        let fixturePlan = try await service.uninstallPlan(for: fixture)
        let trash = home.appending(path: ".Trash")
        try files.setAttributes([.posixPermissions: 0o000], ofItemAtPath: trash.path)
        defer { try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: trash.path) }
        try check(fixturePlan.canResetPrivacyPermissions, "A single installation should offer a privacy reset")
        let removed = await service.apply(fixturePlan, selected: Set(fixturePlan.items.map(\.id)))
        try check(removed.completed == 2 && removed.failures.isEmpty && removed.permissionHints.isEmpty,
                  "Permanent uninstall should succeed even when Trash cannot be opened")
        try check(!exists(fixture.url) && !exists(fixtureCache), "Selected app and cache should be removed")
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: trash.path)
        try check(!exists(trash.appending(path: fixture.url.lastPathComponent)), "The app should never enter Trash")

        try makeApp("Chrome Copy", bundleID: chrome.bundleID, in: home.appending(path: "Applications"))
        let duplicatePlan = try await service.uninstallPlan(for: chrome)
        try check(duplicatePlan.items.count == 1, "Shared data should be retained when an app has a second copy")
        try check(!duplicatePlan.canResetPrivacyPermissions, "A duplicate installation should keep shared permissions")
        let blocked = await service.apply(duplicatePlan, selected: [chrome.id], resetPrivacyPermissions: true)
        try check(blocked.completed == 0 && !blocked.failures.isEmpty && exists(chrome.url),
                  "An unavailable privacy reset should leave the bundle in place")
    }

    private static func makeApp(_ name: String, bundleID: String, in root: URL) throws {
        let contents = root.appending(path: name + ".app/Contents")
        try files.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist = try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": bundleID],
                                                       format: .xml, options: 0)
        try plist.write(to: contents.appending(path: "Info.plist"))
    }

    private static func exists(_ url: URL) -> Bool {
        files.fileExists(atPath: url.path)
    }

    private static func putFile(_ url: URL) throws {
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("fixture".utf8).write(to: url)
    }

    private static func check(_ condition: Bool, _ message: String) throws {
        if !condition { throw CheckFailure(message: message) }
    }
}
