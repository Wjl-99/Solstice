import AppKit
import Combine
import SwiftUI

enum DesktopWidgetKind: String, CaseIterable, Identifiable, Codable {
    case clock
    case weather
    case calendar
    case desktopShelf

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clock: return "杂志时钟与日期"
        case .weather: return "大气天气"
        case .calendar: return "日历日程"
        case .desktopShelf: return "桌面文件抽屉"
        }
    }

    var subtitle: String {
        switch self {
        case .clock: return "Editorial Clock & Date"
        case .weather: return "Atmospheric Weather"
        case .calendar: return "Calendar Glance"
        case .desktopShelf: return "Desktop Shelf"
        }
    }

    var symbolName: String {
        switch self {
        case .clock: return "clock"
        case .weather: return "cloud.sun"
        case .calendar: return "calendar"
        case .desktopShelf: return "sidebar.right"
        }
    }

    func preferredSize(shelfExpanded: Bool = false) -> CGSize {
        switch self {
        case .clock:
            return CGSize(width: 286, height: 146)
        case .weather:
            return CGSize(width: 232, height: 108)
        case .calendar:
            return CGSize(width: 268, height: 158)
        case .desktopShelf:
            return shelfExpanded ? CGSize(width: 288, height: 356) : CGSize(width: 112, height: 42)
        }
    }

    var defaultNormalizedPoint: NormalizedPoint {
        switch self {
        case .clock:
            // Open upper sky to the right of macOS's default top-left native widget column.
            return NormalizedPoint(x: 0.36, y: 0.94)
        case .weather:
            return NormalizedPoint(x: 0.985, y: 0.94)
        case .calendar:
            // Neatly stacked on the right column beneath Weather.
            return NormalizedPoint(x: 0.985, y: 0.69)
        case .desktopShelf:
            return NormalizedPoint(x: 1.0, y: 0.42)
        }
    }
}

struct NormalizedPoint: Codable, Equatable {
    var x: Double
    var y: Double

    init(x: Double, y: Double) {
        self.x = Self.clamp01(x)
        self.y = Self.clamp01(y)
    }

    static func clamp01(_ value: Double) -> Double {
        guard value.isFinite else { return 0.5 }
        return min(1.0, max(0.0, value))
    }
}

/// Persists desktop widget positions as normalized screen-relative coordinates and clamps
/// them cleanly into any display resolution so widgets never escape screen bounds.
struct WidgetLayoutStore {
    let defaults: UserDefaults
    private let keyPrefix: String

    init(defaults: UserDefaults = .standard, keyPrefix: String = "solstice.widget.pos.") {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
    }

    func hasCustomPosition(for kind: DesktopWidgetKind) -> Bool {
        defaults.data(forKey: keyPrefix + kind.rawValue) != nil
    }

    func position(for kind: DesktopWidgetKind) -> NormalizedPoint {
        let key = keyPrefix + kind.rawValue
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(NormalizedPoint.self, from: data) else {
            return kind.defaultNormalizedPoint
        }
        return NormalizedPoint(x: decoded.x, y: decoded.y)
    }

    func setPosition(_ point: NormalizedPoint, for kind: DesktopWidgetKind) {
        let clamped = NormalizedPoint(x: point.x, y: point.y)
        if let encoded = try? JSONEncoder().encode(clamped) {
            defaults.set(encoded, forKey: keyPrefix + kind.rawValue)
        }
    }

    func resetAll() {
        for kind in DesktopWidgetKind.allCases {
            defaults.removeObject(forKey: keyPrefix + kind.rawValue)
        }
    }

    /// Converts a normalized `[0, 1]` point to a concrete AppKit screen origin,
    /// guaranteeing the widget stays strictly within `screenFrame` inset by `margin`.
    static func clampedOrigin(
        for normalized: NormalizedPoint,
        widgetSize: CGSize,
        in screenFrame: CGRect,
        margin: CGFloat = 18
    ) -> CGPoint {
        let safeX = NormalizedPoint.clamp01(normalized.x)
        let safeY = NormalizedPoint.clamp01(normalized.y)
        let minX = screenFrame.minX + margin
        let maxX = max(minX, screenFrame.maxX - widgetSize.width - margin)
        let minY = screenFrame.minY + margin
        let maxY = max(minY, screenFrame.maxY - widgetSize.height - margin)
        let x = minX + (maxX - minX) * CGFloat(safeX)
        let y = minY + (maxY - minY) * CGFloat(safeY)
        return CGPoint(
            x: min(maxX, max(minX, x.rounded())),
            y: min(maxY, max(minY, y.rounded()))
        )
    }

