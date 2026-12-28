import AppKit
import Combine

@MainActor
final class AutoUpdateScheduler: ObservableObject {
    let music: AudioPlaybackEngine
    let hygiene: DesktopHygieneManager
    let calendar: CalendarAccessManager
    let weather: WeatherService
    let widgets: DesktopWidgetManager
    private let defaults: UserDefaults
    private let clock: () -> Date
    private let apply: (Date,Bool) async throws -> Void
    @Published private(set) var pinned: Date?
    @Published private(set) var last: Date?
    @Published private(set) var hourly: Bool
    @Published private(set) var busy = false
    @Published var message: String?
    @Published private(set) var now: Date
    @Published private(set) var live: Bool
    @Published private(set) var gentle: Bool
    @Published private(set) var paused = false
    @Published var specialDaySimulation: SpecialDaySimulation = .automatic {
        didSet {
            guard oldValue != specialDaySimulation else { return }
            checkAndUpdateIfNeeded(force: true)
        }
    }
    private var engine: LiveWallpaperEngine?
    private var monitor: PowerMonitor?
    private var pending: (Date,Bool)?
    private var events = Set<AnyCancellable>()

    init(defaults: UserDefaults = .standard, clock: @escaping () -> Date = Date.init,
         apply: @escaping (Date,Bool) async throws -> Void) {
        self.defaults = defaults
        self.clock = clock
        let musicEngine = AudioPlaybackEngine(defaults:defaults,clock:clock)
        let hygieneManager = DesktopHygieneManager(defaults:defaults)
        let calendarManager = CalendarAccessManager(defaults:defaults)
        let weatherService = WeatherService(defaults:defaults)
        self.music = musicEngine
        self.hygiene = hygieneManager
        self.calendar = calendarManager
        self.weather = weatherService
        self.widgets = DesktopWidgetManager(
            defaults: defaults,
            hygiene: hygieneManager,
            weather: weatherService,
            calendar: calendarManager,
            music: musicEngine
        )
        self.apply = apply
        now = clock()
        live = !defaults.bool(forKey:"staticMode")
        gentle = defaults.bool(forKey:"gentle")
        pinned = defaults.object(forKey:"fixedMoment") as? Date
        last = defaults.object(forKey:"last") as? Date
        hourly = !defaults.bool(forKey:"dailyOnly")
    }

    func resolvedSpecialDay(for date: Date, simulationOverride: SpecialDaySimulation? = nil) -> SpecialDay {
        SpecialDayEngine.resolve(
            date: date,
            calendar: SeasonEngine.local,
            calendarEvents: calendar.todayEvents,
            useCalendarEvents: calendar.enabled,
            simulation: simulationOverride ?? specialDaySimulation
        )
    }

    func atmosphereState(for date: Date, simulationOverride: SpecialDaySimulation? = nil) -> AtmosphereState {
        let special = resolvedSpecialDay(for: date, simulationOverride: simulationOverride)
        return AtmosphereState(date, specialDay: special)
    }

