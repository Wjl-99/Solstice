import AppKit
import Combine

struct MusicTiming {
    var fade = 4.0
    var debounce = 0.6
    var pause = 0.24
}

@MainActor
final class AudioPlaybackEngine: ObservableObject {
    typealias Factory = (MusicRequest) throws -> PlaybackVoice
    private let factory: Factory
    private let defaults: UserDefaults
    private let library: MusicLibrary
    private let timing: MusicTiming
    private let clock: () -> Date
    private var timer: AnyCancellable?
    private var previewTask, transition: Task<Void,Never>?
    private var pinned, preview: Date?
    private var liveSpecialDay: SpecialDay?
    private var previewSpecialDay: SpecialDay?
    private var previewPending = false
    private var loaded, requested: MusicRequest?
    private var voice, retiring: PlaybackVoice?
    private var tail = 0.0
    private var gain = 0.0
    private var running = false
    private var started = false

    @Published private(set) var track: ClassicalTrack
    @Published private(set) var origin: AudioOrigin = .empty
    @Published private(set) var enabled: Bool
    @Published private(set) var muted: Bool
    @Published private(set) var volume: Double
    @Published private(set) var suspended = false
    @Published private(set) var message: String?

    init(defaults: UserDefaults = .standard, library: MusicLibrary = .user,
         timing: MusicTiming = MusicTiming(), clock:@escaping () -> Date = Date.init,
         factory:@escaping Factory = { try AudioVoice($0) }) {
        self.factory = factory
        self.defaults = defaults
        self.library = library
        self.timing = timing
        self.clock = clock
        track = MusicSelectionEngine.track(for:AtmosphereState(clock()))
        enabled = defaults.bool(forKey:"musicEnabled")
        muted = defaults.bool(forKey:"musicMuted")
        volume = Self.clamp(defaults.object(forKey:"musicVolume") as? Double ?? 0.35)
    }

    func start(pinned:Date?, suspended:Bool) {
        self.pinned = pinned
        self.suspended = suspended
        started = true
        monitor()
        update()
    }

    func follow(_ pinned:Date?, specialDay: SpecialDay? = nil) {
        self.pinned = pinned
        self.liveSpecialDay = specialDay
        update()
    }

    private func monitor() {
        timer = nil
        guard started && enabled && !suspended else { return }
        timer = Timer.publish(every:5,tolerance:1,on:.main,in:.common).autoconnect()
            .sink { [weak self] _ in self?.update() }
    }

    func preview(_ date:Date?, specialDay: SpecialDay? = nil) {
        previewTask?.cancel()
        preview = date
        previewSpecialDay = date != nil ? specialDay : nil
        previewPending = date != nil
        guard previewPending else { update(); return }
        previewTask = Task { [weak self, timing] in
            do { try await Task.sleep(for:.seconds(timing.debounce)) } catch { return }
            self?.previewPending = false
            self?.update()
        }
    }

    func setEnabled(_ value:Bool) {
        enabled = value
        defaults.set(value,forKey:"musicEnabled")
        monitor()
        update()
    }

    func setSuspended(_ value:Bool) {
        guard suspended != value else { return }
        suspended = value
        monitor()
        update()
    }

    static func clamp(_ value:Double) -> Double {
        value.isFinite ? min(1,max(0,value)) : 0
    }

    func setVolume(_ value:Double) {
        volume = Self.clamp(value)
        defaults.set(volume,forKey:"musicVolume")
        applyGain()
    }

    func toggleMute() {
        muted.toggle()
        defaults.set(muted,forKey:"musicMuted")
        applyGain()
    }

    private func applyGain() {
        let level = muted ? 0 : (pow(10,volume*2)-1)/99
        voice?.volume = Float(gain*level)
        retiring?.volume = Float(tail*level)
    }

    func openFolder() {
        message = nil
        do {
            try library.prepare()
            if !NSWorkspace.shared.open(library.folder) { message = "无法打开配乐文件夹" }
        } catch { message = error.localizedDescription }
    }

