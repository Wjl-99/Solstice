import AppKit
import Foundation
import UniformTypeIdentifiers

enum DesktopFileCategory: String, CaseIterable, Identifiable {
    case folder
    case document
    case image
    case media
    case application
    case other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .folder: return "文件夹"
        case .document: return "文稿"
        case .image: return "图像"
        case .media: return "影音"
        case .application: return "应用"
        case .other: return "其他"
        }
    }

    var symbolName: String {
        switch self {
        case .folder: return "folder"
        case .document: return "doc.text"
        case .image: return "photo"
        case .media: return "film"
        case .application: return "app"
        case .other: return "doc"
        }
    }

    static func classify(url: URL, isDirectory: Bool, isPackage: Bool) -> DesktopFileCategory {
        let ext = url.pathExtension.lowercased()
        if ext == "app" || (isPackage && ext == "app") {
            return .application
        }
        if isDirectory && !isPackage {
            return .folder
        }
        if ["png", "jpg", "jpeg", "heic", "heif", "webp", "gif", "bmp", "tif", "tiff", "svg", "raw", "cr2", "dng"].contains(ext) {
            return .image
        }
        if ["mp4", "mov", "m4v", "mkv", "avi", "mp3", "m4a", "wav", "flac", "aiff", "aac"].contains(ext) {
            return .media
        }
        if ["pdf", "doc", "docx", "pages", "numbers", "key", "md", "markdown", "txt", "rtf", "csv", "json", "xml", "yaml", "yml", "xls", "xlsx", "ppt", "pptx"].contains(ext) {
            return .document
        }
        if let type = UTType(filenameExtension: ext) {
            if type.conforms(to: .application) || type.conforms(to: .applicationBundle) {
                return .application
            }
            if type.conforms(to: .image) {
                return .image
            }
            if type.conforms(to: .movie) || type.conforms(to: .audio) || type.conforms(to: .audiovisualContent) {
                return .media
            }
            if type.conforms(to: .text) || type.conforms(to: .pdf) || type.conforms(to: .presentation)
                || type.conforms(to: .spreadsheet) || type.conforms(to: .rtf) {
                return .document
            }
        }
        return .other
    }
}

enum DesktopFileGrouping: String, CaseIterable, Identifiable {
    case recent
    case type

    var id: String { rawValue }

    var label: String {
        switch self {
        case .recent: return "最近修改"
        case .type: return "按类型"
        }
    }
}

struct DesktopFileItem: Identifiable, Equatable {
    let id: String
    let url: URL
    let name: String
    let modifiedDate: Date
    let fileSize: Int64
    let category: DesktopFileCategory
    let isDirectory: Bool
    let isAlias: Bool
}

struct DesktopFileSection: Identifiable, Equatable {
    let id: String
    let title: String
    let items: [DesktopFileItem]
}

/// Strictly read-only indexer for `~/Desktop`. Never moves, renames, writes, or deletes user files.
struct DesktopDirectoryIndexer {
    let directoryURL: URL

    init(directoryURL: URL = DesktopDirectoryIndexer.defaultDesktopURL) {
        self.directoryURL = directoryURL
    }

    static var defaultDesktopURL: URL {
        FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop", isDirectory: true)
    }

    static func shouldInclude(filename: String) -> Bool {
        if filename.isEmpty || filename.hasPrefix(".") { return false }
        if filename == ".DS_Store" || filename == ".localized" { return false }
        return true
    }

