import Foundation
import Testing
@testable import Solstice

struct AutoUpdateSchedulerTests {
    @MainActor func drain(_ scheduler:AutoUpdateScheduler) async {
        while scheduler.busy { await Task.yield() }
    }

    @MainActor @Test func testWakeClockAndPin() async {
        let id = UUID().uuidString
        let defaults = UserDefaults(suiteName:id)!
        defaults.set(true,forKey:"staticMode")
        defaults.set(true,forKey:"dailyOnly")
        defer { defaults.removePersistentDomain(forName:id) }
        var time = date(2025,12,30)
        var calls = [Date]()
        let scheduler = AutoUpdateScheduler(defaults:defaults,clock:{time}) { day,_ in calls.append(day) }
        scheduler.checkAndUpdateIfNeeded()
        scheduler.checkAndUpdateIfNeeded()
        await drain(scheduler)
        scheduler.checkAndUpdateIfNeeded(now:date(2025,12,30,23))
        #expect(calls == [time])
        time = date(2025,12,31,8)
        scheduler.checkAndUpdateIfNeeded()
        await drain(scheduler)
        #expect(calls.last == time)
        scheduler.checkAndUpdateIfNeeded(now:date(2026,1,1))
        await drain(scheduler)
        #expect(defaults.string(forKey:"appliedKey") == "2026-01-01")
        scheduler.checkAndUpdateIfNeeded(now:date(2024,8,1))
        await drain(scheduler)
        #expect(calls.count == 4)
        let fixed = date(2025,6,21)
        scheduler.pin(fixed)
        await drain(scheduler)
        scheduler.checkAndUpdateIfNeeded()
        await drain(scheduler)
        #expect(calls.last == fixed)
        #expect(calls.count == 5)
        scheduler.pin(nil)
        await drain(scheduler)
        #expect(calls.last == time)
    }

    @MainActor @Test func testFailureRetryHourlyAndPersistence() async {
        let id = UUID().uuidString
        let defaults = UserDefaults(suiteName:id)!
        defaults.set(true,forKey:"staticMode")
        defaults.set(true,forKey:"dailyOnly")
        defer { defaults.removePersistentDomain(forName:id) }
        var calls = 0
        let scheduler = AutoUpdateScheduler(defaults:defaults,clock:{date(2025,1,1)}) { _,_ in
            calls += 1
            if calls == 1 { throw CocoaError(.fileWriteUnknown) }
        }
        scheduler.checkAndUpdateIfNeeded()
        await drain(scheduler)
        #expect(defaults.string(forKey:"appliedKey") == nil)
        scheduler.checkAndUpdateIfNeeded()
        await drain(scheduler)
        scheduler.setHourly(true)
        await drain(scheduler)
        scheduler.checkAndUpdateIfNeeded(now:date(2025,1,1,13))
        await drain(scheduler)
        #expect(defaults.string(forKey:"appliedKey") == "2025-01-01-13")
        let restarted = AutoUpdateScheduler(defaults:defaults) { _,_ in Issue.record("重复更新") }
        restarted.checkAndUpdateIfNeeded(now:date(2025,1,1,13))
        await drain(restarted)
        #expect(calls == 4)
    }
}
