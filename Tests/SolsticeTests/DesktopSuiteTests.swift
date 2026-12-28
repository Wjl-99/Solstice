import CoreGraphics
import Foundation
import Testing
@testable import Solstice

private final class MockFinderController: FinderDesktopControlling {
    var failIcons = false
    var storedPreference: Bool?
    var applyHistory: [Bool?] = []
    var storedStandardHideWidgets: Bool?
    var storedStageHideWidgets: Bool?

    init(initial: Bool? = nil, standardHideWidgets: Bool? = false, stageHideWidgets: Bool? = false) {
        self.storedPreference = initial
        self.storedStandardHideWidgets = standardHideWidgets
        self.storedStageHideWidgets = stageHideWidgets
    }

    func readCreateDesktopPreference() -> Bool? {
        storedPreference
    }

    func applyCreateDesktopPreference(_ value: Bool?) throws {
        if failIcons { throw CocoaError(.fileWriteUnknown) }
        storedPreference = value
        applyHistory.append(value)
    }

    func readHideWidgetsPreferences() -> (standard: Bool?, stageManager: Bool?) {
        (storedStandardHideWidgets, storedStageHideWidgets)
    }

    func applyHideWidgetsPreferences(standard: Bool?, stageManager: Bool?) throws {
        storedStandardHideWidgets = standard
        storedStageHideWidgets = stageManager
    }
}

struct DesktopSuiteTests {
    // MARK: - 1. SpecialDayEngine Detection & Simulation

    @Test func specialDayBuiltInAndCalendarRecognition() {
        // Built-in Western holidays & Solstices
        let christmasEve = SpecialDayEngine.resolve(date: date(2026, 12, 24, 22))
        #expect(christmasEve.kind == .christmas)
        #expect(christmasEve.title == "Christmas Eve")

        let christmasDay = SpecialDayEngine.resolve(date: date(2026, 12, 25, 10))
        #expect(christmasDay.kind == .christmas)

        let newYearsEve = SpecialDayEngine.resolve(date: date(2026, 12, 31, 23))
        #expect(newYearsEve.kind == .newYear)

        let newYearsDay = SpecialDayEngine.resolve(date: date(2026, 1, 1, 9))
        #expect(newYearsDay.kind == .newYear)

        let winterSolstice = SpecialDayEngine.resolve(date: date(2026, 12, 21, 12))
        #expect(winterSolstice.kind == .solsticeOrEquinox)
        #expect(winterSolstice.title == "Winter Solstice")

        let summerSolstice = SpecialDayEngine.resolve(date: date(2026, 6, 21, 12))
        #expect(summerSolstice.kind == .solsticeOrEquinox)

        let valentine = SpecialDayEngine.resolve(date: date(2026, 2, 14, 18))
        #expect(valentine.kind == .valentine)

        // Ordinary dates return .none
        let ordinaryWinter = SpecialDayEngine.resolve(date: date(2026, 12, 22, 22))
        #expect(ordinaryWinter.kind == .none)
        let ordinarySpring = SpecialDayEngine.resolve(date: date(2026, 4, 15, 14))
        #expect(ordinarySpring.kind == .none)

        // Simulated read-only calendar events trigger personal special day
        let birthdayDate = date(2026, 4, 15, 18)
        let birthdayEvent = SpecialDayCalendarEvent(
            title: "Alice's Birthday Dinner",
            startDate: date(2026, 4, 15, 19),
            endDate: date(2026, 4, 15, 21)
        )
        let resolvedBirthday = SpecialDayEngine.resolve(
            date: birthdayDate,
            calendarEvents: [birthdayEvent],
            useCalendarEvents: true
        )
        #expect(resolvedBirthday.kind == .anniversary)
        #expect(resolvedBirthday.eventTitle == "Alice's Birthday Dinner")

        let anniversaryEvent = SpecialDayCalendarEvent(
            title: "结婚纪念日",
            startDate: date(2026, 8, 12, 0),
            endDate: date(2026, 8, 12, 23),
            isAllDay: true
        )
        let resolvedAnniversary = SpecialDayEngine.resolve(
            date: date(2026, 8, 12, 18),
            calendarEvents: [anniversaryEvent],
            useCalendarEvents: true
        )
        #expect(resolvedAnniversary.kind == .anniversary)

        // Disabled calendar toggle ignores personal events cleanly
        let disabledCalendar = SpecialDayEngine.resolve(
            date: birthdayDate,
            calendarEvents: [birthdayEvent],
            useCalendarEvents: false
        )
        #expect(disabledCalendar.kind == .none)

        // Custom date config structure
        let custom = CustomSpecialDate(title: "Studio Founding", month: 5, day: 18, isLunar: false, kind: .anniversary)
        let resolvedCustom = SpecialDayEngine.resolve(date: date(2026, 5, 18, 15), customDates: [custom])
        #expect(resolvedCustom.kind == .anniversary)
        #expect(resolvedCustom.title == "Studio Founding")

        // Preview simulation overrides any ordinary date
        let simulated = SpecialDayEngine.resolve(date: date(2026, 4, 15, 12), simulation: .christmas)
        #expect(simulated.kind == .christmas)
        #expect(simulated.isSimulated)
    }

