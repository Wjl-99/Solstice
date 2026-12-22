import Foundation
import Testing
import ImageIO
@testable import Solstice

func date(_ y:Int,_ m:Int,_ d:Int,_ h:Int = 12) -> Date {
    SeasonEngine.local.date(from:DateComponents(year:y,month:m,day:d,hour:h))!
}

struct SeasonEngineTests {
    @Test func anchors() {
        for f in SeasonEngine.frames {
            let s = AtmosphereState(date(2025,f.0,f.1))
            #expect(s.name == f.2)
            #expect(abs(s.sky.r - RGB(f.3).r) < 0.001)
        }
        #expect(SeasonEngine.position(date(2024,2,29)).day == 60)
    }

    @Test func midnightAndNewYear() {
        for midnight in [date(2024,1,1,0),date(2025,1,1,0),date(2024,3,1,0),date(2026,7,10,0)] {
            let a = AtmosphereState(midnight.addingTimeInterval(-60))
            let b = AtmosphereState(midnight)
            #expect(b.dayProgress == 0)
            for (x,y) in zip([a.sky,a.middle,a.haze,a.leaf,a.ridge],[b.sky,b.middle,b.haze,b.leaf,b.ridge]) {
                #expect(max(abs(x.r-y.r),abs(x.g-y.g),abs(x.b-y.b)) < 0.001)
            }
            for (x,y) in [(a.sun,b.sun),(a.moon,b.moon)] {
                #expect(hypot(x.x-y.x,x.y-y.y) < 0.003)
            }
        }
        let wrap = AtmosphereState(yearProgress:1,dayProgress:1)
        let start = AtmosphereState(yearProgress:0,dayProgress:0)
        #expect(wrap.moon == start.moon)
        #expect(wrap.haze == start.haze)
    }

    @Test func solsticesAndLight() {
        let june = AtmosphereState(date(2025,6,21))
        let winter = AtmosphereState(date(2025,12,21))
        #expect(june.daylight > winter.daylight+6)
        #expect(june.sun.y < winter.sun.y)
        #expect(june.sunrise < winter.sunrise)
        #expect(june.sunset > winter.sunset)
        for month in 1...12 {
            let day = AtmosphereState(date(2025,month,10))
            let night = AtmosphereState(date(2025,month,10,0))
            #expect(day.stars == 0 && day.lamps == 0)
            #expect(night.stars > 0.7 && night.lamps == 1)
        }
    }

    @Test func pngAndMotion() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".png")
        defer { try? FileManager.default.removeItem(at:url) }
        let season = AtmosphereState(date(2025,12,21,0))
        let image = try SceneArtworkRenderer().render(season,width:512,height:288)
        try writePNG(image,to:url)
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL,nil))
        #expect(CGImageSourceGetType(source) as String? == "public.png")
        let decoded = try #require(CGImageSourceCreateImageAtIndex(source,0,nil))
        #expect(decoded.width == 512)
        #expect(decoded.height == 288)
        let gpu = try SceneCompositor.shared()
        let later = try gpu.snapshot(season,width:512,height:288,time:15)
        let same = try gpu.snapshot(season,width:512,height:288,time:11)
        let first = try #require(image.dataProvider?.data)
        #expect(CFEqual(first,same.dataProvider?.data))
        #expect(!CFEqual(first,later.dataProvider?.data))
    }
}
