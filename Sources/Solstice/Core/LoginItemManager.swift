import Foundation
import ServiceManagement

/// Manages reliable Launch-at-Login for both Developer-ID and ad-hoc signed `.app` bundles.
/// Uses a standard macOS User LaunchAgent (`~/Library/LaunchAgents/studio.solstice.wallpaper.plist`)
/// invoking `/usr/bin/open -a <Solstice.app>` in the user's Aqua session, and automatically
/// self-heals the saved bundle path whenever the user moves `Solstice.app` to another folder.
struct LaunchAgentStore {
    let directory: URL
    let label: String

    static var defaultDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
    }

    init(directory: URL = LaunchAgentStore.defaultDirectory, label: String = "studio.solstice.wallpaper") {
        self.directory = directory
        self.label = label
    }

    var plistURL: URL {
        directory.appendingPathComponent("\(label).plist")
    }

    var isInstalled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    func configuredBundlePath() -> String? {
        guard let data = try? Data(contentsOf: plistURL),
              let raw = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let args = raw["ProgramArguments"] as? [String],
              args.count >= 3 else {
            return nil
        }
        return args[2]
    }

    func install(bundleURL: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let payload: [String: Any] = [
            "Label": label,
            "ProgramArguments": ["/usr/bin/open", "-a", bundleURL.path],
            "RunAtLoad": true,
            "LimitLoadToSessionType": "Aqua"
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: payload, format: .xml, options: 0)
        try data.write(to: plistURL, options: .atomic)
    }

    func remove() throws {
        guard FileManager.default.fileExists(atPath: plistURL.path) else { return }
        try FileManager.default.removeItem(at: plistURL)
    }

    @discardableResult
    func syncPathIfInstalled(bundleURL: URL) throws -> Bool {
        guard isInstalled else { return false }
        if configuredBundlePath() == bundleURL.path { return false }
        try install(bundleURL: bundleURL)
        return true
    }
}

enum LoginItemManager {
    private static let store = LaunchAgentStore()

    static var bundled: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    static var isInProtectedFolder: Bool {
        let path = Bundle.main.bundleURL.standardizedFileURL.path
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        return path.hasPrefix("\(home)/Desktop/")
            || path.hasPrefix("\(home)/Documents/")
            || path.hasPrefix("\(home)/Downloads/")
    }

    static var enabled: Bool {
        guard bundled else { return false }
        return store.isInstalled || SMAppService.mainApp.status == .enabled
    }

    /// Keeps LaunchAgent pointing at the current `.app` location if the user moved `Solstice.app`
    /// (for example from `Documents` to `Desktop` or `/Applications`), and migrates stale SMAppService entries.
    static func syncIfNeeded() {
        guard bundled else { return }
        let currentURL = Bundle.main.bundleURL.standardizedFileURL
        if store.isInstalled {
            _ = try? store.syncPathIfInstalled(bundleURL: currentURL)
            if SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval {
                try? SMAppService.mainApp.unregister()
            }
        } else if SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval {
            // Migrate legacy SMAppService registration to reliable LaunchAgent for ad-hoc signed builds.
            if (try? store.install(bundleURL: currentURL)) != nil {
                try? SMAppService.mainApp.unregister()
            }
        }
    }

    static func set(_ value: Bool) throws -> String? {
        guard bundled else { return "打包为 .app 后可启用" }
        let currentURL = Bundle.main.bundleURL.standardizedFileURL
        if value {
            // Clear any stale SMAppService entry so macOS never attempts a duplicate/broken launch.
            if SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval {
                try? SMAppService.mainApp.unregister()
            }
            try store.install(bundleURL: currentURL)
            if isInProtectedFolder {
                return "已启用开机自启（建议将 Solstice.app 移至「应用程序」文件夹以防路径变动）"
            }
            return "已启用开机自动启动"
        } else {
            try store.remove()
            if SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval {
                try? SMAppService.mainApp.unregister()
            }
            return "已关闭开机自动启动"
        }
    }
}
