import AppKit
import Testing
@testable import Solstice

struct LiveWallpaperTests {
    @Test func independentPauseReasons() {
        var power = PowerGuard()
        #expect(!power.paused)
        power.asleep = true
        #expect(power.paused)
        power.asleep = false
        #expect(!power.paused)
        power.lowPower = true
        #expect(power.paused)
        power.locked = true
        power.lowPower = false
        #expect(power.paused)
        power.locked = false
        power.inactive = true
        power.displayOff = true
        power.inactive = false
        #expect(power.paused)
        power.displayOff = false
        #expect(!power.paused)
    }

    @MainActor @Test func hiddenDesktopWindows() async throws {
        _ = NSApplication.shared
        let screens = NSScreen.screens
        #expect(!screens.isEmpty)
        for screen in screens {
            let controller = DesktopWindowController(screen:screen)
            defer { controller.close() }
            let w = controller.window
            #expect(!w.isVisible)
            #expect(!w.isRestorable)
            #expect(controller.scene.bounds.size == screen.frame.size)
            #expect(controller.scene.drawableSize.width > 0)
            w.alphaValue = 0
            w.orderFrontRegardless()
            controller.scene.configure(date:nil,fps:30,paused:false)
            for _ in 0..<150 {
                if controller.scene.submittedFrames >= 2 { break }
                try await Task.sleep(for:.milliseconds(30))
            }
            #expect(!controller.scene.isPaused)
            #expect(controller.scene.submittedFrames >= 2)
            #expect(w.frame == screen.frame)
            #expect(w.level.rawValue == Int(CGWindowLevelForKey(.desktopWindow)))
            #expect(w.ignoresMouseEvents)
            #expect(!w.canBecomeKey && !w.canBecomeMain)
            #expect(w.collectionBehavior.contains([.canJoinAllSpaces,.stationary,.ignoresCycle]))
            controller.scene.configure(date:nil,fps:15,paused:true)
            #expect(controller.scene.isPaused)
            #expect(controller.scene.preferredFramesPerSecond == 15)
            let pausedCount = controller.scene.submittedFrames
            try await Task.sleep(for:.milliseconds(150))
            #expect(controller.scene.submittedFrames == pausedCount)
            controller.scene.configure(date:nil,fps:15,paused:false)
            for _ in 0..<40 {
                if controller.scene.submittedFrames > pausedCount { break }
                try await Task.sleep(for:.milliseconds(30))
            }
            #expect(controller.scene.submittedFrames > pausedCount)
        }
    }

    @MainActor @Test func defaultLiveDoesNotWriteWallpaper() async {
        let id = UUID().uuidString
        let defaults = UserDefaults(suiteName:id)!
        defer { defaults.removePersistentDomain(forName:id) }
        var calls = 0
        let scheduler = AutoUpdateScheduler(defaults:defaults) { _,_ in calls += 1 }
        #expect(scheduler.live)
        scheduler.checkAndUpdateIfNeeded()
        scheduler.setGentle(true)
        scheduler.pin(date(2025,6,21))
        scheduler.pin(nil)
        #expect(calls == 0)
        scheduler.setLive(false)
        while scheduler.busy { await Task.yield() }
        #expect(calls == 1)
        scheduler.setLive(true)
        scheduler.checkAndUpdateIfNeeded(now:date(2027,1,1))
        #expect(calls == 1)
    }
}