    // MARK: - 2. Special Day Music Priority

    @Test func specialDayMusicPriorityPreservesWinterGymnopedie() {
        // Christmas Eve prioritizes The Nutcracker
        let xmasNight = AtmosphereState(date(2026, 12, 24, 22))
        #expect(xmasNight.specialDay.kind == .christmas)
        #expect(MusicSelectionEngine.track(for: xmasNight) == .nutcracker)

        // New Year's Eve prioritizes Ode to Joy
        let newYearNight = AtmosphereState(date(2026, 12, 31, 23))
        #expect(newYearNight.specialDay.kind == .newYear)
        #expect(MusicSelectionEngine.track(for: newYearNight) == .odeToJoy)

        // Personal special day on a winter night switches to Liebestraum
        let birthdayEvent = SpecialDayCalendarEvent(
            title: "My Birthday",
            startDate: date(2026, 1, 18, 0),
            endDate: date(2026, 1, 18, 23),
            isAllDay: true
        )
        let personalWinterNight = AtmosphereState(
            date(2026, 1, 18, 22),
            calendarEvents: [birthdayEvent]
        )
        #expect(personalWinterNight.specialDay.kind == .anniversary)
        #expect(MusicSelectionEngine.track(for: personalWinterNight) == .liebestraum)

        // Ordinary winter nights strictly retain Satie's Gymnopédie No. 1
        let ordinaryWinterNight = AtmosphereState(date(2026, 12, 22, 22))
        #expect(ordinaryWinterNight.specialDay.kind == .none)
        #expect(MusicSelectionEngine.track(for: ordinaryWinterNight) == .gymnopedie)

        let januaryNight = AtmosphereState(date(2026, 1, 18, 22))
        #expect(januaryNight.specialDay.kind == .none)
        #expect(MusicSelectionEngine.track(for: januaryNight) == .gymnopedie)
    }

    // MARK: - 3. Widget Coordinate Persistence & Clamping Across Screen Resolutions