    /// Converts a concrete AppKit screen origin back into clamped `[0, 1]` screen-relative coordinates.
    static func normalizedPoint(
        for origin: CGPoint,
        widgetSize: CGSize,
        in screenFrame: CGRect,
        margin: CGFloat = 18
    ) -> NormalizedPoint {
        let minX = screenFrame.minX + margin
        let maxX = max(minX, screenFrame.maxX - widgetSize.width - margin)
        let minY = screenFrame.minY + margin
        let maxY = max(minY, screenFrame.maxY - widgetSize.height - margin)
        let spanX = maxX - minX
        let spanY = maxY - minY
        let nx = spanX > 0.5 ? Double((origin.x - minX) / spanX) : 0.5
        let ny = spanY > 0.5 ? Double((origin.y - minY) / spanY) : 0.5
        return NormalizedPoint(x: nx, y: ny)
    }

    /// Applies gentle magnetic snapping to screen edges, centerlines, and sibling widgets.
    static func snappedOrigin(
        for rawOrigin: CGPoint,
        widgetSize: CGSize,
        in screenFrame: CGRect,
        siblingFrames: [CGRect] = [],
        margin: CGFloat = 18,
        threshold: CGFloat = 12
    ) -> CGPoint {
        let minX = screenFrame.minX + margin
        let maxX = max(minX, screenFrame.maxX - widgetSize.width - margin)
        let minY = screenFrame.minY + margin
        let maxY = max(minY, screenFrame.maxY - widgetSize.height - margin)

        var x = min(maxX, max(minX, rawOrigin.x))
        var y = min(maxY, max(minY, rawOrigin.y))

        var xGuides: [CGFloat] = [minX, maxX, screenFrame.midX - widgetSize.width / 2]
        var yGuides: [CGFloat] = [minY, maxY, screenFrame.midY - widgetSize.height / 2]

        for sibling in siblingFrames {
            xGuides.append(sibling.minX)
            xGuides.append(sibling.maxX - widgetSize.width)
            yGuides.append(sibling.minY)
            yGuides.append(sibling.maxY - widgetSize.height)
        }

        if let nearestX = xGuides.min(by: { abs($0 - x) < abs($1 - x) }), abs(nearestX - x) <= threshold {
            x = min(maxX, max(minX, nearestX))
        }
        if let nearestY = yGuides.min(by: { abs($0 - y) < abs($1 - y) }), abs(nearestY - y) <= threshold {
            y = min(maxY, max(minY, nearestY))
        }

        return CGPoint(x: x.rounded(), y: y.rounded())
    }

    /// Nudges a preferred origin away from occupied obstacle frames (e.g., macOS native desktop widgets
    /// or sibling Solstice widgets) while staying strictly clamped within `screenFrame`.
    static func avoidingObstacles(
        preferredOrigin: CGPoint,
        widgetSize: CGSize,
        in screenFrame: CGRect,
        obstacles: [CGRect],
        margin: CGFloat = 18,
        padding: CGFloat = 14
    ) -> CGPoint {
        let minX = screenFrame.minX + margin
        let maxX = max(minX, screenFrame.maxX - widgetSize.width - margin)
        let minY = screenFrame.minY + margin
        let maxY = max(minY, screenFrame.maxY - widgetSize.height - margin)

        func clamp(_ pt: CGPoint) -> CGPoint {
            CGPoint(
                x: min(maxX, max(minX, pt.x.rounded())),
                y: min(maxY, max(minY, pt.y.rounded()))
            )
        }

        let paddedObstacles = obstacles.map { $0.insetBy(dx: -padding, dy: -padding) }
        func overlaps(_ origin: CGPoint) -> Bool {
            let rect = CGRect(origin: origin, size: widgetSize)
            return paddedObstacles.contains { $0.intersects(rect) }
        }

        let initial = clamp(preferredOrigin)
        if !overlaps(initial) { return initial }

        var candidates: [CGPoint] = []
        for obs in paddedObstacles {
            candidates.append(clamp(CGPoint(x: obs.maxX + 2, y: initial.y)))
            candidates.append(clamp(CGPoint(x: initial.x, y: obs.minY - widgetSize.height - 2)))
            candidates.append(clamp(CGPoint(x: obs.minX - widgetSize.width - 2, y: initial.y)))
            candidates.append(clamp(CGPoint(x: initial.x, y: obs.maxY + 2)))
        }
        // Fallback open-sky & lakeside anchors
        candidates.append(contentsOf: [
            clampedOrigin(for: NormalizedPoint(x: 0.38, y: 0.94), widgetSize: widgetSize, in: screenFrame, margin: margin),
            clampedOrigin(for: NormalizedPoint(x: 0.985, y: 0.94), widgetSize: widgetSize, in: screenFrame, margin: margin),
            clampedOrigin(for: NormalizedPoint(x: 0.985, y: 0.68), widgetSize: widgetSize, in: screenFrame, margin: margin),
            clampedOrigin(for: NormalizedPoint(x: 0.025, y: 0.08), widgetSize: widgetSize, in: screenFrame, margin: margin),
            clampedOrigin(for: NormalizedPoint(x: 0.985, y: 0.08), widgetSize: widgetSize, in: screenFrame, margin: margin)
        ])

        let clear = candidates.filter { !overlaps($0) }
        if let nearest = clear.min(by: {
            hypot($0.x - initial.x, $0.y - initial.y) < hypot($1.x - initial.x, $1.y - initial.y)
        }) {
            return nearest
        }
        return initial
    }
}