    func scan() -> [DesktopFileItem] {
        let keys: [URLResourceKey] = [
            .isDirectoryKey,
            .isPackageKey,
            .isAliasFileKey,
            .isSymbolicLinkKey,
            .isHiddenKey,
            .contentModificationDateKey,
            .fileSizeKey,
            .localizedNameKey
        ]
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        let items: [DesktopFileItem] = urls.compactMap { url in
            let rawName = url.lastPathComponent
            guard Self.shouldInclude(filename: rawName) else { return nil }
            let values = try? url.resourceValues(forKeys: Set(keys))
            if values?.isHidden == true { return nil }

            let isDirectory = values?.isDirectory ?? false
            let isPackage = values?.isPackage ?? false
            let isAlias = (values?.isAliasFile ?? false) || (values?.isSymbolicLink ?? false)
            let modified = values?.contentModificationDate ?? .distantPast
            let size = Int64(values?.fileSize ?? 0)
            let displayName = values?.localizedName ?? rawName
            let category = DesktopFileCategory.classify(url: url, isDirectory: isDirectory, isPackage: isPackage)

            return DesktopFileItem(
                id: url.path,
                url: url,
                name: displayName,
                modifiedDate: modified,
                fileSize: size,
                category: category,
                isDirectory: isDirectory,
                isAlias: isAlias
            )
        }

        return items.sorted { lhs, rhs in
            if lhs.modifiedDate != rhs.modifiedDate {
                return lhs.modifiedDate > rhs.modifiedDate
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    static func group(_ items: [DesktopFileItem], by grouping: DesktopFileGrouping, now: Date = Date()) -> [DesktopFileSection] {
        switch grouping {
        case .recent:
            let calendar = SeasonEngine.local
            let startOfToday = calendar.startOfDay(for: now)
            let startOfWeek = calendar.date(byAdding: .day, value: -7, to: startOfToday) ?? startOfToday
            let today = items.filter { $0.modifiedDate >= startOfToday }
            let week = items.filter { $0.modifiedDate < startOfToday && $0.modifiedDate >= startOfWeek }
            let earlier = items.filter { $0.modifiedDate < startOfWeek }
            var sections = [DesktopFileSection]()
            if !today.isEmpty { sections.append(DesktopFileSection(id: "today", title: "今天", items: today)) }
            if !week.isEmpty { sections.append(DesktopFileSection(id: "week", title: "最近 7 天", items: week)) }
            if !earlier.isEmpty { sections.append(DesktopFileSection(id: "earlier", title: "更早", items: earlier)) }
            return sections
        case .type:
            return DesktopFileCategory.allCases.compactMap { category in
                let bucket = items.filter { $0.category == category }
                guard !bucket.isEmpty else { return nil }
                return DesktopFileSection(id: category.rawValue, title: category.label, items: bucket)
            }
        }
    }
}

protocol FinderDesktopControlling {
    /// Returns the raw Finder `CreateDesktop` preference (`nil` if unset, meaning visible by macOS default).
    func readCreateDesktopPreference() -> Bool?
    /// Applies Finder `CreateDesktop` preference (`nil` deletes the key to restore system default) and restarts Finder.
    func applyCreateDesktopPreference(_ value: Bool?) throws
    /// Returns macOS `com.apple.WindowManager` desktop widget hide preferences (`StandardHideWidgets`, `StageManagerHideWidgets`).
    func readHideWidgetsPreferences() -> (standard: Bool?, stageManager: Bool?)
    /// Applies macOS `com.apple.WindowManager` desktop widget hide preferences and refreshes NotificationCenter.
    func applyHideWidgetsPreferences(standard: Bool?, stageManager: Bool?) throws
}

struct SystemFinderDesktopController: FinderDesktopControlling {
    private func readBoolPreference(key: String, domain: String) -> Bool? {
        CFPreferencesAppSynchronize(domain as CFString)
        guard let raw = CFPreferencesCopyAppValue(key as CFString, domain as CFString) else {
            return nil
        }
        if let boolVal = raw as? Bool { return boolVal }
        if let numVal = raw as? NSNumber { return numVal.boolValue }
        if let strVal = raw as? String { return (strVal as NSString).boolValue }
        return nil
    }

    private func writeBoolPreference(key: String, domain: String, value: Bool?) throws {
        // Sync both CFPreferences (in-memory cfprefsd) and `defaults` CLI for immediate consistency.
        let cfValue: CFPropertyList? = value.map { $0 ? kCFBooleanTrue : kCFBooleanFalse }
        CFPreferencesSetAppValue(key as CFString, cfValue, domain as CFString)
        CFPreferencesAppSynchronize(domain as CFString)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        if let value {
            proc.arguments = ["write", domain, key, "-bool", value ? "true" : "false"]
        } else {
            proc.arguments = ["delete", domain, key]
        }
        try proc.run()
        proc.waitUntilExit()
        if value != nil && proc.terminationStatus != 0 {
            throw CocoaError(.fileWriteUnknown)
        }
        CFPreferencesAppSynchronize(domain as CFString)
    }

    func readCreateDesktopPreference() -> Bool? {
        readBoolPreference(key: "CreateDesktop", domain: "com.apple.finder")
    }

    func applyCreateDesktopPreference(_ value: Bool?) throws {
        try writeBoolPreference(key: "CreateDesktop", domain: "com.apple.finder", value: value)
        let killProc = Process()
        killProc.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        killProc.arguments = ["Finder"]
        try? killProc.run()
        killProc.waitUntilExit()
    }

    func readHideWidgetsPreferences() -> (standard: Bool?, stageManager: Bool?) {
        (
            standard: readBoolPreference(key: "StandardHideWidgets", domain: "com.apple.WindowManager"),
            stageManager: readBoolPreference(key: "StageManagerHideWidgets", domain: "com.apple.WindowManager")
        )
    }

    func applyHideWidgetsPreferences(standard: Bool?, stageManager: Bool?) throws {
        try writeBoolPreference(key: "StandardHideWidgets", domain: "com.apple.WindowManager", value: standard)
        try writeBoolPreference(key: "StageManagerHideWidgets", domain: "com.apple.WindowManager", value: stageManager)
        CFPreferencesAppSynchronize("com.apple.WindowManager" as CFString)
        // Refresh only NotificationCenter (hosts desktop widgets). Never restart Dock,
        // because restarting Dock un-minimizes and pops open all application windows.
        let killProc = Process()
        killProc.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        killProc.arguments = ["NotificationCenter"]
        try? killProc.run()
        killProc.waitUntilExit()
    }
}

@MainActor
final class DesktopHygieneManager: ObservableObject {
    @Published private(set) var desktopIconsHidden: Bool = false
    @Published private(set) var desktopWidgetsHidden: Bool = false
    @Published private(set) var busy: Bool = false
    @Published private(set) var items: [DesktopFileItem] = []
    @Published var grouping: DesktopFileGrouping {
        didSet {
            defaults.set(grouping.rawValue, forKey: Self.groupingKey)
        }
    }
    @Published var restoreOnQuit: Bool {
        didSet {
            defaults.set(restoreOnQuit, forKey: Self.restoreOnQuitKey)
        }
    }
    @Published var statusMessage: String?
    var onNativeDesktopVisibilityChanged: (() -> Void)?

    var isFullyCleanDesktop: Bool { desktopIconsHidden && desktopWidgetsHidden }
    var hasAnyHiddenNativeDesktopElement: Bool { desktopIconsHidden || desktopWidgetsHidden }

    private let defaults: UserDefaults
    private let finderController: FinderDesktopControlling
    private let indexer: DesktopDirectoryIndexer
    private var directoryFD: Int32 = -1
    private var directorySource: DispatchSourceFileSystemObject?
    private var refreshDebounce: Task<Void, Never>?
    private var terminateObserver: NSObjectProtocol?

    private static let priorStateKey = "solstice.desktopHygiene.priorCreateDesktop"
    private static let hiddenBySolsticeKey = "solstice.desktopHygiene.hiddenBySolstice"
    private static let priorStandardWidgetsKey = "solstice.desktopHygiene.priorStandardHideWidgets"
    private static let priorStageWidgetsKey = "solstice.desktopHygiene.priorStageHideWidgets"
    private static let widgetsHiddenBySolsticeKey = "solstice.desktopHygiene.widgetsHiddenBySolstice"
    private static let groupingKey = "solstice.desktopHygiene.grouping"
    private static let restoreOnQuitKey = "solstice.desktopHygiene.restoreOnQuit"

    init(
        defaults: UserDefaults = .standard,
        finderController: FinderDesktopControlling = SystemFinderDesktopController(),
        indexer: DesktopDirectoryIndexer = DesktopDirectoryIndexer()
    ) {
        self.defaults = defaults
        self.finderController = finderController
        self.indexer = indexer
        self.grouping = DesktopFileGrouping(rawValue: defaults.string(forKey: Self.groupingKey) ?? "") ?? .recent
        self.restoreOnQuit = defaults.object(forKey: Self.restoreOnQuitKey) as? Bool ?? true
        let currentPref = finderController.readCreateDesktopPreference()
        self.desktopIconsHidden = (currentPref == false)
        let widgetPrefs = finderController.readHideWidgetsPreferences()
        self.desktopWidgetsHidden = (widgetPrefs.standard == true)
    }

    deinit {
        if let terminateObserver {
            NotificationCenter.default.removeObserver(terminateObserver)
        }
        directorySource?.cancel()
    }

    var groupedSections: [DesktopFileSection] {
        DesktopDirectoryIndexer.group(items, by: grouping)
    }

    var hiddenBySolstice: Bool {
        defaults.bool(forKey: Self.hiddenBySolsticeKey)
    }

    func startMonitoring() {
        syncFromSystem()
        refreshFiles()
        startDirectoryWatcher()
        if terminateObserver == nil {
            terminateObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.willTerminateNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                // MUST run synchronously on main thread: scheduling a Swift Task here
                // allows NSApp.terminate to call exit(0) before restoration ever executes.
                MainActor.assumeIsolated {
                    self?.restoreSynchronouslyIfNeededOnQuit()
                }
            }
        }
    }

    /// Re-reads actual Finder & WindowManager preferences so UI stays truthful even if
    /// changed externally in System Settings or Terminal.
    func syncFromSystem() {
        guard !busy else { return }
        let currentPref = finderController.readCreateDesktopPreference()
        desktopIconsHidden = (currentPref == false)
        let widgetPrefs = finderController.readHideWidgetsPreferences()
        desktopWidgetsHidden = (widgetPrefs.standard == true)
    }

    func refreshFiles() {
        let indexer = self.indexer
        Task.detached(priority: .utility) {
            let scanned = indexer.scan()
            await MainActor.run { [weak self] in
                self?.items = scanned
            }
        }
    }

    func openItem(_ item: DesktopFileItem) {
        NSWorkspace.shared.open(item.url)
    }

    func revealInFinder(_ item: DesktopFileItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    func setDesktopIconsHidden(_ hide: Bool) {
        guard !busy else { return }
        busy = true
        statusMessage = nil

        if hide {
            if !defaults.bool(forKey: Self.hiddenBySolsticeKey) {
                let prior = finderController.readCreateDesktopPreference()
                let encoded = prior == nil ? "unset" : (prior == true ? "true" : "false")
                defaults.set(encoded, forKey: Self.priorStateKey)
            }
            defaults.set(true, forKey: Self.hiddenBySolsticeKey)
            defaults.synchronize()
            applyFinderToggle(target: false)
        } else {
            let priorEncoded = defaults.string(forKey: Self.priorStateKey)
            let restoreValue: Bool?
            switch priorEncoded {
            case "unset": restoreValue = nil
            case "false": restoreValue = true // Explicit user request to restore icons always shows icons
            default: restoreValue = true
            }
            defaults.set(false, forKey: Self.hiddenBySolsticeKey)
            defaults.removeObject(forKey: Self.priorStateKey)
            defaults.synchronize()
            applyFinderToggle(target: restoreValue)
        }
    }

    func restoreDesktopIcons() {
        setDesktopIconsHidden(false)
    }

    func setDesktopWidgetsHidden(_ hide: Bool) {
        guard !busy else { return }
        busy = true
        statusMessage = nil

        if hide {
            if !defaults.bool(forKey: Self.widgetsHiddenBySolsticeKey) {
                let prior = finderController.readHideWidgetsPreferences()
                defaults.set(Self.encodeTriState(prior.standard), forKey: Self.priorStandardWidgetsKey)
                defaults.set(Self.encodeTriState(prior.stageManager), forKey: Self.priorStageWidgetsKey)
            }
            defaults.set(true, forKey: Self.widgetsHiddenBySolsticeKey)
            defaults.synchronize()
            applyWidgetsToggle(standard: true, stageManager: true, hiding: true)
        } else {
            let stdPrior = Self.decodeTriState(defaults.string(forKey: Self.priorStandardWidgetsKey))
            let stagePrior = Self.decodeTriState(defaults.string(forKey: Self.priorStageWidgetsKey))
            let restoreStd: Bool? = (stdPrior == true) ? false : stdPrior
            let restoreStage: Bool? = (stagePrior == true) ? false : stagePrior
            defaults.set(false, forKey: Self.widgetsHiddenBySolsticeKey)
            defaults.removeObject(forKey: Self.priorStandardWidgetsKey)
            defaults.removeObject(forKey: Self.priorStageWidgetsKey)
            defaults.synchronize()
            applyWidgetsToggle(standard: restoreStd ?? false, stageManager: restoreStage ?? false, hiding: false)
        }
    }

    /// One-click toggle for BOTH macOS native desktop icons and native desktop widgets.
    func setFullCleanDesktop(_ enable: Bool) {
        guard !busy else { return }
        busy = true
        statusMessage = nil

        let targetIcons: Bool?
        let targetStdWidgets: Bool?
        let targetStageWidgets: Bool?

        if enable {
            if !defaults.bool(forKey: Self.hiddenBySolsticeKey) {
                defaults.set(Self.encodeTriState(finderController.readCreateDesktopPreference()), forKey: Self.priorStateKey)
            }
            if !defaults.bool(forKey: Self.widgetsHiddenBySolsticeKey) {
                let prior = finderController.readHideWidgetsPreferences()
                defaults.set(Self.encodeTriState(prior.standard), forKey: Self.priorStandardWidgetsKey)
                defaults.set(Self.encodeTriState(prior.stageManager), forKey: Self.priorStageWidgetsKey)
            }
            defaults.set(true, forKey: Self.hiddenBySolsticeKey)
            defaults.set(true, forKey: Self.widgetsHiddenBySolsticeKey)
            defaults.synchronize()
            targetIcons = false
            targetStdWidgets = true
            targetStageWidgets = true
        } else {
            let priorIcons = Self.decodeTriState(defaults.string(forKey: Self.priorStateKey))
            targetIcons = (priorIcons == nil) ? nil : true
            let stdPrior = Self.decodeTriState(defaults.string(forKey: Self.priorStandardWidgetsKey))
            let stagePrior = Self.decodeTriState(defaults.string(forKey: Self.priorStageWidgetsKey))
            targetStdWidgets = (stdPrior == true) ? false : (stdPrior ?? false)
            targetStageWidgets = (stagePrior == true) ? false : (stagePrior ?? false)
            defaults.set(false, forKey: Self.hiddenBySolsticeKey)
            defaults.set(false, forKey: Self.widgetsHiddenBySolsticeKey)
            defaults.removeObject(forKey: Self.priorStateKey)
            defaults.removeObject(forKey: Self.priorStandardWidgetsKey)
            defaults.removeObject(forKey: Self.priorStageWidgetsKey)
            defaults.synchronize()
        }

        let needsIconsUpdate = (desktopIconsHidden != enable)
        let needsWidgetsUpdate = (desktopWidgetsHidden != enable)
        let controller = finderController
        Task.detached(priority: .userInitiated) {
            var iconsUpdated = !needsIconsUpdate
            var widgetsUpdated = !needsWidgetsUpdate
            do {
                if needsIconsUpdate {
                    try controller.applyCreateDesktopPreference(targetIcons)
                    iconsUpdated = true
                }
                if needsWidgetsUpdate {
                    try controller.applyHideWidgetsPreferences(standard: targetStdWidgets, stageManager: targetStageWidgets)
                    widgetsUpdated = true
                }
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.desktopIconsHidden = enable
                    self.desktopWidgetsHidden = enable
                    self.busy = false
                    self.statusMessage = enable
                        ? "已完全隐藏系统原生桌面图标与原生小组件（未改动任何文件，随时可一键恢复）"
                        : "已恢复系统原生桌面图标与原生小组件显示"
                    self.onNativeDesktopVisibilityChanged?()
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    if iconsUpdated { self.desktopIconsHidden = enable }
                    if widgetsUpdated { self.desktopWidgetsHidden = enable }
                    self.busy = false
                    self.statusMessage = "切换净空桌面失败：\(error.localizedDescription)"
                    self.syncFromSystem()
                }
            }
        }
    }

    private func applyWidgetsToggle(standard: Bool?, stageManager: Bool?, hiding: Bool) {
        let controller = finderController
        Task.detached(priority: .userInitiated) {
            do {
                try controller.applyHideWidgetsPreferences(standard: standard, stageManager: stageManager)
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.desktopWidgetsHidden = hiding
                    self.busy = false
                    self.statusMessage = hiding
                        ? "已隐藏系统原生桌面小组件（可随时一键恢复）"
                        : "已恢复系统原生桌面小组件显示"
                    self.onNativeDesktopVisibilityChanged?()
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.busy = false
                    self.statusMessage = "切换原生桌面小组件失败：\(error.localizedDescription)"
                }
            }
        }
    }

    private static func encodeTriState(_ value: Bool?) -> String {
        guard let value else { return "unset" }
        return value ? "true" : "false"
    }

    private static func decodeTriState(_ encoded: String?) -> Bool? {
        switch encoded {
        case "true": return true
        case "false": return false
        default: return nil
        }
    }

    private func applyFinderToggle(target: Bool?) {
        let controller = finderController
        Task.detached(priority: .userInitiated) {
            do {
                try controller.applyCreateDesktopPreference(target)
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.desktopIconsHidden = (target == false)
                    self.busy = false
                    self.statusMessage = target == false
                        ? "已隐藏系统桌面图标（未移动任何文件，可随时一键恢复）"
                        : "已恢复系统桌面图标显示"
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.busy = false
                    self.statusMessage = "切换桌面图标显示失败：\(error.localizedDescription)"
                }
            }
        }
    }