    func start() {
        guard events.isEmpty else { return }
        do { try LoginItemManager.syncIfNeeded() }
        catch { message = "登录项同步失败 · " + error.localizedDescription }
        let power = PowerMonitor()
        monitor = power
        paused = power.state.paused
        let initialDate = pinned ?? clock()
        let initialState = atmosphereState(for: initialDate)
        music.start(pinned:pinned,suspended:power.state.audioPaused)
        music.follow(pinned, specialDay: initialState.specialDay)
        widgets.atmosphereProvider = { [weak self] date in
            self?.atmosphereState(for: date) ?? AtmosphereState(date)
        }
        widgets.start(initialDate: initialDate, initialState: initialState, isPinned: pinned != nil)
        hygiene.onNativeDesktopVisibilityChanged = { [weak self] in
            self?.widgets.repositionAllWindows()
        }
        calendar.onEventsUpdated = { [weak self] in
            self?.checkAndUpdateIfNeeded()
        }
        power.audioChanged = { [weak self] in self?.music.setSuspended($0) }
        power.changed = { [weak self] value in
            guard let self else { return }
            paused = value
            if !value || live { checkAndUpdateIfNeeded() }
        }
        engine = LiveWallpaperEngine()
        engine?.failure = { [weak self] message in
            self?.message = message
        }
        for name in [Notification.Name.NSCalendarDayChanged,.NSSystemClockDidChange,.NSSystemTimeZoneDidChange] {
            observe(.default,name)
        }
        observe(NSWorkspace.shared.notificationCenter,NSWorkspace.didWakeNotification)
        Timer.publish(every:1800,tolerance:90,on:.main,in:.common).autoconnect()
            .sink { [weak self] _ in
                self?.calendar.refreshEventsIfAuthorized()
                self?.checkAndUpdateIfNeeded()
            }.store(in:&events)
        checkAndUpdateIfNeeded()
    }

    private func observe(_ center:NotificationCenter,_ name:Notification.Name) {
        center.publisher(for:name).receive(on:RunLoop.main)
            .sink { [weak self] _ in self?.checkAndUpdateIfNeeded() }.store(in:&events)
    }

    func setLive(_ value:Bool) {
        guard !busy, live != value else { return }
        live = value
        message = nil
        defaults.set(!value,forKey:"staticMode")
        if !value { engine?.stop() }
        checkAndUpdateIfNeeded(force:true)
    }

    func setGentle(_ value:Bool) {
        gentle = value
        defaults.set(value,forKey:"gentle")
        if live { checkAndUpdateIfNeeded() }
    }

    func setHourly(_ value:Bool) {
        hourly = value
        defaults.set(!value,forKey:"dailyOnly")
        checkAndUpdateIfNeeded(force:true)
    }

    func pin(_ date:Date?) {
        pinned = date
        defaults.set(date,forKey:"fixedMoment")
        defaults.removeObject(forKey:"appliedKey")
        checkAndUpdateIfNeeded(force:true)
    }

    func checkAndUpdateIfNeeded(now time: Date? = nil, force:Bool = false) {
        let date = time ?? clock()
        now = date
        let activeDate = pinned ?? date
        let activeState = atmosphereState(for: activeDate)
        music.follow(pinned, specialDay: activeState.specialDay)
        widgets.updateAtmosphere(date: activeDate, state: activeState, isPinned: pinned != nil)
        if live {
            engine?.present(
                date: pinned,
                fps: gentle ? 15 : 30,
                paused: paused,
                specialDay: activeState.specialDay
            )
            return
        }
        if busy {
            pending = (date, force || pending?.1 == true)
            return
        }
        guard pinned == nil || force else { return }
        let c = SeasonEngine.local.dateComponents([.year,.month,.day,.hour],from:date)
        let key = String(format:"%04d-%02d-%02d",c.year!,c.month!,c.day!) +
            (hourly ? String(format:"-%02d",c.hour!) : "")
        guard force || key != defaults.string(forKey:"appliedKey") else { return }
        let target = pinned ?? date, fixed = pinned, glow = hourly
        busy = true
        message = nil
        Task {
            do {
                try await apply(target,glow)
                if fixed == nil && pinned == nil && hourly == glow {
                    defaults.set(key,forKey:"appliedKey")
                    if !force {
                        last = date
                        defaults.set(date,forKey:"last")
                    }
                }
            } catch { message = error.localizedDescription }
            busy = false
            if let (next,refresh) = pending {
                pending = nil
                checkAndUpdateIfNeeded(now:next,force:refresh)
            }
        }
    }

    /// Synchronously tears down overlay windows and restores native desktop icons/widgets before exit.
    func prepareForTermination() {
        engine?.stop()
        widgets.stopAll()
        hygiene.restoreSynchronouslyIfNeededOnQuit()
    }
}