    @Test func widgetCoordinatePersistenceAndResolutionClamping() {
        let suiteId = "solstice.widget.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteId)!
        defer { defaults.removePersistentDomain(forName: suiteId) }

        let store = WidgetLayoutStore(defaults: defaults)
        // Out-of-bounds values clamp cleanly to [0, 1]
        store.setPosition(NormalizedPoint(x: 1.85, y: -0.42), for: .clock)
        store.setPosition(NormalizedPoint(x: 0.96, y: 0.88), for: .weather)

        let reloaded = WidgetLayoutStore(defaults: defaults)
        #expect(reloaded.position(for: .clock) == NormalizedPoint(x: 1.0, y: 0.0))
        #expect(reloaded.position(for: .weather) == NormalizedPoint(x: 0.96, y: 0.88))

        // Transitioning from 5K display to compact 1280x720 display keeps every widget strictly on-screen
        let display5K = CGRect(x: 0, y: 0, width: 5120, height: 2880)
        let displayCompact = CGRect(x: 0, y: 0, width: 1280, height: 720)
        let margin: CGFloat = 18

        for kind in DesktopWidgetKind.allCases {
            let size = kind.preferredSize(shelfExpanded: kind == .desktopShelf)
            let saved = reloaded.position(for: kind)

            let origin5K = WidgetLayoutStore.clampedOrigin(for: saved, widgetSize: size, in: display5K, margin: margin)
            let rect5K = CGRect(origin: origin5K, size: size)
            #expect(rect5K.minX >= display5K.minX + margin)
            #expect(rect5K.maxX <= display5K.maxX - margin)
            #expect(rect5K.minY >= display5K.minY + margin)
            #expect(rect5K.maxY <= display5K.maxY - margin)

            let originCompact = WidgetLayoutStore.clampedOrigin(for: saved, widgetSize: size, in: displayCompact, margin: margin)
            let rectCompact = CGRect(origin: originCompact, size: size)
            #expect(rectCompact.minX >= displayCompact.minX + margin)
            #expect(rectCompact.maxX <= displayCompact.maxX - margin)
            #expect(rectCompact.minY >= displayCompact.minY + margin)
            #expect(rectCompact.maxY <= displayCompact.maxY - margin)
        }

        // Round-trip conversion & edge snap clamping
        let size = DesktopWidgetKind.weather.preferredSize()
        let snapped = WidgetLayoutStore.snappedOrigin(
            for: CGPoint(x: 24, y: 900),
            widgetSize: size,
            in: displayCompact,
            margin: margin,
            threshold: 12
        )
        #expect(snapped.x == margin)
        #expect(snapped.y <= displayCompact.maxY - size.height - margin)

        let backToNormalized = WidgetLayoutStore.normalizedPoint(for: snapped, widgetSize: size, in: displayCompact, margin: margin)
        #expect(abs(backToNormalized.x - 0.0) < 0.001)
        #expect(abs(backToNormalized.y - 1.0) < 0.001)

        // Obstacle avoidance: a widget placed over a top-left macOS native widget block is nudged cleanly clear
        let laptop = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let nativeWidgetBlock = CGRect(x: 8, y: 500, width: 360, height: 362)
        let clockSize = DesktopWidgetKind.clock.preferredSize()
        let collidedStart = CGPoint(x: 32, y: 700)
        let avoided = WidgetLayoutStore.avoidingObstacles(
            preferredOrigin: collidedStart,
            widgetSize: clockSize,
            in: laptop,
            obstacles: [nativeWidgetBlock],
            margin: margin,
            padding: 14
        )
        let avoidedRect = CGRect(origin: avoided, size: clockSize)
        #expect(!avoidedRect.intersects(nativeWidgetBlock))
        #expect(avoidedRect.minX >= laptop.minX + margin)
        #expect(avoidedRect.maxX <= laptop.maxX - margin)
        #expect(avoidedRect.minY >= laptop.minY + margin)
        #expect(avoidedRect.maxY <= laptop.maxY - margin)
    }

    // MARK: - 4. Weather Parser Fault Tolerance (Offline Mock Data)

