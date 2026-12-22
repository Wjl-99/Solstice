import AppKit

struct WallpaperManager {
    let renderer: SeasonWallpaperRenderer
    var resolveState: ((Date) -> AtmosphereState)? = nil

    @MainActor func apply(_ date:Date,_ hourly:Bool) async throws {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { throw CocoaError(.fileWriteUnknown) }
        let sizes = screens.map { $0.convertRectToBacking($0.frame).size }
        let directory = try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,
            appropriateFor:nil,create:true).appendingPathComponent("Solstice/Wallpapers")
        let season = resolveState?(date) ?? AtmosphereState(date)
        let urls = try await Task.detached(priority:.utility) {
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            var urls = [URL]()
            for size in sizes {
                let url = directory.appendingPathComponent("Solstice-\(UUID()).png")
                try autoreleasepool {
                    let image = try renderer.render(season,width:Int(size.width),height:Int(size.height))
                    try writePNG(image,to:url)
                }
                urls.append(url)
            }
            return urls
        }.value
        var failure: Error?
        for (screen,url) in zip(screens,urls) {
            do { try NSWorkspace.shared.setDesktopImageURL(url,for:screen,options:[:]) }
            catch { failure = error }
        }
        if let failure { throw failure }
        await Task.detached(priority:.background) {
            let fm = FileManager.default
            let files = (try? fm.contentsOfDirectory(at:directory,includingPropertiesForKeys:[.contentModificationDateKey])) ?? []
            for file in files where file.lastPathComponent.hasPrefix("Solstice-") && file.pathExtension == "png" && !urls.contains(file) {
                if let modified = try? file.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate,
                   modified.timeIntervalSinceNow < -86400 {
                    try? fm.removeItem(at:file)
                }
            }
        }.value
    }
}
