import MetalKit
import SwiftUI

@MainActor
final class SceneView: MTKView, MTKViewDelegate {
    private var compositor: SceneCompositor?
    private var activeGallery: GallerySelection?
    private var texture, previous: MTLTexture?
    private(set) var submittedFrames = 0
    private var rendering = false
    private var requested: (AtmosphereState,Int,Int)?
    private var key = ""
    private var transition = 0.0
    private var date: Date?
    private var specialDayOverride: SpecialDay?
    private var stopped = false
    private let inFlight = DispatchSemaphore(value:2)
    private var elapsed = 11.0
    private var tick: Double = 0
    private var lastTime: Int?
    private var state = AtmosphereState(Date())
    private var changes: NSObjectProtocol?
    deinit { if let changes { NotificationCenter.default.removeObserver(changes) } }
    var ready: (() -> Void)?
    var failure: ((String) -> Void)?

    init() {
        super.init(frame:.zero,device:MTLCreateSystemDefaultDevice())
        colorPixelFormat = .bgra8Unorm
        colorspace = CGColorSpace(name:CGColorSpace.sRGB)
        changes = NotificationCenter.default.addObserver(forName:.galleryChanged,object:nil,queue:.main) { [weak self] _ in
            Task { @MainActor in self?.key = ""; self?.refresh() }
        }
        delegate = self
        isPaused = true
        preferredFramesPerSecond = 30
    }
    required init(coder:NSCoder) { fatalError("SceneView requires programmatic initialization") }

    func configure(date:Date?, fps:Int, paused:Bool, specialDay: SpecialDay? = nil) {
        self.date = date
        self.specialDayOverride = specialDay
        preferredFramesPerSecond = fps
        stopped = paused
        isPaused = paused || texture == nil || window == nil
        if paused { tick = 0 }
        if window != nil { refresh() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        isPaused = stopped || window == nil || texture == nil
        if window != nil { refresh() }
    }

    func mtkView(_ view:MTKView,drawableSizeWillChange size:CGSize) {
        key = ""
        DispatchQueue.main.async { [weak self] in self?.refresh() }
    }

    private func refresh() {
        let width = Int(drawableSize.width), height = Int(drawableSize.height)
        guard width > 0, height > 0, window != nil else { return }
        let selected = date ?? Date()
        let time = Int(selected.timeIntervalSince1970)
        let specialKey = specialDayOverride?.kind.rawValue ?? "auto"
        let next = "\(width)x\(height)-\(time/60)-\(TimeZone.current.secondsFromGMT(for:selected))-\(specialKey)"
        if lastTime != time || next != key {
            var nextState = AtmosphereState(selected, specialDay: specialDayOverride)
            nextState.gallery = next == key ? state.gallery : GalleryManager.shared.resolve(nextState.season)
            state = nextState
            lastTime = time
        }
        guard next != key else { return }
        key = next
        requested = (state,width,height)
        prepare()
    }

    // Coalesce dragging and resize requests to one active job and one latest request.
    private func prepare() {
        guard !rendering, let (s,w,h) = requested else { return }
        requested = nil
        rendering = true
        Task { [weak self] in
            do {
                let (gpu,art) = try await Task.detached(priority:.userInitiated) {
                    let gpu = try SceneCompositor.shared()
                    return (gpu,try gpu.artwork(s,width:w,height:h))
                }.value
                guard let self else { return }
                compositor = gpu
                previous = date == nil && !stopped && activeGallery?.scene == s.gallery?.scene ? texture : nil
                activeGallery = s.gallery
                texture = art
                transition = CACurrentMediaTime()
                isPaused = stopped || window == nil
                if stopped && window != nil { draw(in:self) }
            } catch {
                self?.failure?(error.localizedDescription)
                self?.key = ""
            }
            self?.rendering = false
            self?.prepare()
        }
    }

    func draw(in view:MTKView) {
        guard let compositor, let texture, window != nil else { return }
        let now = CACurrentMediaTime()
        if date == nil && lastTime != Int(Date().timeIntervalSince1970) { refresh() }
        if tick > 0 { elapsed += min(0.2,now-tick) }
        tick = stopped ? 0 : now
        let blend = min(1,(now-transition)/4)
        if blend >= 1 { previous = nil }
        guard inFlight.wait(timeout:.now()) == .success else { return }
        guard let drawable = currentDrawable else { inFlight.signal(); return }
        do {
            var frame = state
            frame.gallery = activeGallery
            try compositor.draw(frame,texture:texture,into:drawable.texture,previous:previous,
                fade:blend,time:elapsed,drawable:drawable,completed:{ [inFlight] in inFlight.signal() })
            submittedFrames += 1
            if let ready { self.ready = nil; ready() }
        } catch {
            inFlight.signal()
            isPaused = true
            failure?(error.localizedDescription)
        }
    }
}

struct LiveThumbnail: NSViewRepresentable {
    let date:Date?
    let paused:Bool
    let fps:Int
    var specialDay: SpecialDay? = nil
    func makeNSView(context:Context) -> SceneView { SceneView() }
    func updateNSView(_ nsView:SceneView,context:Context) {
        nsView.configure(date:date,fps:fps,paused:paused,specialDay:specialDay)
    }
    static func dismantleNSView(_ view:SceneView,coordinator:()) { view.isPaused = true }
}