    @Test func weatherParserHandlesValidAndMalformedPayloads() {
        let validJSON = """
        {
          "current": {
            "temperature_2m": 3.6,
            "apparent_temperature": 0.9,
            "weather_code": 71,
            "is_day": 0
          }
        }
        """.data(using: .utf8)!

        let snapshot = OpenMeteoParser.parseForecast(data: validJSON, locationName: "Zurich")
        #expect(snapshot != nil)
        #expect(snapshot?.temperatureC == 3.6)
        #expect(snapshot?.apparentTemperatureC == 0.9)
        #expect(snapshot?.weatherCode == 71)
        #expect(snapshot?.isDay == false)
        #expect(snapshot?.conditionDescription == "Snowfall")
        #expect(snapshot?.symbolName == "snowflake")

        // Missing optional fields fall back safely
        let partialJSON = """
        { "current": { "temperature_2m": 18.0 } }
        """.data(using: .utf8)!
        let partial = OpenMeteoParser.parseForecast(data: partialJSON, locationName: "Paris")
        #expect(partial != nil)
        #expect(partial?.apparentTemperatureC == 18.0)
        #expect(partial?.weatherCode == 0)

        // Malformed, empty, or missing-temperature payloads degrade cleanly to nil
        #expect(OpenMeteoParser.parseForecast(data: Data(), locationName: "Zurich") == nil)
        #expect(OpenMeteoParser.parseForecast(data: Data("{not json".utf8), locationName: "Zurich") == nil)
        #expect(OpenMeteoParser.parseForecast(data: Data("{}".utf8), locationName: "Zurich") == nil)
        #expect(OpenMeteoParser.parseForecast(data: Data("{\"current\":{}}".utf8), locationName: "Zurich") == nil)

        // Geocoding & coordinate parsing
        let geoJSON = """
        { "results": [{ "name": "Vienna", "country": "Austria", "latitude": 48.2082, "longitude": 16.3738 }] }
        """.data(using: .utf8)!
        let geo = OpenMeteoParser.parseGeocoding(data: geoJSON)
        #expect(geo?.name == "Vienna")
        #expect(abs((geo?.latitude ?? 0) - 48.2082) < 0.0001)
        #expect(OpenMeteoParser.parseGeocoding(data: Data("{\"results\":[]}".utf8)) == nil)

        let coords = OpenMeteoParser.parseCoordinateInput("47.3769, 8.5417")
        #expect(coords?.latitude == 47.3769)
        #expect(coords?.longitude == 8.5417)
        #expect(OpenMeteoParser.parseCoordinateInput("999, 10") == nil)
        #expect(OpenMeteoParser.parseCoordinateInput("Zurich") == nil)

        // Geocoding URL builder handles CJK and English city names cleanly
        let zhURL = OpenMeteoParser.geocodingURL(for: "成都")
        #expect(zhURL?.absoluteString.contains("language=zh") == true)
        let enURL = OpenMeteoParser.geocodingURL(for: "Zurich")
        #expect(enURL?.absoluteString.contains("language=en") == true)
        #expect(OpenMeteoParser.geocodingURL(for: "   ") == nil)
    }

    // MARK: - 5. Read-Only Desktop Indexer & Reversible Clean Desktop Mode

    @Test func desktopIndexerFiltersDSStoreAndNeverModifiesFiles() throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("solstice-desktop-test-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        let dsStore = tempDir.appendingPathComponent(".DS_Store")
        let hiddenDot = tempDir.appendingPathComponent(".secret")
        let docFile = tempDir.appendingPathComponent("Notes.md")
        let imgFile = tempDir.appendingPathComponent("Alpine.png")
        let subFolder = tempDir.appendingPathComponent("Projects", isDirectory: true)

        try Data("ds".utf8).write(to: dsStore)
        try Data("hidden".utf8).write(to: hiddenDot)
        try Data("# Solstice".utf8).write(to: docFile)
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: imgFile)
        try fm.createDirectory(at: subFolder, withIntermediateDirectories: true)

        let beforeSnapshot = Set(try fm.contentsOfDirectory(atPath: tempDir.path))
        let docContentBefore = try Data(contentsOf: docFile)

        let indexer = DesktopDirectoryIndexer(directoryURL: tempDir)
        let scanned = indexer.scan()
        let scannedNames = Set(scanned.map(\.name))

        #expect(!scannedNames.contains(".DS_Store"))
        #expect(!scannedNames.contains(".secret"))
        #expect(scannedNames.contains("Notes.md"))
        #expect(scannedNames.contains("Alpine.png"))
        #expect(scannedNames.contains("Projects"))
        #expect(scanned.count == 3)

        // Grouping by type categorizes folder, document, image properly
        let byType = DesktopDirectoryIndexer.group(scanned, by: .type)
        #expect(byType.map(\.id) == ["folder", "document", "image"])