    // The deadline is independent of refresh rate. A cancelled transition leaves
    // the current gain in place so that its replacement can continue from there.
    private func ramp(to target:Double, seconds:Double) async throws {
        let start = gain, oldTail = tail
        let initialAngle = atan2(start,oldTail)
        let magnitude = hypot(start,oldTail)
        let clock = ContinuousClock()
        let begin = clock.now
        while true {
            try Task.checkCancellation()
            let d = (clock.now - begin).components
            let elapsed = Double(d.seconds) + Double(d.attoseconds)*1e-18
            let t = seconds <= 0 || (start == target && oldTail == 0) ? 1 : min(1,elapsed/seconds)
            if target == 0 {
                gain = start*cos(t * .pi/2)
                tail = oldTail*cos(t * .pi/2)
            } else {
                let angle = initialAngle + (.pi/2-initialAngle)*t
                let radius = magnitude + (1-magnitude)*sin(t * .pi/2)
                gain = radius*sin(angle)
                tail = radius*cos(angle)
            }
            applyGain()
            if t >= 1 {
                gain = target
                tail = 0
                applyGain()
                retiring?.pause()
                retiring = nil
                return
            }
            try await Task.sleep(for:.milliseconds(16))
        }
    }

    func update() {
        guard started else { return }
        if !enabled || suspended {
            if requested != nil {
                requested = nil
                transition?.cancel()
                transition = Task { [weak self] in
                    guard let self else { return }
                    do { try await ramp(to:0,seconds:timing.pause) } catch { return }
                    voice?.pause()
                    running = false
                }
            }
        }
        guard !previewPending else { return }
        let activeSpecial = preview != nil ? previewSpecialDay : liveSpecialDay
        let choice = MusicSelectionEngine.track(
            for: AtmosphereState(preview ?? pinned ?? clock(), specialDay: activeSpecial)
        )
        let request = MusicRequest(track:choice,files:library.recordings(for:choice))
        guard enabled && !suspended else {
            track = choice
            let folder = request.files.first?.url.deletingLastPathComponent().lastPathComponent
            let available: AudioOrigin = folder == nil ? .empty : folder == "Collection" ? .collection : .recording
            origin = request == loaded ? voice?.origin ?? .empty : available
            return
        }
        guard request != requested else { return }
        requested = request
        transition?.cancel()
        transition = Task { [weak self] in
            guard let self else { return }
            do {
                message = nil
                if request != loaded {
                    if request.files.isEmpty {
                        track = choice
                        origin = .empty
                        try await ramp(to:0,seconds:timing.fade)
                        voice?.pause()
                        voice = nil
                        loaded = nil
                        running = false
                        return
                    }
                    let prepare = Task.detached(priority:.userInitiated) { [factory] in try factory(request) }
                    try await withTaskCancellationHandler { [self] in
                        let next = try await prepare.value
                        try Task.checkCancellation()
                        // Finish an interrupted blend before reusing its quieter deck.
                        if self.retiring != nil { try await self.ramp(to:1,seconds:0.12) }
                        next.volume = 0
                        try next.play()
                        if self.running && self.voice !== next {
                            self.retiring = self.voice
                            self.tail = self.gain
                        }
                        self.running = true
                        self.voice = next
                        self.loaded = request
                        self.gain = 0
                    } onCancel: { prepare.cancel() }
                }
                try Task.checkCancellation()
                track = choice
                origin = voice?.origin ?? .empty

                applyGain()
                if !running { try voice?.play(); running = true }
                try await ramp(to:1,seconds:timing.fade)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                track = choice
                origin = .empty
                message = "无法播放录音，请检查文件格式或重新导入"
                do { try await ramp(to:0,seconds:timing.pause) } catch { return }
                voice?.pause()
                running = false
                loaded = nil
                voice = nil
            }
        }
    }
}
