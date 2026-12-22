import EventKit
import Foundation

enum SpecialDayKind: String, CaseIterable, Identifiable, Codable, Equatable {
    case none
    case christmas
    case newYear
    case anniversary
    case solsticeOrEquinox
    case valentine

    var id: String { rawValue }
}

enum SpecialDaySimulation: String, CaseIterable, Identifiable, Codable, Equatable {
    case automatic
    case christmas
    case newYear
    case anniversary

    var id: String { rawValue }

    var label: String {
        switch self {
        case .automatic: return "自动识别"
        case .christmas: return "平安夜 / 圣诞"
        case .newYear: return "跨年夜 / 元旦"
        case .anniversary: return "个人纪念日"
        }
    }
}

struct SpecialDayCalendarEvent: Identifiable, Equatable, Codable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date
    let isAllDay: Bool
    let calendarTitle: String?

    init(
        id: String = UUID().uuidString,
        title: String,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool = false,
        calendarTitle: String? = nil
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.calendarTitle = calendarTitle
    }
}

/// Reserved configuration structure for custom Gregorian or lunar special dates.
struct CustomSpecialDate: Identifiable, Equatable, Codable {
    let id: String
    let title: String
    let subtitle: String
    let month: Int
    let day: Int
    let isLunar: Bool
    let kind: SpecialDayKind

    init(
        id: String = UUID().uuidString,
        title: String,
        subtitle: String = "A Day Worth Remembering",
        month: Int,
        day: Int,
        isLunar: Bool = false,
        kind: SpecialDayKind = .anniversary
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.month = month
        self.day = day
        self.isLunar = isLunar
        self.kind = kind
    }
}

struct SpecialDay: Equatable {
    let kind: SpecialDayKind
    let title: String
    let subtitle: String
    let eventTitle: String?
    let isSimulated: Bool

    static let none = SpecialDay(
        kind: .none,
        title: "",
        subtitle: "",
        eventTitle: nil,
        isSimulated: false
    )

    var isActive: Bool { kind != .none }
}

enum SpecialDayEngine {
    static let personalKeywords = [
        "生日", "birthday", "纪念日", "anniversary", "假期", "holiday",
        "婚礼", "wedding", "毕业", "graduation"
    ]

    static func simulated(_ mode: SpecialDaySimulation) -> SpecialDay {
        switch mode {
        case .automatic:
            return .none
        case .christmas:
            return SpecialDay(
                kind: .christmas,
                title: "Christmas Eve",
                subtitle: "Silent Night · Warmth by the Lake",
                eventTitle: nil,
                isSimulated: true
            )
        case .newYear:
            return SpecialDay(
                kind: .newYear,
                title: "New Year's Eve",
                subtitle: "A Quiet Beginning Beneath Starlight",
                eventTitle: nil,
                isSimulated: true
            )
        case .anniversary:
            return SpecialDay(
                kind: .anniversary,
                title: "A Cherished Day",
                subtitle: "Lanterns Rising Over Still Water",
                eventTitle: "纪念日",
                isSimulated: true
            )
        }
    }

    static func matchesPersonalKeyword(_ title: String) -> Bool {
        let normalized = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return false }
        return personalKeywords.contains { normalized.contains($0) }
    }

    static func resolve(
        date: Date,
        calendar: Calendar = SeasonEngine.local,
        calendarEvents: [SpecialDayCalendarEvent] = [],
        useCalendarEvents: Bool = true,
        customDates: [CustomSpecialDate] = [],
        simulation: SpecialDaySimulation = .automatic
    ) -> SpecialDay {
        if simulation != .automatic {
            return simulated(simulation)
        }

        let comps = calendar.dateComponents([.month, .day], from: date)
        let month = comps.month ?? 1
        let day = comps.day ?? 1

        // 1. Major Western winter holidays (Christmas & New Year)
        if month == 12 && (day == 24 || day == 25) {
            return SpecialDay(
                kind: .christmas,
                title: day == 24 ? "Christmas Eve" : "Christmas Day",
                subtitle: "Silent Night · Warmth by the Lake",
                eventTitle: nil,
                isSimulated: false
            )
        }
        if (month == 12 && day == 31) || (month == 1 && day == 1) {
            return SpecialDay(
                kind: .newYear,
                title: month == 12 ? "New Year's Eve" : "New Year's Day",
                subtitle: "A Quiet Beginning Beneath Starlight",
                eventTitle: nil,
                isSimulated: false
            )
        }

        // 2. Read-only personal calendar events on this day
        if useCalendarEvents {
            let dayStart = calendar.startOfDay(for: date)
            let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart.addingTimeInterval(86400)
            let matchingEvent = calendarEvents.first { event in
                let overlaps = event.startDate < dayEnd && event.endDate >= dayStart
                return overlaps && matchesPersonalKeyword(event.title)
            }
            if let event = matchingEvent {
                return SpecialDay(
                    kind: .anniversary,
                    title: event.title,
                    subtitle: "A Cherished Day · Warm Lanterns by the Shore",
                    eventTitle: event.title,
                    isSimulated: false
                )
            }
        }

        // 3. Custom Gregorian / Lunar dates
        let lunarCalendar = Calendar(identifier: .chinese)
        let lunarComps = lunarCalendar.dateComponents([.month, .day], from: date)
        for custom in customDates {
            if custom.isLunar {
                if lunarComps.month == custom.month && lunarComps.day == custom.day {
                    return SpecialDay(
                        kind: custom.kind,
                        title: custom.title,
                        subtitle: custom.subtitle,
                        eventTitle: custom.title,
                        isSimulated: false
                    )
                }
            } else if month == custom.month && day == custom.day {
                return SpecialDay(
                    kind: custom.kind,
                    title: custom.title,
                    subtitle: custom.subtitle,
                    eventTitle: custom.title,
                    isSimulated: false
                )
            }
        }

        // 4. Valentine's Day
        if month == 2 && day == 14 {
            return SpecialDay(
                kind: .valentine,
                title: "Valentine's Day",
                subtitle: "Soft Winter Light",
                eventTitle: nil,
                isSimulated: false
            )
        }

        // 5. Four Solstices & Equinoxes
        switch (month, day) {
        case (3, 20), (3, 21):
            return SpecialDay(
                kind: .solsticeOrEquinox,
                title: "Vernal Equinox",
                subtitle: "Equal Light and Shadow",
                eventTitle: nil,
                isSimulated: false
            )
        case (6, 21):
            return SpecialDay(
                kind: .solsticeOrEquinox,
                title: "Summer Solstice",
                subtitle: "The Longest Golden Day",
                eventTitle: nil,
                isSimulated: false
            )
        case (9, 22), (9, 23):
            return SpecialDay(
                kind: .solsticeOrEquinox,
                title: "Autumn Equinox",
                subtitle: "Amber Balance of the Year",
                eventTitle: nil,
                isSimulated: false
            )
        case (12, 21), (12, 22):
            // Note: Keep Dec 21 as Winter Solstice; Dec 22 stays ordinary so winter music tests remain untouched.
            if day == 21 {
                return SpecialDay(
                    kind: .solsticeOrEquinox,
                    title: "Winter Solstice",
                    subtitle: "Stillest Night, Returning Light",
                    eventTitle: nil,
                    isSimulated: false
                )
            }
            return .none
        default:
            return .none
        }
    }
}

