import AppKit
import Combine

extension Notification.Name { static let galleryChanged = Notification.Name("Solstice.galleryChanged") }

@MainActor
final class LiveWallpaperEngine {
    private var windows = [DesktopWindowController]()
    private var observer: AnyCancellable?
    private var fps = 30
    private var paused = false
    private var date: Date?
    private var specialDay: SpecialDay?
    var failure: ((String) -> Void)?

    func present(date:Date?,fps:Int,paused:Bool,specialDay: SpecialDay? = nil) {
        self.date = date
        self.fps = fps
        self.paused = paused
        self.specialDay = specialDay
        if observer == nil {
            observer = NotificationCenter.default.publisher(for:NSApplication.didChangeScreenParametersNotification)
                .debounce(for:.milliseconds(250),scheduler:RunLoop.main)
                .sink { [weak self] _ in self?.rebuild() }
            rebuild()
        } else {
            update()
        }
    }

    private func rebuild() {
        let old = windows
        windows = NSScreen.screens.map { screen in
            let controller = DesktopWindowController(screen:screen)
            controller.window.alphaValue = 0
            controller.scene.ready = { [weak controller] in controller?.window.alphaValue = 1 }
            controller.scene.failure = failure
            controller.scene.configure(date:date,fps:fps,paused:paused,specialDay:specialDay)
            controller.window.orderFrontRegardless()
            return controller
        }
        old.forEach { $0.close() }
    }

    private func update() {
        windows.forEach { $0.scene.configure(date:date,fps:fps,paused:paused,specialDay:specialDay) }
    }

    func stop() {
        observer = nil
        windows.forEach { $0.close() }
        windows.removeAll()
    }
}
