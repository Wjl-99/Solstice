import SwiftUI

@main
enum Entry {
    @MainActor static func main() async throws {
        let args = CommandLine.arguments
        if args.dropFirst().first == "--fetch-media" {
            let names = Set(args.dropFirst(2))
            let items = RealAudioCatalog.items.filter { names.isEmpty || names.contains($0.id) }
            do {
                guard names.isSubset(of:Set(items.map(\.id))) else { throw CocoaError(.fileReadInvalidFileName) }
                try await MediaTransfer.run(items) { i,title in print("\(i+1)/\(items.count) · "+title) }
                print("已完成校验")
            } catch {
                FileHandle.standardError.write(Data(("下载未完成 · "+error.localizedDescription+"\n").utf8))
                exit(EXIT_FAILURE)
            }
            return
        }
        if args.count > 1 && args[1] == "--export-samples" {
            guard args.count == 3 else { throw CocoaError(.fileWriteInvalidFileName) }
            let dir = URL(fileURLWithPath:args[2],isDirectory:true)
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
            try await Task.detached(priority:.userInitiated) {
                let samples: [(String, Int, Int, Int, Int, SpecialDaySimulation)] = [
                    ("nordic_blue_hour", 10, 6, 18, 10, .automatic),
                    ("nordic_night", 7, 6, 23, 30, .automatic),
                    ("european_morning", 5, 12, 7, 0, .automatic),
                    ("european_dusk", 9, 23, 17, 30, .automatic),
                    ("european_night", 12, 12, 22, 0, .automatic),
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
                    let scene: GalleryScene = name.hasPrefix("nordic") ? .nordic : name.hasPrefix("european") ? .european : .alpine
                    if scene == .european && !FileManager.default.fileExists(atPath:GalleryManager.shared.monet.path) {
                        print("跳过 "+name+" · 请先运行 scripts/fetch_media_assets.sh monet")
                        continue
                    }
                    try autoreleasepool {
                        let date = SeasonEngine.local.date(from:DateComponents(year:2025,month:m,day:d,hour:h,minute:minute))!
                        var state = AtmosphereState(date, simulation: simulation)
                        state.gallery = GalleryManager.shared.resolve(state.season,override:scene)
                        let image = try SceneArtworkRenderer().render(state,width:5120,height:2880)
                        try writePNG(image,to:dir.appendingPathComponent(name+".png"))
                    }
                }
            }.value
            return
        }
        // CLI work has no UI and can run alongside the wallpaper.
        guard ApplicationInstance.acquire() else { return }
        SolsticeApp.main()
    }
}

@MainActor
final class SolsticeAppDelegate: NSObject, NSApplicationDelegate {
    private(set) lazy var scheduler: AutoUpdateScheduler = {
        weak var weakScheduler: AutoUpdateScheduler?
        let wallpaper = WallpaperManager(renderer: SceneArtworkRenderer(), resolveState: { date in
            MainActor.assumeIsolated {
                weakScheduler?.atmosphereState(for:date) ?? AtmosphereState(date)
            }
        })
        let model = AutoUpdateScheduler(apply: wallpaper.apply)
        weakScheduler = model
        return model
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        scheduler.start()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        scheduler.prepareForTermination()
    }
}

struct SolsticeApp: App {
    @NSApplicationDelegateAdaptor(SolsticeAppDelegate.self) private var appDelegate
    init() { NSApplication.shared.setActivationPolicy(.accessory) }

    var body: some Scene {
        MenuBarExtra("Solstice",systemImage:"sun.horizon") {
            MenuBarView(model:appDelegate.scheduler)
        }.menuBarExtraStyle(.window)
    }
}