// MARK: - Adaptive Contrast Theme

struct WidgetAdaptiveTheme: Equatable {
    let luminance: Double
    let isDarkBackdrop: Bool

    init(state: AtmosphereState) {
        self.luminance = state.backdropLuminance
        self.isDarkBackdrop = state.prefersLightForeground
    }

    /// Smooth blend factor: 0 = soft ink dark text (bright daylight), 1 = warm ivory light text (dusk/night)
    var lightTextRatio: Double {
        let clamped = min(1.0, max(0.0, (0.58 - luminance) / 0.24))
        return clamped * clamped * (3.0 - 2.0 * clamped)
    }

    private func mixColor(_ dark: RGB, _ light: RGB, t: Double) -> Color {
        let mixed = dark.mix(light, t)
        return Color(red: mixed.r, green: mixed.g, blue: mixed.b)
    }

    var primaryText: Color {
        mixColor(RGB(0x18212C), RGB(0xF6F2EA), t: lightTextRatio)
    }

    var secondaryText: Color {
        mixColor(RGB(0x364352), RGB(0xD8D3C8), t: lightTextRatio)
    }

    var tertiaryText: Color {
        mixColor(RGB(0x526172), RGB(0xABA69B), t: lightTextRatio)
    }

    var cardFill: Color {
        isDarkBackdrop
            ? Color(red: 0.08, green: 0.11, blue: 0.17).opacity(0.32)
            : Color(red: 0.98, green: 0.97, blue: 0.95).opacity(0.34)
    }

    var elevatedFill: Color {
        isDarkBackdrop
            ? Color(red: 0.10, green: 0.14, blue: 0.21).opacity(0.54)
            : Color(red: 0.99, green: 0.98, blue: 0.96).opacity(0.58)
    }

    var hairlineStroke: Color {
        isDarkBackdrop
            ? Color.white.opacity(0.16)
            : Color(red: 0.12, green: 0.16, blue: 0.22).opacity(0.16)
    }

    var accentGold: Color {
        isDarkBackdrop
            ? Color(red: 0.96, green: 0.82, blue: 0.56)
            : Color(red: 0.63, green: 0.43, blue: 0.19)
    }
}

// MARK: - Open-Meteo Atmospheric Weather

struct WeatherSnapshot: Codable, Equatable {
    let temperatureC: Double
    let apparentTemperatureC: Double
    let weatherCode: Int
    let isDay: Bool
    let locationName: String
    let fetchedAt: Date

    var conditionDescription: String {
        OpenMeteoParser.describe(weatherCode: weatherCode, isDay: isDay).condition
    }

    var symbolName: String {
        OpenMeteoParser.describe(weatherCode: weatherCode, isDay: isDay).symbol
    }
}

enum OpenMeteoParser {
    private struct ForecastPayload: Decodable {
        struct Current: Decodable {
            let temperature_2m: Double?
            let apparent_temperature: Double?
            let weather_code: Int?
            let is_day: Int?
        }
        let current: Current?
    }