    func restoreSynchronouslyIfNeededOnQuit() {
        guard restoreOnQuit else { return }

        let shouldRestoreIcons = defaults.bool(forKey: Self.hiddenBySolsticeKey)
        if shouldRestoreIcons {
            let priorEncoded = defaults.string(forKey: Self.priorStateKey)
            let restoreValue: Bool? = (priorEncoded == "unset") ? nil : (priorEncoded == "false" ? false : true)
            defaults.set(false, forKey: Self.hiddenBySolsticeKey)
            defaults.removeObject(forKey: Self.priorStateKey)
            defaults.synchronize()
            try? finderController.applyCreateDesktopPreference(restoreValue)
            desktopIconsHidden = (restoreValue == false)
        }

        let shouldRestoreWidgets = defaults.bool(forKey: Self.widgetsHiddenBySolsticeKey)
        if shouldRestoreWidgets {
            let stdPrior = Self.decodeTriState(defaults.string(forKey: Self.priorStandardWidgetsKey))
            let stagePrior = Self.decodeTriState(defaults.string(forKey: Self.priorStageWidgetsKey))
            // Explicitly restore to false when prior state was unset (macOS default shows desktop widgets).
            let restoreStd = stdPrior ?? false
            let restoreStage = stagePrior ?? false
            defaults.set(false, forKey: Self.widgetsHiddenBySolsticeKey)
            defaults.removeObject(forKey: Self.priorStandardWidgetsKey)
            defaults.removeObject(forKey: Self.priorStageWidgetsKey)
            defaults.synchronize()
            try? finderController.applyHideWidgetsPreferences(standard: restoreStd, stageManager: restoreStage)
            desktopWidgetsHidden = restoreStd
        }
    }

    private func startDirectoryWatcher() {
        guard directorySource == nil else { return }
        let path = indexer.directoryURL.path
        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return }
        directoryFD = fd
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename, .attrib],
            queue: DispatchQueue.global(qos: .utility)
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor [weak self] in
                self?.scheduleDebouncedRefresh()
            }
        }
        source.setCancelHandler { [fd] in
            close(fd)
        }
        directorySource = source
        source.resume()
    }

    private func scheduleDebouncedRefresh() {
        refreshDebounce?.cancel()
        refreshDebounce = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(280))
            guard !Task.isCancelled else { return }
            self?.refreshFiles()
        }
    }
}
