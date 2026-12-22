import AppKit
import Combine

struct MusicTiming {
    var fade = 3.0
    var silence = 1.5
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
    private var specialDayOverride: SpecialDay?
    private var previewPending = false
    private var loaded, requested: MusicRequest?
    private var voice: PlaybackVoice?
    private var gain = 0.0
    private var running = false
    private var started = false

    @Published private(set) var track: ClassicalTrack
    @Published private(set) var origin: AudioOrigin = .sampler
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
        self.specialDayOverride = specialDay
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
        if date != nil {
            specialDayOverride = specialDay
        }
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
        voice?.volume = muted ? 0 : Float(gain*pow(volume,1.65))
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
        let start = gain
        let clock = ContinuousClock()
        let begin = clock.now
        while true {
            try Task.checkCancellation()
            let d = (clock.now - begin).components
            let elapsed = Double(d.seconds) + Double(d.attoseconds)*1e-18
            let t = seconds <= 0 || start == target ? 1 : min(1,elapsed/seconds)
            gain = start+(target-start)*t*t*(3-2*t)
            applyGain()
            if t >= 1 { return }
            try await Task.sleep(for:.milliseconds(16))
        }
    }

    private func update() {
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
        let choice = MusicSelectionEngine.track(
            for: AtmosphereState(preview ?? pinned ?? clock(), specialDay: specialDayOverride)
        )
        let request = MusicRequest(track:choice,files:library.recordings(for:choice))
        guard enabled && !suspended else {
            track = choice
            origin = request == loaded ? voice?.origin ?? .sampler : (request.files.isEmpty ? .sampler : .recording)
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
                    let replacing = running
                    let prepare = Task.detached(priority:.userInitiated) { [factory] in try factory(request) }
                    try await withTaskCancellationHandler { [self] in
                        if replacing {
                            try await self.ramp(to:0,seconds:self.timing.fade)
                            self.voice?.pause()
                            self.running = false
                            try await Task.sleep(for:.seconds(self.timing.silence))
                        }
                        let next = try await prepare.value
                        try Task.checkCancellation()
                        self.voice = next
                        self.loaded = request
                        self.gain = 0
                    } onCancel: { prepare.cancel() }
                }
                try Task.checkCancellation()
                track = choice
                origin = voice?.origin ?? .sampler
                if !request.files.isEmpty && origin != .recording { message = "录音无法解码，已使用内置钢琴" }
                applyGain()
                if !running { try voice?.play(); running = true }
                try await ramp(to:1,seconds:timing.fade)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                message = "播放失败 · " + error.localizedDescription
                requested = nil
                voice?.pause()
                running = false
                loaded = nil
                voice = nil
            }
        }
    }
}
