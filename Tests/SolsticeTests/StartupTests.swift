import Foundation
import Testing
@testable import Solstice

struct StartupTests {
    private let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("solstice-startup-" + UUID().uuidString, isDirectory: true)

    @Test func exclusiveLeaseIsReleasedWithoutDeletingTheLock() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var first = try ApplicationInstance(directory: root)
        #expect(first != nil)
        let second = try ApplicationInstance(directory: root)
        #expect(second == nil)
        first = nil
        // No explicit unlink: an OS-released lease must allow the next login.
        #expect(try ApplicationInstance(directory: root) != nil)
    }

    @Test func staleLockFileDoesNotBlockStartup() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data("old pid".utf8).write(to: root.appendingPathComponent("application.lock"))
        for _ in 0..<3 {
            #expect(try ApplicationInstance(directory: root) != nil)
        }
    }

    @Test func migratesForegroundLauncherExactlyOnce() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LaunchAgentStore(directory: root)
        let app = URL(fileURLWithPath: "/Applications/Solstice.app")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let legacy: [String: Any] = ["Label": store.label, "RunAtLoad": true,
            "LimitLoadToSessionType": "Aqua", "ProgramArguments": ["/usr/bin/open", "-a", app.path]]
        try PropertyListSerialization.data(fromPropertyList: legacy, format: .xml, options: 0)
            .write(to: store.plistURL)
        #expect(try store.syncPathIfInstalled(bundleURL: app))
        let data = try Data(contentsOf: store.plistURL)
        let job = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(job["ProgramArguments"] as? [String] == ["/usr/bin/open", "-a", app.path, "-g", "--args", "--login-item"])
        #expect(job["RunAtLoad"] as? Bool == true)
        #expect(job["LimitLoadToSessionType"] as? String == "Aqua")
        #expect(job["KeepAlive"] == nil)
        #expect(try !store.syncPathIfInstalled(bundleURL: app))
        #expect(try Data(contentsOf: store.plistURL) == data)
    }

    @Test func disabledJobAndWorkingCopiesStayUntouched() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LaunchAgentStore(directory: root)
        let current = root.appendingPathComponent("Current/Solstice.app")
        let backup = root.appendingPathComponent("dist/prior/Solstice.app")
        #expect(try !store.syncPathIfInstalled(bundleURL: current))
        #expect(!store.isInstalled)
        try FileManager.default.createDirectory(at: current, withIntermediateDirectories: true)
        try store.install(bundleURL: current)
        #expect(try !store.syncPathIfInstalled(bundleURL: backup))
        #expect(store.configuredBundlePath() == current.path)
        let stable = URL(fileURLWithPath: "/Applications/Solstice.app")
        #expect(try store.syncPathIfInstalled(bundleURL: stable))
        let translocated = root.appendingPathComponent("AppTranslocation/T/Solstice.app")
        #expect(try !store.syncPathIfInstalled(bundleURL: translocated))
        #expect(store.configuredBundlePath() == stable.path)
    }

    @Test func disabledPlistAndUnrecognizedJobsAreNeverReactivated() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LaunchAgentStore(directory: root)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let legacy: [String: Any] = ["Label": store.label, "RunAtLoad": true,
            "ProgramArguments": ["/usr/bin/open", "-a", "/old/Solstice.app"]]
        let app = URL(fileURLWithPath: "/Applications/Solstice.app")
        for change in [["Disabled": true], ["RunAtLoad": false], ["Label": "other.job"]] as [[String: Any]] {
            let job = legacy.merging(change) { _, new in new }
            let data = try PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0)
            try data.write(to: store.plistURL)
            #expect(!store.configuredForLogin)
            #expect(try !store.syncPathIfInstalled(bundleURL: app))
            #expect(try Data(contentsOf: store.plistURL) == data)
        }
    }

    @Test func desktopStartupRetriesAreBoundedAndResettable() {
        var retry = DesktopStartupRetry()
        #expect(retry.nextDelay() == .seconds(1))
        #expect(retry.nextDelay() == .seconds(3))
        #expect(retry.nextDelay() == .seconds(8))
        #expect(retry.nextDelay() == nil)
        retry.reset()
        #expect(retry.nextDelay() == .seconds(1))
    }

    @MainActor @Test func shelfOnlyIndexesWhileOpen() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data().write(to: root.appendingPathComponent("sample.txt"))
        let hygiene = DesktopHygieneManager(indexer: DesktopDirectoryIndexer(directoryURL: root))
        #expect(!hygiene.shelfOpen)
        hygiene.refreshFiles()
        #expect(hygiene.items.isEmpty)
        hygiene.setShelfOpen(true)
        for _ in 0..<100 {
            if !hygiene.items.isEmpty { break }
            try await Task.sleep(for: .milliseconds(15))
        }
        #expect(hygiene.items.map { $0.url.lastPathComponent } == ["sample.txt"])
        hygiene.refreshFiles()
        hygiene.setShelfOpen(false)
        await Task.yield()
        #expect(hygiene.items.isEmpty)
        #expect(!hygiene.shelfOpen)
    }
}
