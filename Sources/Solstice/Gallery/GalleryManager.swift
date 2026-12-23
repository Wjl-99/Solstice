import Foundation
import ImageIO

struct GalleryManager {
    static let shared = GalleryManager(defaults:.standard, folder:MusicLibrary.user.folder.deletingLastPathComponent().appendingPathComponent("Gallery"))
    let defaults: UserDefaults
    let folder: URL
    var scene: GalleryScene {
        get { GalleryScene(rawValue:defaults.string(forKey:"gallery.scene") ?? "") ?? .alpine }
        nonmutating set { defaults.set(newValue.rawValue,forKey:"gallery.scene") }
    }
    var images: [URL] { (defaults.stringArray(forKey:"gallery.paths") ?? []).map { URL(fileURLWithPath:$0) } }
    var monet: URL { folder.appendingPathComponent("monet.jpg") }

    func resolve(_ season: AtmosphereState.Season, override: GalleryScene? = nil) -> GallerySelection {
        let chosen = override ?? scene
        guard chosen.mode == .imageBacked else { return GallerySelection(scene:chosen) }
        let files = chosen == .european ? [monet] : images
        let index = [AtmosphereState.Season.spring,.summer,.autumn,.winter].firstIndex(of:season) ?? 0
        let slot = files.count == 4 ? index : 0
        guard files.indices.contains(slot), FileManager.default.isReadableFile(atPath:files[slot].path)
        else { return .alpine }
        return GallerySelection(scene:chosen,image:files[slot])
    }

    static func decode(_ url: URL, limit: Int) throws -> CGImage {
        let options: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
           kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:limit,
           kCGImageSourceShouldCacheImmediately:true]
        guard let source = CGImageSourceCreateWithURL(url as CFURL,nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary)
        else { throw RenderError.bitmap }
        return image
    }

    func install(_ urls:[URL]) throws {
        guard [1,4].contains(urls.count) else { throw CocoaError(.fileReadInvalidFileName) }
        let fm = FileManager.default
        let pack = folder.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at:pack,withIntermediateDirectories:true)
        do {
            let paths = try urls.enumerated().map { i,url -> String in
                let out = pack.appendingPathComponent("\(i).\(url.pathExtension)")
                try fm.copyItem(at:url,to:out)
                _ = try Self.decode(out,limit:256)
                return out.path
            }
            defaults.set(paths,forKey:"gallery.paths")
            scene = .custom
        } catch { try? fm.removeItem(at:pack); throw error }
    }
}