    private struct GeocodingPayload: Decodable {
        struct ResultItem: Decodable {
            let name: String
            let country: String?
            let latitude: Double
            let longitude: Double
        }
        let results: [ResultItem]?
    }

    static func parseForecast(data: Data, locationName: String, fetchedAt: Date = Date()) -> WeatherSnapshot? {
        guard !data.isEmpty,
              let payload = try? JSONDecoder().decode(ForecastPayload.self, from: data),
              let current = payload.current,
              let temp = current.temperature_2m,
              temp.isFinite else {
            return nil
        }
        let apparent = current.apparent_temperature.flatMap { $0.isFinite ? $0 : nil } ?? temp
        let code = current.weather_code ?? 0
        let isDay = (current.is_day ?? 1) != 0
        return WeatherSnapshot(
            temperatureC: temp,
            apparentTemperatureC: apparent,
            weatherCode: code,
            isDay: isDay,
            locationName: locationName,
            fetchedAt: fetchedAt
        )
    }

    static func parseGeocoding(data: Data) -> (name: String, latitude: Double, longitude: Double)? {
        guard !data.isEmpty,
              let payload = try? JSONDecoder().decode(GeocodingPayload.self, from: data),
              let first = payload.results?.first,
              first.latitude.isFinite, first.longitude.isFinite else {
            return nil
        }
        return (first.name, first.latitude, first.longitude)
    }

    static func parseCoordinateInput(_ input: String) -> (latitude: Double, longitude: Double)? {
        let parts = input.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard parts.count == 2,
              let lat = Double(parts[0]), let lon = Double(parts[1]),
              (-90.0...90.0).contains(lat), (-180.0...180.0).contains(lon) else {
            return nil
        }
        return (lat, lon)
    }

    static func geocodingURL(for query: String) -> URL? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let containsCJK = trimmed.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        components?.queryItems = [
            URLQueryItem(name: "name", value: trimmed),
            URLQueryItem(name: "count", value: "1"),
            URLQueryItem(name: "language", value: containsCJK ? "zh" : "en"),
            URLQueryItem(name: "format", value: "json")
        ]
        return components?.url
    }

    static func describe(weatherCode: Int, isDay: Bool) -> (condition: String, symbol: String) {
        switch weatherCode {
        case 0:
            return ("Clear Sky", isDay ? "sun.max" : "moon.stars")
        case 1, 2:
            return ("Partly Cloudy", isDay ? "cloud.sun" : "cloud.moon")
        case 3:
            return ("Overcast", "cloud")
        case 45, 48:
            return ("Mist & Fog", "cloud.fog")
        case 51, 53, 55, 56, 57:
            return ("Light Drizzle", "cloud.drizzle")
        case 61, 63, 65, 66, 67:
            return ("Rain", "cloud.rain")
        case 71, 73, 75, 77, 85, 86:
            return ("Snowfall", "snowflake")
        case 80, 81, 82:
            return ("Passing Showers", "cloud.heavyrain")
        case 95, 96, 99:
            return ("Thunderstorm", "cloud.bolt.rain")
        default:
            return ("Calm Skies", isDay ? "sun.horizon" : "moon")
        }
    }
}

@MainActor
final class WeatherService: ObservableObject {
    @Published var query: String {
        didSet { defaults.set(query, forKey: Self.queryKey) }
    }
    @Published private(set) var snapshot: WeatherSnapshot?
    @Published private(set) var loading: Bool = false
    @Published private(set) var isOffline: Bool = false

    private let defaults: UserDefaults
    private let session: URLSession
    private var timer: AnyCancellable?
    private var activeTask: Task<Void, Never>?

