import Foundation

enum GalleryScene: String, CaseIterable, Identifiable {
    case alpine, nordic, european, custom
    enum Mode { case proceduralFineArt, imageBacked }
    var id: String { rawValue }
    var mode: Mode { self == .custom || self == .european ? .imageBacked : .proceduralFineArt }
    var name: String {
        switch self {
        case .alpine: return "阿尔卑斯静湖"
        case .nordic: return "北欧静海灯塔"
        case .european: return "欧洲古典画廊"
        case .custom: return "自定义画廊"
        }
    }
    var subtitle: String {
        switch self {
        case .alpine: return "Alpine Dusk Refined  ·  Étude I"
        case .nordic: return "Nordic Coastal Mist  ·  Étude II"
        case .european: return "Claude Monet  ·  The Beach at Sainte-Adresse, 1867"
        case .custom: return "Private Collection  ·  1 / 4"
        }
    }
    // Horizon, water fraction, horizontal and vertical light anchor.
    var geometry: SIMD4<Float> {
        switch self {
        case .alpine: return [0.52,0.32,0.618,0.668]
        case .nordic: return [0.60,0.40,0.724,0.478]
        case .european: return [0.55,0.40,0.81,0.56]
        case .custom: return [0.48,0.31,0.62,0.51]
        }
    }
    func grade(_ s: AtmosphereState) -> SIMD4<Float> {
        let warmth: Double
        switch self {
        case .alpine: warmth = 0.08
        case .nordic: warmth = 0.04
        case .european: warmth = 0.24
        case .custom: warmth = 0.18
        }
        let w = warmth*s.gold*(0.78-0.22*sin(s.dayProgress*2*Double.pi))
        let cool = self == .nordic ? 0.09 : 0
        return [Float(1+w-cool),Float(1-0.31*w),Float(1-w+cool*0.45),Float(s.night)]
    }
}

struct GallerySelection {
    let scene: GalleryScene
    var image: URL?
    static let alpine = GallerySelection(scene:.alpine)
}
