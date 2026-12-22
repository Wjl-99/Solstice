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
}

struct SystemFinderDesktopController: FinderDesktopControlling {
    func readCreateDesktopPreference() -> Bool? {
        CFPreferencesAppSynchronize("com.apple.finder" as CFString)
        guard let raw = CFPreferencesCopyAppValue("CreateDesktop" as CFString, "com.apple.finder" as CFString) else {
            return nil
        }
        if let boolVal = raw as? Bool {
            return boolVal
        }
        if let numVal = raw as? NSNumber {
            return numVal.boolValue
        }
        if let strVal = raw as? String {
            return (strVal as NSString).boolValue
        }
        return nil
    }

    func applyCreateDesktopPreference(_ value: Bool?) throws {
        let defaultsProc = Process()
        defaultsProc.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        if let value {
            defaultsProc.arguments = ["write", "com.apple.finder", "CreateDesktop", "-bool", value ? "true" : "false"]
        } else {
            defaultsProc.arguments = ["delete", "com.apple.finder", "CreateDesktop"]
        }
        try defaultsProc.run()
        defaultsProc.waitUntilExit()

        // `defaults delete` returns status 1 when key does not exist; tolerate that cleanly.
        if value != nil && defaultsProc.terminationStatus != 0 {
            throw CocoaError(.fileWriteUnknown)
        }

        let killProc = Process()
        killProc.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        killProc.arguments = ["Finder"]
        try? killProc.run()
        killProc.waitUntilExit()
    }
}

@MainActor
final class DesktopHygieneManager: ObservableObject {
    @Published private(set) var desktopIconsHidden: Bool = false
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

    private let defaults: UserDefaults
    private let finderController: FinderDesktopControlling
    private let indexer: DesktopDirectoryIndexer
    private var directoryFD: Int32 = -1
    private var directorySource: DispatchSourceFileSystemObject?
    private var refreshDebounce: Task<Void, Never>?
    private var terminateObserver: NSObjectProtocol?

    private static let priorStateKey = "solstice.desktopHygiene.priorCreateDesktop"
    private static let hiddenBySolsticeKey = "solstice.desktopHygiene.hiddenBySolstice"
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
        refreshFiles()
        startDirectoryWatcher()
        if terminateObserver == nil {
            terminateObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.willTerminateNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.restoreSynchronouslyIfNeededOnQuit()
                }
            }
        }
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
            applyFinderToggle(target: restoreValue)
        }
    }

    func restoreDesktopIcons() {
        setDesktopIconsHidden(false)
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

    private func restoreSynchronouslyIfNeededOnQuit() {
        guard restoreOnQuit, defaults.bool(forKey: Self.hiddenBySolsticeKey) else { return }
        let priorEncoded = defaults.string(forKey: Self.priorStateKey)
        let restoreValue: Bool? = (priorEncoded == "unset") ? nil : (priorEncoded == "false" ? false : true)
        defaults.set(false, forKey: Self.hiddenBySolsticeKey)
        defaults.removeObject(forKey: Self.priorStateKey)
        try? finderController.applyCreateDesktopPreference(restoreValue)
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
