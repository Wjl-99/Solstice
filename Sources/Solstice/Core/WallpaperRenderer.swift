import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

protocol SeasonWallpaperRenderer {
    func render(_ season: AtmosphereState, width: Int, height: Int) throws -> CGImage
}

enum RenderError: LocalizedError {
    case bitmap, png, metal
    var errorDescription: String? { self == .metal ? "Metal 无法创建风景纹理" : self == .bitmap ? "无法创建画布" : "无法写入 PNG" }
}

func writePNG(_ image: CGImage, to url: URL) throws {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw RenderError.png }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { throw RenderError.png }
}

struct Grain {
    var seed: UInt64 = 9471
    mutating func next() -> Double {
        seed = seed &* 6364136223846793005 &+ 1
        return Double(seed >> 32)/4294967296
    }
}
