import ServiceManagement
import Foundation

enum LoginItemManager {
    static var bundled: Bool { Bundle.main.bundleURL.pathExtension == "app" }
    static var enabled: Bool { bundled && SMAppService.mainApp.status == .enabled }
    static func set(_ value: Bool) throws -> String? {
        guard bundled else { return "打包为 .app 后可启用" }
        if value { try SMAppService.mainApp.register() }
        else { try SMAppService.mainApp.unregister() }
        return SMAppService.mainApp.status == .requiresApproval ? "请在系统设置 → 登录项中允许 Solstice" : nil
    }
}