    private static let queryKey = "solstice.weather.query"
    private static let cacheKey = "solstice.weather.cache"
    private static let defaultLocation = ("Zurich", 47.3769, 8.5417)

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let sessionConfig = URLSessionConfiguration.ephemeral
        sessionConfig.timeoutIntervalForRequest = 8
        sessionConfig.timeoutIntervalForResource = 10
        self.session = URLSession(configuration: sessionConfig)
        self.query = defaults.string(forKey: Self.queryKey) ?? Self.defaultLocation.0
        if let cached = defaults.data(forKey: Self.cacheKey),
           let decoded = try? JSONDecoder().decode(WeatherSnapshot.self, from: cached) {
            self.snapshot = decoded
        }
    }

    deinit {
        session.invalidateAndCancel()
    }

    func start() {
        guard timer == nil else { return }
        refresh()
        timer = Timer.publish(every: 1800, tolerance: 120, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.refresh() }
    }

    func stop() {
        timer = nil
        activeTask?.cancel()
        activeTask = nil
    }

    func refresh() {
        activeTask?.cancel()
        let rawQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetQuery = rawQuery.isEmpty ? Self.defaultLocation.0 : rawQuery
        loading = true

        let session = self.session
        activeTask = Task { [weak self] in
            defer {
                Task { @MainActor [weak self] in
                    self?.loading = false
                }
            }

            let resolved: (name: String, lat: Double, lon: Double)
            if let coords = OpenMeteoParser.parseCoordinateInput(targetQuery) {
                resolved = (String(format: "%.2f, %.2f", coords.latitude, coords.longitude), coords.latitude, coords.longitude)
            } else if targetQuery.lowercased() == Self.defaultLocation.0.lowercased() {
                resolved = Self.defaultLocation
            } else if let geoURL = OpenMeteoParser.geocodingURL(for: targetQuery),
                      let (geoData, _) = try? await session.data(from: geoURL),
                      let geo = OpenMeteoParser.parseGeocoding(data: geoData) {
                resolved = (geo.name, geo.latitude, geo.longitude)
            } else {
                await MainActor.run { [weak self] in
                    self?.isOffline = true
                }
                return
            }

            let urlString = String(
                format: "https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f&current=temperature_2m,apparent_temperature,weather_code,is_day&timezone=auto",
                resolved.lat,
                resolved.lon
            )
            guard let forecastURL = URL(string: urlString),
                  let (data, _) = try? await session.data(from: forecastURL),
                  let parsed = OpenMeteoParser.parseForecast(data: data, locationName: resolved.name) else {
                await MainActor.run { [weak self] in
                    self?.isOffline = true
                }
                return
            }

            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.snapshot = parsed
                self.isOffline = false
                if let encoded = try? JSONEncoder().encode(parsed) {
                    self.defaults.set(encoded, forKey: Self.cacheKey)
                }
            }
        }
    }
}

// MARK: - Transparent Borderless Desktop Layer Window

private final class WidgetDesktopWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class DesktopWidgetManager: ObservableObject {
    @Published var enabledWidgets: Set<DesktopWidgetKind> {
        didSet {
            saveEnabledWidgets()
            if started { syncWindows() }
        }
    }
    @Published var layoutLocked: Bool {
        didSet {
            defaults.set(layoutLocked, forKey: Self.layoutLockedKey)
        }
    }
    @Published var interactionFXEnabled: Bool {
        didSet {
            defaults.set(interactionFXEnabled, forKey: Self.fxEnabledKey)
        }
    }
    @Published var shelfExpanded: Bool = false {
        didSet {
            guard oldValue != shelfExpanded else { return }
            hygiene.setShelfOpen(shelfExpanded)
            updateWindowFrame(for: .desktopShelf, animated: true)
        }
    }
    @Published private(set) var atmosphere: AtmosphereState
    @Published private(set) var currentDate: Date

    let layoutStore: WidgetLayoutStore
    let hygiene: DesktopHygieneManager
    let weather: WeatherService
    let calendar: CalendarAccessManager
    let music: AudioPlaybackEngine

    private let defaults: UserDefaults
    private var windows: [DesktopWidgetKind: NSWindow] = [:]
    private var screenObserver: AnyCancellable?
    private var clockTimer: AnyCancellable?
    private var started = false
    private var isPinned = false
    private var dragOrigins: [DesktopWidgetKind: CGPoint] = [:]
    var atmosphereProvider: ((Date) -> AtmosphereState)?

    private static let enabledKey = "solstice.widgets.enabled"
    private static let layoutLockedKey = "solstice.widgets.layoutLocked"
    private static let fxEnabledKey = "solstice.widgets.interactionFX"

