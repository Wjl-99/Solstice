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
                let samples = [
                    ("spring_morning",5,5,7,30), ("summer_golden_hour",6,21,18,30),
                    ("summer_night_fireflies",7,9,22,30), ("autumn_dusk",10,6,17,58),
                    ("winter_midday_snow",12,21,12,0), ("winter_starry_night",1,6,1,15)
                ]
                for (name,m,d,h,minute) in samples {
                    try autoreleasepool {
                        let date = SeasonEngine.local.date(from:DateComponents(year:2025,month:m,day:d,hour:h,minute:minute))!
                        let image = try SceneArtworkRenderer().render(AtmosphereState(date),width:5120,height:2880)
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
        let model = AutoUpdateScheduler(apply: WallpaperManager(renderer:SceneArtworkRenderer()).apply)
        _scheduler = StateObject(wrappedValue:model)
        DispatchQueue.main.async { model.start() }
    }
    var body: some Scene {
        MenuBarExtra("Solstice",systemImage:"sun.horizon") {
            MenuBarView(model:scheduler)
        }.menuBarExtraStyle(.window)
    }
}
