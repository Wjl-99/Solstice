import AppKit
import Combine

struct PowerGuard {
    var asleep = false
    var displayOff = false
    var locked = false
    var inactive = false
    var lowPower = false
    var paused: Bool { asleep || displayOff || locked || inactive || lowPower }
}

@MainActor
final class PowerMonitor {
    private var tokens = Set<AnyCancellable>()
    private(set) var state = PowerGuard()
    var changed: ((Bool) -> Void)?

    init() {
        let workspace = NSWorkspace.shared.notificationCenter
        watch(workspace,NSWorkspace.willSleepNotification,\.asleep,true)
        watch(workspace,NSWorkspace.didWakeNotification,\.asleep,false)
        watch(workspace,NSWorkspace.screensDidSleepNotification,\.displayOff,true)
        watch(workspace,NSWorkspace.screensDidWakeNotification,\.displayOff,false)
        watch(workspace,NSWorkspace.sessionDidResignActiveNotification,\.inactive,true)
        watch(workspace,NSWorkspace.sessionDidBecomeActiveNotification,\.inactive,false)
        let center = DistributedNotificationCenter.default()
        watch(center,.init("com.apple.screenIsLocked"),\.locked,true)
        watch(center,.init("com.apple.screenIsUnlocked"),\.locked,false)
        watch(.default,.NSProcessInfoPowerStateDidChange,\.lowPower,false)
        state.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    private func watch(_ center:NotificationCenter,_ name:Notification.Name,
                       _ key:WritableKeyPath<PowerGuard,Bool>,_ value:Bool) {
        center.publisher(for:name).receive(on:RunLoop.main).sink { [weak self] _ in
            guard let self else { return }
            let before = state.paused
            state[keyPath:key] = value
            state.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            if before != state.paused { changed?(state.paused) }
        }.store(in:&tokens)
    }
}
