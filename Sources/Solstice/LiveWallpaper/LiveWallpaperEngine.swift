import AppKit
import Combine

extension Notification.Name { static let galleryChanged = Notification.Name("Solstice.galleryChanged") }

struct DesktopStartupRetry {
    private var attempt = 0

    mutating func nextDelay() -> Duration? {
        let delays: [Duration] = [.seconds(1), .seconds(3), .seconds(8)]
        guard attempt < delays.count else { return nil }
        defer { attempt += 1 }
        return delays[attempt]
    }

    mutating func reset() { attempt = 0 }
}

@MainActor
final class LiveWallpaperEngine {
    private var windows = [DesktopWindowController]()
    private var observer: AnyCancellable?
    private var retry = DesktopStartupRetry()
    private var retryTask: Task<Void, Never>?
    private var firstFrameTimeout: Task<Void, Never>?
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
                .sink { [weak self] _ in self?.restart() }
            restart()
        } else if windows.isEmpty && retryTask == nil {
            restart()
        } else {
            windows.forEach { $0.scene.configure(date:date,fps:fps,paused:paused,specialDay:specialDay) }
        }
    }

    private func restart() {
        retryTask?.cancel()
        retryTask = nil
        retry.reset()
        rebuild()
    }

    private func rebuild() {
        firstFrameTimeout?.cancel()
        let screens = NSScreen.screens.filter { !$0.frame.isEmpty }
        guard !screens.isEmpty else {
            scheduleRetry("等待显示器就绪")
            return
        }
        let old = windows
        windows = screens.map { screen in
            let controller = DesktopWindowController(screen:screen)
            controller.window.alphaValue = 0
            controller.scene.ready = { [weak self, weak controller] in
                controller?.window.alphaValue = 1
                self?.checkFirstFrames()
            }
            controller.scene.failure = { [weak self] message in self?.scheduleRetry(message) }
            controller.scene.configure(date:date,fps:fps,paused:paused,specialDay:specialDay)
            controller.window.orderFrontRegardless()
            return controller
        }
        old.forEach { $0.close() }

        // A drawable can be unavailable during login without Metal throwing.
        firstFrameTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(10)) } catch { return }
            guard let self, windows.contains(where: { $0.scene.submittedFrames == 0 }) else { return }
            scheduleRetry("桌面尚未显示首帧")
        }
        checkFirstFrames()
    }

    private func checkFirstFrames() {
        guard !windows.isEmpty, windows.allSatisfy({ $0.scene.submittedFrames > 0 }) else { return }
        firstFrameTimeout?.cancel()
        firstFrameTimeout = nil
        retry.reset()
    }

    private func scheduleRetry(_ message: String) {
        guard retryTask == nil, observer != nil else { return }
        firstFrameTimeout?.cancel()
        firstFrameTimeout = nil
        guard let delay = retry.nextDelay() else {
            // Leave the screen observer alive so reconnecting a display recovers.
            windows.forEach { $0.close() }
            windows.removeAll()
            failure?(message)
            return
        }
        retryTask = Task { [weak self] in
            do { try await Task.sleep(for: delay) } catch { return }
            guard let self, observer != nil else { return }
            retryTask = nil
            rebuild()
        }
    }

    func stop() {
        observer = nil
        retryTask?.cancel()
        retryTask = nil
        firstFrameTimeout?.cancel()
        firstFrameTimeout = nil
        windows.forEach { $0.close() }
        windows.removeAll()
    }
}