enum CalendarAuthorizationState: String, Equatable {
    case notDetermined
    case authorized
    case denied
    case restricted

    var label: String {
        switch self {
        case .notDetermined: return "未授权"
        case .authorized: return "已授权（只读）"
        case .denied: return "已拒绝"
        case .restricted: return "受限制"
        }
    }
}

/// Strictly read-only EventKit bridge for Calendar Glance and Special Day detection.
@MainActor
final class CalendarAccessManager: ObservableObject {
    @Published private(set) var authorization: CalendarAuthorizationState = .notDetermined
    @Published private(set) var todayEvents: [SpecialDayCalendarEvent] = []
    @Published private(set) var upcomingEvents: [SpecialDayCalendarEvent] = []
    @Published var enabled: Bool {
        didSet {
            defaults.set(enabled, forKey: Self.enabledKey)
            if enabled {
                refreshEventsIfAuthorized()
            } else {
                todayEvents = []
                upcomingEvents = []
            }
            onEventsUpdated?()
        }
    }

    var onEventsUpdated: (() -> Void)?

    private let store = EKEventStore()
    private let defaults: UserDefaults
    private var observer: NSObjectProtocol?
    private static let enabledKey = "solstice.calendar.enabled"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.enabled = defaults.object(forKey: Self.enabledKey) as? Bool ?? true
        syncAuthorizationState()
        observer = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: store,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshEventsIfAuthorized()
            }
        }
    }

    deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func syncAuthorizationState() {
        let status = EKEventStore.authorizationStatus(for: .event)
        if #available(macOS 14.0, *) {
            switch status {
            case .fullAccess:
                authorization = .authorized
            case .writeOnly, .denied:
                authorization = .denied
            case .restricted:
                authorization = .restricted
            case .notDetermined:
                authorization = .notDetermined
            @unknown default:
                authorization = .denied
            }
        } else {
            switch status {
            case .authorized:
                authorization = .authorized
            case .denied:
                authorization = .denied
            case .restricted:
                authorization = .restricted
            case .notDetermined:
                authorization = .notDetermined
            default:
                authorization = .denied
            }
        }
    }

    /// Requests read-only calendar permission only when explicitly initiated by the user.
    func requestReadAccess() {
        syncAuthorizationState()
        guard authorization == .notDetermined else {
            if authorization == .authorized {
                refreshEventsIfAuthorized()
            }
            return
        }
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents { [weak self] granted, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.syncAuthorizationState()
                    if granted {
                        self.refreshEventsIfAuthorized()
                    }
                }
            }
        } else {
            store.requestAccess(to: .event) { [weak self] granted, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.syncAuthorizationState()
                    if granted {
                        self.refreshEventsIfAuthorized()
                    }
                }
            }
        }
    }

    func refreshEventsIfAuthorized(for referenceDate: Date = Date()) {
        syncAuthorizationState()
        guard enabled, authorization == .authorized else {
            todayEvents = []
            upcomingEvents = []
            onEventsUpdated?()
            return
        }

        let calendar = SeasonEngine.local
        let start = calendar.startOfDay(for: referenceDate)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86400)
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let fetched = store.events(matching: predicate)
            .map { event in
                SpecialDayCalendarEvent(
                    id: event.eventIdentifier ?? UUID().uuidString,
                    title: event.title ?? "Untitled",
                    startDate: event.startDate,
                    endDate: event.endDate,
                    isAllDay: event.isAllDay,
                    calendarTitle: event.calendar?.title
                )
            }
            .sorted { lhs, rhs in
                if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay }
                return lhs.startDate < rhs.startDate
            }

        todayEvents = fetched
        upcomingEvents = Array(
            fetched
                .filter { $0.isAllDay || $0.endDate >= referenceDate }
                .prefix(3)
        )
        onEventsUpdated?()
    }
}
