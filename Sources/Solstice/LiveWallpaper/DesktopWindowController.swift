import AppKit

private final class DesktopWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class DesktopWindowController {
    let window: NSWindow
    let scene = SceneView()

    init(screen:NSScreen) {
        window = DesktopWindow(contentRect:screen.frame,styleMask:.borderless,
                               backing:.buffered,defer:false,screen:screen)
        window.setFrame(screen.frame,display:false)
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)))
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces,.stationary,.ignoresCycle]
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.contentView = scene
    }

    func close() {
        scene.ready = nil
        scene.failure = nil
        scene.isPaused = true
        window.orderOut(nil)
        window.contentView = nil
        window.close()
    }
}