    init(
        defaults: UserDefaults = .standard,
        hygiene: DesktopHygieneManager,
        weather: WeatherService,
        calendar: CalendarAccessManager,
        music: AudioPlaybackEngine
    ) {
        self.defaults = defaults
        self.layoutStore = WidgetLayoutStore(defaults: defaults)
        self.hygiene = hygiene
        self.weather = weather
        self.calendar = calendar
        self.music = music

        let now = Date()
        self.currentDate = now
        self.atmosphere = AtmosphereState(now)

        if let stored = defaults.array(forKey: Self.enabledKey) as? [String] {
            self.enabledWidgets = Set(stored.compactMap(DesktopWidgetKind.init(rawValue:)))
        } else {
            self.enabledWidgets = Set(DesktopWidgetKind.allCases)
        }
        self.layoutLocked = defaults.object(forKey: Self.layoutLockedKey) as? Bool ?? true
        self.interactionFXEnabled = defaults.object(forKey: Self.fxEnabledKey) as? Bool ?? true
    }

    func start(initialDate: Date, initialState: AtmosphereState, isPinned: Bool = false) {
        guard !started else { return }
        started = true
        self.isPinned = isPinned
        currentDate = initialDate
        atmosphere = initialState

        if enabledWidgets.contains(.weather) {
            weather.start()
        }
        calendar.refreshEventsIfAuthorized(for: initialDate)

        screenObserver = NotificationCenter.default
            .publisher(for: NSApplication.didChangeScreenParametersNotification)
            .debounce(for: .milliseconds(250), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncWindows()
            }

        clockTimer = Timer.publish(every: 15, tolerance: 3, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self, !self.isPinned else { return }
                let now = Date()
                self.currentDate = now
                self.atmosphere = self.atmosphereProvider?(now) ?? AtmosphereState(now)
            }

        syncWindows()
    }

    func updateAtmosphere(date: Date, state: AtmosphereState, isPinned: Bool = false) {
        self.isPinned = isPinned
        currentDate = date
        atmosphere = state
    }

    func isEnabled(_ kind: DesktopWidgetKind) -> Bool {
        enabledWidgets.contains(kind)
    }

    func setEnabled(_ kind: DesktopWidgetKind, _ enabled: Bool) {
        if enabled {
            enabledWidgets.insert(kind)
            if kind == .weather { weather.start() }
            if kind == .calendar { calendar.refreshEventsIfAuthorized(for: currentDate) }
        } else {
            if kind == .desktopShelf { shelfExpanded = false }
            enabledWidgets.remove(kind)
            if kind == .weather { weather.stop() }
        }
    }

    func resetLayout() {
        layoutStore.resetAll()
        repositionAllWindows()
    }

    func stopAll() {
        started = false
        shelfExpanded = false
        screenObserver = nil
        clockTimer = nil
        weather.stop()
        for window in windows.values {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        windows.removeAll()
    }

    // MARK: - Window Management & Free Drag Alignment

    private var targetScreenFrame: CGRect {
        (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
    }

    /// Detects on-screen macOS native desktop widgets (language-independent via desktop-widget window layer)
    /// and converts their CoreGraphics bounds into AppKit screen coordinates.
    private func systemDesktopWidgetFrames() -> [CGRect] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]],
              let primaryScreenHeight = NSScreen.screens.first?.frame.maxY else {
            return []
        }
        let iconLevel = Int(CGWindowLevelForKey(.desktopIconWindow))
        let myPID = Int(ProcessInfo.processInfo.processIdentifier)
        let screenArea = targetScreenFrame.width * targetScreenFrame.height

