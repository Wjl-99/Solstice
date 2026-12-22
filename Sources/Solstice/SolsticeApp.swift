import SwiftUI

@main
enum Entry {
    @MainActor static func main() async throws {
        let args = CommandLine.arguments
        if args.count > 1 && args[1] == "--export-samples" {
            guard args.count == 3 else { throw CocoaError(.fileWriteInvalidFileName) }
            let dir = URL(fileURLWithPath:args[2],isDirectory:true)
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
            try await Task.detached(priority:.userInitiated) {
                let samples: [(String, Int, Int, Int, Int, SpecialDaySimulation)] = [
                    ("spring_morning", 5, 5, 7, 30, .automatic),
                    ("summer_golden_hour", 6, 21, 18, 30, .automatic),
                    ("summer_night_fireflies", 7, 9, 22, 30, .automatic),
                    ("autumn_dusk", 10, 6, 17, 58, .automatic),
                    ("winter_midday_snow", 12, 21, 12, 0, .automatic),
                    ("winter_starry_night", 1, 6, 1, 15, .automatic),
                    ("special_christmas_night", 12, 24, 22, 30, .christmas),
                    ("special_newyear_night", 12, 31, 23, 55, .newYear),
                    ("special_anniversary_dusk", 10, 6, 18, 12, .anniversary)
                ]
                for (name, m, d, h, minute, simulation) in samples {
                    try autoreleasepool {
                        let date = SeasonEngine.local.date(from:DateComponents(year:2025,month:m,day:d,hour:h,minute:minute))!
                        let state = AtmosphereState(date, simulation: simulation)
                        let image = try SceneArtworkRenderer().render(state,width:5120,height:2880)
                        try writePNG(image,to:dir.appendingPathComponent(name+".png"))
                    }
                }
            }.value
            return
        }
        SolsticeApp.main()
    }
}

struct SolsticeApp: App {
    @StateObject private var scheduler: AutoUpdateScheduler
    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
        weak var weakScheduler: AutoUpdateScheduler?
        let wallpaperManager = WallpaperManager(
            renderer: SceneArtworkRenderer(),
            resolveState: { date in
                MainActor.assumeIsolated {
                    weakScheduler?.atmosphereState(for: date) ?? AtmosphereState(date)
                }
            }
        )
        let model = AutoUpdateScheduler(apply: wallpaperManager.apply)
        weakScheduler = model
        _scheduler = StateObject(wrappedValue: model)
        DispatchQueue.main.async { model.start() }
    }
    var body: some Scene {
        MenuBarExtra("Solstice",systemImage:"sun.horizon") {
            MenuBarView(model:scheduler)
        }.menuBarExtraStyle(.window)
    }
}