        // Verify strictly read-only: files and contents are untouched
        let afterSnapshot = Set(try fm.contentsOfDirectory(atPath: tempDir.path))
        let docContentAfter = try Data(contentsOf: docFile)
        #expect(beforeSnapshot == afterSnapshot)
        #expect(docContentBefore == docContentAfter)
    }

    @MainActor @Test func desktopHygieneReversibleFinderToggle() async throws {
        let suiteId = "solstice.hygiene.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteId)!
        defer { defaults.removePersistentDomain(forName: suiteId) }

        let mockFinder = MockFinderController(initial: nil)
        let manager = DesktopHygieneManager(defaults: defaults, finderController: mockFinder)
        #expect(!manager.desktopIconsHidden)

        manager.setDesktopIconsHidden(true)
        for _ in 0..<40 where manager.busy {
            try await Task.sleep(for: .milliseconds(15))
        }
        #expect(manager.desktopIconsHidden)
        #expect(mockFinder.storedPreference == false)

        manager.restoreDesktopIcons()
        for _ in 0..<40 where manager.busy {
            try await Task.sleep(for: .milliseconds(15))
        }
        #expect(!manager.desktopIconsHidden)
        #expect(mockFinder.storedPreference == nil)

        // Full clean desktop hides BOTH native desktop icons and macOS native desktop widgets, then restores cleanly
        manager.setFullCleanDesktop(true)
        for _ in 0..<40 where manager.busy {
            try await Task.sleep(for: .milliseconds(15))
        }
        #expect(manager.isFullyCleanDesktop)
        #expect(mockFinder.storedPreference == false)
        #expect(mockFinder.storedStandardHideWidgets == true)
        #expect(mockFinder.storedStageHideWidgets == true)

        manager.setFullCleanDesktop(false)
        for _ in 0..<40 where manager.busy {
            try await Task.sleep(for: .milliseconds(15))
        }
        #expect(!manager.desktopIconsHidden)
        #expect(!manager.desktopWidgetsHidden)
        #expect(mockFinder.storedPreference == nil)
        #expect(mockFinder.storedStandardHideWidgets == false)
        #expect(mockFinder.storedStageHideWidgets == false)

        // Synchronous quit restoration restores BOTH icons and widgets immediately without needing async runloop turns
        manager.restoreOnQuit = true
        manager.setFullCleanDesktop(true)
        for _ in 0..<40 where manager.busy {
            try await Task.sleep(for: .milliseconds(15))
        }
        #expect(manager.isFullyCleanDesktop)
        let countBeforeQuit = mockFinder.applyHistory.count
        manager.restoreSynchronouslyIfNeededOnQuit()
        #expect(!manager.desktopIconsHidden)
        #expect(!manager.desktopWidgetsHidden)
        #expect(mockFinder.storedPreference == nil)
        #expect(mockFinder.storedStandardHideWidgets == false)
        #expect(mockFinder.storedStageHideWidgets == false)
        #expect(mockFinder.applyHistory.count == countBeforeQuit + 1)

        // Idempotent second quit restoration call does not double-trigger Finder restarts
        manager.restoreSynchronouslyIfNeededOnQuit()
        #expect(mockFinder.applyHistory.count == countBeforeQuit + 1)

        // When restoreOnQuit is disabled, quitting leaves desktop state untouched
        manager.restoreOnQuit = false
        manager.setFullCleanDesktop(true)
        for _ in 0..<40 where manager.busy {
            try await Task.sleep(for: .milliseconds(15))
        }
        manager.restoreSynchronouslyIfNeededOnQuit()
        #expect(mockFinder.storedPreference == false)
        #expect(mockFinder.storedStandardHideWidgets == true)
    }

    @MainActor @Test func failedRestorePreservesPriorStateForRetry() throws {
        let suite = "solstice.restore." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "solstice.desktopHygiene.hiddenBySolstice")
        defaults.set("unset", forKey: "solstice.desktopHygiene.priorCreateDesktop")
        let finder = MockFinderController(initial: false)
        let manager = DesktopHygieneManager(defaults: defaults, finderController: finder)
        finder.failIcons = true
        manager.restoreSynchronouslyIfNeededOnQuit()
        #expect(manager.hiddenBySolstice)
        #expect(manager.desktopIconsHidden)
        finder.failIcons = false
        manager.restoreSynchronouslyIfNeededOnQuit()
        #expect(!manager.hiddenBySolstice)
        #expect(finder.storedPreference == nil)
    }

    // MARK: - 5b. LaunchAgent Auto-Start & Moved-Bundle Self-Healing

    @Test func launchAgentStoreInstallsSelfHealsAndRemoves() throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("solstice-launchagent-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempDir) }

        let store = LaunchAgentStore(directory: tempDir)
        let initialApp = URL(fileURLWithPath: "/Users/example/Documents/wallpaper/Solstice.app")
        let movedApp = URL(fileURLWithPath: "/Users/example/Desktop/wallpaper/Solstice.app")

        #expect(!store.isInstalled)
        try store.install(bundleURL: initialApp)
        #expect(store.isInstalled)
        #expect(store.configuredBundlePath() == initialApp.path)

        // Unchanged path does not rewrite
        #expect(try store.syncPathIfInstalled(bundleURL: initialApp) == false)

        // Moving Solstice.app triggers automatic LaunchAgent path update
        #expect(try store.syncPathIfInstalled(bundleURL: movedApp) == true)
        #expect(store.configuredBundlePath() == movedApp.path)

        // Removing cleans up the LaunchAgent plist
        try store.remove()
        #expect(!store.isInstalled)
        #expect(store.configuredBundlePath() == nil)
    }

    // MARK: - 5c. Audio Preview Clearing Restores Live Special Day

    @MainActor @Test func audioPreviewClearingDoesNotStickOnSimulatedSpecialDay() async throws {
        let suiteId = "solstice.audio.preview.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteId)!
        defer { defaults.removePersistentDomain(forName: suiteId) }

        let lib = MusicLibrary(folder: FileManager.default.temporaryDirectory.appendingPathComponent(suiteId))
        let engine = AudioPlaybackEngine(
            defaults: defaults,
            library: lib,
            timing: MusicTiming(fade: 0.02, debounce: 0.02, pause: 0.01),
            clock: { date(2026, 12, 22, 22) }
        )
        engine.start(pinned: nil, suspended: false)
        #expect(engine.track == .gymnopedie)

        // Simulate Christmas in preview
        engine.preview(date(2026, 12, 22, 22), specialDay: SpecialDayEngine.simulated(.christmas))
        // Other tests can be compiling a Metal pipeline while the debounce runs.
        for _ in 0..<75 {
            if engine.track == .nutcracker { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(engine.track == .nutcracker)

        // Closing preview cleanly reverts to ordinary winter night Gymnopédie
        engine.preview(nil)
        #expect(engine.track == .gymnopedie)
    }

    // MARK: - 6. Special Day Visual Rendering & Adaptive Contrast

    @Test func specialDayRenderingDiffersFromOrdinaryAndAdaptsContrast() throws {
        let nightDate = date(2025, 12, 22, 23)
        let ordinary = AtmosphereState(nightDate)
        let christmas = AtmosphereState(nightDate, simulation: .christmas)
        let newYear = AtmosphereState(nightDate, simulation: .newYear)
        let anniversary = AtmosphereState(date(2025, 10, 6, 18), simulation: .anniversary)

        let renderer = SceneArtworkRenderer()
        let baseImg = try renderer.render(ordinary, width: 320, height: 180)
        let xmasImg = try renderer.render(christmas, width: 320, height: 180)
        let nyImg = try renderer.render(newYear, width: 320, height: 180)
        let annivImg = try renderer.render(anniversary, width: 320, height: 180)

        let baseData = try #require(baseImg.dataProvider?.data)
        let xmasData = try #require(xmasImg.dataProvider?.data)
        let nyData = try #require(nyImg.dataProvider?.data)
        #expect(!CFEqual(baseData, xmasData))
        #expect(!CFEqual(baseData, nyData))
        #expect(annivImg.width == 320 && annivImg.height == 180)

        // Adaptive contrast: bright midday prefers soft-ink dark foreground; night prefers ivory light
        let brightNoon = AtmosphereState(date(2025, 6, 21, 12))
        let deepNight = AtmosphereState(date(2025, 12, 21, 23))
        #expect(!brightNoon.prefersLightForeground)
        #expect(deepNight.prefersLightForeground)
        #expect(WidgetAdaptiveTheme(state: brightNoon).lightTextRatio < 0.25)
        #expect(WidgetAdaptiveTheme(state: deepNight).lightTextRatio > 0.75)
    }
}