        var rects: [CGRect] = []
        for entry in list {
            guard let layer = entry[kCGWindowLayer as String] as? Int,
                  layer >= iconLevel && layer <= iconLevel + 4,
                  let pid = entry[kCGWindowOwnerPID as String] as? Int,
                  pid != myPID,
                  let boundsDict = entry[kCGWindowBounds as String] as? [String: Any],
                  let cgRect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else {
                continue
            }
            let owner = (entry[kCGWindowOwnerName as String] as? String) ?? ""
            if owner == "Window Server" || owner == "Dock" || owner == "Finder" { continue }
            let area = cgRect.width * cgRect.height
            guard cgRect.width >= 40, cgRect.height >= 40, area < screenArea * 0.65 else { continue }
            // Convert CG top-left coordinates to AppKit bottom-left coordinates.
            let appKitY = primaryScreenHeight - cgRect.origin.y - cgRect.height
            let appKitRect = CGRect(x: cgRect.origin.x, y: appKitY, width: cgRect.width, height: cgRect.height)
            if appKitRect.intersects(targetScreenFrame) {
                rects.append(appKitRect)
            }
        }
        return rects
    }

    private func resolvedOrigin(for kind: DesktopWidgetKind, size: CGSize) -> CGPoint {
        let base = WidgetLayoutStore.clampedOrigin(
            for: layoutStore.position(for: kind),
            widgetSize: size,
            in: targetScreenFrame
        )
        // Respect explicit user drag positions; for default placements, automatically avoid macOS native widgets
        // and already-placed Solstice widgets.
        guard !layoutStore.hasCustomPosition(for: kind) else { return base }
        var obstacles = systemDesktopWidgetFrames()
        for (otherKind, otherWindow) in windows where otherKind != kind {
            obstacles.append(otherWindow.frame)
        }
        return WidgetLayoutStore.avoidingObstacles(
            preferredOrigin: base,
            widgetSize: size,
            in: targetScreenFrame,
            obstacles: obstacles
        )
    }

    private func syncWindows() {
        guard !NSScreen.screens.isEmpty else { return }
        for kind in DesktopWidgetKind.allCases {
            if enabledWidgets.contains(kind) {
                if windows[kind] == nil {
                    createWindow(for: kind)
                } else {
                    updateWindowFrame(for: kind, animated: false)
                }
            } else if let existing = windows.removeValue(forKey: kind) {
                existing.orderOut(nil)
                existing.contentView = nil
                existing.close()
            }
        }
    }

    private func createWindow(for kind: DesktopWidgetKind) {
        let size = kind.preferredSize(shelfExpanded: kind == .desktopShelf && shelfExpanded)
        let origin = resolvedOrigin(for: kind, size: size)
        let frame = CGRect(origin: origin, size: size)
        let window = WidgetDesktopWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.setFrame(frame, display: false)
        // Sit on the desktop icon layer: always behind normal app windows, above live wallpaper,
        // and tightly bounded to the widget card so empty desktop areas remain 100% pass-through.
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = false

        let host = NSHostingView(rootView: DesktopWidgetHostView(kind: kind, manager: self))
        host.sizingOptions = []
        host.frame = CGRect(origin: .zero, size: size)
        host.autoresizingMask = [.width, .height]
        window.contentView = host
        window.orderFrontRegardless()
        windows[kind] = window
    }

    private func updateWindowFrame(for kind: DesktopWidgetKind, animated: Bool) {
        guard let window = windows[kind] else { return }
        let size = kind.preferredSize(shelfExpanded: kind == .desktopShelf && shelfExpanded)
        let origin = resolvedOrigin(for: kind, size: size)
        let nextFrame = CGRect(origin: origin, size: size)
        window.setFrame(nextFrame, display: true, animate: animated)
    }

    func repositionAllWindows() {
        for kind in windows.keys {
            updateWindowFrame(for: kind, animated: false)
        }
    }

    func handleDragChanged(for kind: DesktopWidgetKind, translation: CGSize) {
        guard !layoutLocked, let window = windows[kind] else { return }
        let startOrigin: CGPoint
        if let cached = dragOrigins[kind] {
            startOrigin = cached
        } else {
            startOrigin = window.frame.origin
            dragOrigins[kind] = startOrigin
        }
        // SwiftUI DragGesture translation has +Y downward, while AppKit window origin has +Y upward.
        let rawOrigin = CGPoint(
            x: startOrigin.x + translation.width,
            y: startOrigin.y - translation.height
        )
        let siblings = windows.compactMap { (otherKind, otherWindow) -> CGRect? in
            otherKind == kind ? nil : otherWindow.frame
        }
        let snapped = WidgetLayoutStore.snappedOrigin(
            for: rawOrigin,
            widgetSize: window.frame.size,
            in: targetScreenFrame,
            siblingFrames: siblings
        )
        window.setFrameOrigin(snapped)
    }

    func handleDragEnded(for kind: DesktopWidgetKind) {
        defer { dragOrigins.removeValue(forKey: kind) }
        guard !layoutLocked, let window = windows[kind] else { return }
        let normalized = WidgetLayoutStore.normalizedPoint(
            for: window.frame.origin,
            widgetSize: window.frame.size,
            in: targetScreenFrame
        )
        layoutStore.setPosition(normalized, for: kind)
    }

    private func saveEnabledWidgets() {
        defaults.set(enabledWidgets.map(\.rawValue), forKey: Self.enabledKey)
    }
}
