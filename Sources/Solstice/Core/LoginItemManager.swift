import Foundation
import ServiceManagement

/// One per-user, Aqua-only login job. LaunchServices opens the exact bundle in
/// the background. The job exits after dispatch, so quitting never respawns it.
struct LaunchAgentStore {
    let directory: URL
    let label: String
    static var defaultDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents")
    }

    init(directory: URL = Self.defaultDirectory, label: String = "studio.solstice.wallpaper") {
        self.directory = directory
        self.label = label
    }

    var plistURL: URL { directory.appendingPathComponent(label + ".plist") }
    var isInstalled: Bool { FileManager.default.fileExists(atPath: plistURL.path) }

    private func arguments(_ path: String) -> [String] {
        // Keep -a first so macOS identifies the background item as Solstice
        // instead of showing a generic "open" in Login Items & Extensions.
        ["/usr/bin/open", "-a", path, "-g", "--args", "--login-item"]
    }

    private func payload(_ path: String) -> [String: Any] {
        ["Label": label, "ProgramArguments": arguments(path),
         "RunAtLoad": true, "LimitLoadToSessionType": "Aqua"]
    }

    private func contents() -> [String:Any]? {
        guard let data = try? Data(contentsOf: plistURL) else { return nil }
        return try? PropertyListSerialization.propertyList(from:data, format:nil) as? [String:Any]
    }

    func configuredBundlePath() -> String? {
        guard let item = contents(), item["Label"] as? String == label,
              let args = item["ProgramArguments"] as? [String] else { return nil }
        if args.count == 3 && args.prefix(2) == ["/usr/bin/open","-a"] { return args[2] }
        guard args.count == 6 else { return nil }
        if args == arguments(args[2]) { return args[2] }
        if args == ["/usr/bin/open", "-g", "-a", args[3], "--args", "--login-item"] { return args[3] }
        return nil
    }

    var configuredForLogin: Bool {
        guard let item = contents(), item["Disabled"] as? Bool != true,
              item["RunAtLoad"] as? Bool == true else { return false }
        return configuredBundlePath() != nil
    }

    func install(bundleURL: URL) throws {
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        let data = try PropertyListSerialization.data(fromPropertyList:payload(bundleURL.path), format:.xml, options:0)
        try data.write(to:plistURL,options:.atomic)
    }

    func remove() throws {
        if isInstalled { try FileManager.default.removeItem(at:plistURL) }
    }

    /// Do not let a backup, preview build, or translocated copy take ownership
    /// of a working installation. An explicit user toggle can change the path.
    @discardableResult
    func syncPathIfInstalled(bundleURL: URL) throws -> Bool {
        guard configuredForLogin else { return false }
        let target = bundleURL.standardizedFileURL
        let home = FileManager.default.homeDirectoryForCurrentUser
        let stable = ["/Applications", home.appendingPathComponent("Applications").path]
        guard !target.pathComponents.contains("AppTranslocation") else { return false }
        if let path = configuredBundlePath(), path != target.path,
           (!stable.contains(target.deletingLastPathComponent().path) ||
            stable.contains(URL(fileURLWithPath:path).deletingLastPathComponent().path)),
           FileManager.default.fileExists(atPath:path) {
            return false
        }
        if let existing = contents(), NSDictionary(dictionary:existing).isEqual(to:payload(target.path)) {
            return false
        }
        try install(bundleURL:target)
        return true
    }
}

enum LoginItemManager {
    private static let store = LaunchAgentStore()
    static var bundled: Bool { Bundle.main.bundleURL.pathExtension == "app" }
    private static var currentURL: URL { Bundle.main.bundleURL.standardizedFileURL }

    static var isInProtectedFolder: Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        return ["Desktop","Documents","Downloads"].contains { currentURL.path.hasPrefix(home + "/" + $0 + "/") }
    }

    static var enabled: Bool {
        bundled && (store.configuredForLogin || SMAppService.mainApp.status == .enabled)
    }

    static func syncIfNeeded() throws {
        guard bundled, store.configuredForLogin else { return }
        try store.syncPathIfInstalled(bundleURL:currentURL)
        // Never migrate a disabled or pending ServiceManagement item into an
        // enabled job. Only retire a duplicate after our job is known good.
        if store.configuredBundlePath() == currentURL.path && SMAppService.mainApp.status == .enabled {
            try SMAppService.mainApp.unregister()
        }
    }

    static func set(_ value: Bool) throws -> String? {
        guard bundled else { return "打包为 .app 后可启用" }
        let service = SMAppService.mainApp
        if value {
            if currentURL.pathComponents.contains("AppTranslocation") {
                return "请先把 Solstice 移入「应用程序」再启用"
            }
            if service.status == .requiresApproval {
                return "请在系统设置的「登录项与扩展」中允许 Solstice"
            }
            try store.install(bundleURL:currentURL)
            if service.status == .enabled { try service.unregister() }
            return "已启用登录后后台启动"
        }
        try store.remove()
        if service.status == .enabled || service.status == .requiresApproval {
            try service.unregister()
        }
        return "已关闭开机自动启动"
    }
}
